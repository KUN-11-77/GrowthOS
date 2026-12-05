import Foundation

public enum ConversionTarget: Sendable {
    case task(title: String?, due: String?)
    case event(title: String?, start: Date, end: Date)
    case book(BookCandidate)
    case note(kind: NoteKind, title: String, body: String)
    case archive
}

public struct ConversionResult: Sendable {
    public var itemID: String
    public var targetID: String?
    public var error: String?
    public var success: Bool { error == nil }

    public init(itemID: String, targetID: String?, error: String?) {
        self.itemID = itemID
        self.targetID = targetID
        self.error = error
    }
}

public final class InboxService {
    private let pool: DatabasePool
    private let tasks: TaskService
    private let calendar: CalendarService
    private let library: LibraryService
    private let reflection: ReflectionService
    private let audit: AuditService?

    public init(pool: DatabasePool, tasks: TaskService, calendar: CalendarService,
                library: LibraryService, reflection: ReflectionService, audit: AuditService? = nil) {
        self.pool = pool
        self.tasks = tasks
        self.calendar = calendar
        self.library = library
        self.reflection = reflection
        self.audit = audit
    }

    public func items(status: InboxStatus? = nil, limit: Int = 500) -> [InboxItem] {
        var sql = "SELECT * FROM inbox_items WHERE deleted_at IS NULL"
        var params: [SQLValue] = []
        if let status { sql += " AND status = ?"; params.append(.text(status.rawValue)) }
        sql += " ORDER BY created_at DESC LIMIT ?;"
        params.append(.int(Int64(limit)))
        return (try? pool.read { db in try db.query(sql, params).map(InboxItem.init(row:)) }) ?? []
    }

    public func countNew() -> Int {
        (try? pool.read { db in
            Int(try db.scalarInt("SELECT COUNT(*) AS v FROM inbox_items WHERE status = 'new' AND deleted_at IS NULL;"))
        }) ?? 0
    }

    /// 全局收集：只做本地规范化，不联网、不猜测成日程。
    @discardableResult
    public func capture(_ text: String, kind: String? = nil) throws -> InboxItem {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, raw.count <= 20000 else { throw DomainError.validation("内容不能为空且不超过 20000 字符") }
        var resolvedKind = kind ?? "text"
        var url: String? = nil
        if raw.lowercased().hasPrefix("http://") || raw.lowercased().hasPrefix("https://") {
            if let comps = URLComponents(string: raw), comps.host != nil {
                url = raw
                if kind == nil { resolvedKind = "url" }
            }
        }
        if let kind, ["text", "url", "book", "task", "event", "note"].contains(kind) {
            resolvedKind = kind
        }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("INSERT INTO inbox_items(id, created_at, updated_at, kind, raw_text, url, status) VALUES (?,?,?,?,?,?,'new');",
                       [.text(id), .int(now), .int(now), .text(resolvedKind), .text(raw), url.map(SQLValue.text) ?? .null])
        }
        return items(limit: 1000).first { $0.id == id }!
    }

    public func convert(itemID: String, to target: ConversionTarget) throws -> String {
        let row = try pool.read { db -> Row? in
            try db.query("SELECT * FROM inbox_items WHERE id = ? AND deleted_at IS NULL;", [.text(itemID)]).first
        }
        guard let row else { throw DomainError.notFound("收件项不存在") }
        let status = row.text("status") ?? "new"
        guard status != "converted" else { throw DomainError.conflict("该条目已转换") }
        let raw = row.text("raw_text") ?? ""
        let title = row.text("title") ?? ""

        switch target {
        case .archive:
            try pool.write { db in
                try db.run("UPDATE inbox_items SET status = 'archived', updated_at = ? WHERE id = ?;", [.int(DateUtils.nowMillis()), .text(itemID)])
            }
            return itemID

        case .task(let providedTitle, let due):
            let finalTitle = (providedTitle?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? titleOrRaw(title, raw)
            return try convertTransaction(itemID: itemID, targetType: "task") {
                try tasks.create(title: finalTitle, dueLocalDate: due).id
            }

        case .event(let providedTitle, let start, let end):
            let finalTitle = (providedTitle?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? titleOrRaw(title, raw)
            return try convertTransaction(itemID: itemID, targetType: "event") {
                try calendar.createEvent(title: finalTitle, start: start, end: end).id
            }

        case .book(let candidate):
            var candidate = candidate
            if candidate.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                candidate.title = titleOrRaw(title, raw)
            }
            return try convertTransaction(itemID: itemID, targetType: "book") {
                try library.add(candidate, duplicateDecision: .merge).id
            }

        case .note(let kind, let providedTitle, let body):
            let finalTitle = providedTitle.isEmpty ? titleOrRaw(title, raw) : providedTitle
            let finalBody = body.isEmpty ? raw : body
            return try convertTransaction(itemID: itemID, targetType: "note") {
                try reflection.createNote(kind: kind, title: finalTitle, body: finalBody).id
            }
        }
    }

    private func titleOrRaw(_ title: String, _ raw: String) -> String {
        if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return title }
        return String(raw.prefix(120))
    }

    private func convertTransaction(itemID: String, targetType: String, create: () throws -> String) throws -> String {
        try pool.write { db in
            let targetID = try create()
            let now = DateUtils.nowMillis()
            try db.run("INSERT INTO conversion_log(id, created_at, updated_at, inbox_item_id, target_type, target_id, converted_at) VALUES (?,?,?,?,?,?,?);",
                       [.text(UUIDv7.generate()), .int(now), .int(now), .text(itemID), .text(targetType), .text(targetID), .int(now)])
            try db.run("UPDATE inbox_items SET status = 'converted', converted_type = ?, converted_id = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.text(targetType), .text(targetID), .int(now), .text(itemID)])
            return targetID
        }
    }

    /// 撤销转换：目标软删，收件项恢复为 new；批量中单项失败不影响其他项。
    public func undoConversion(itemID: String) throws {
        let log = try pool.read { db -> Row? in
            try db.query("SELECT * FROM conversion_log WHERE inbox_item_id = ? AND undone_at IS NULL ORDER BY converted_at DESC LIMIT 1;", [.text(itemID)]).first
        }
        guard let log else { throw DomainError.notFound("没有可撤销的转换记录") }
        let targetType = log.text("target_type") ?? ""
        let targetID = log.text("target_id") ?? ""
        try pool.write { db in
            let now = DateUtils.nowMillis()
            switch targetType {
            case "task": try db.run("UPDATE tasks SET deleted_at = ?, updated_at = ? WHERE id = ?;", [.int(now), .int(now), .text(targetID)])
            case "event": try db.run("UPDATE events SET deleted_at = ?, updated_at = ? WHERE id = ?;", [.int(now), .int(now), .text(targetID)])
            case "book": try db.run("UPDATE books SET deleted_at = ?, updated_at = ? WHERE id = ?;", [.int(now), .int(now), .text(targetID)])
            case "note": try db.run("UPDATE notes SET deleted_at = ?, updated_at = ? WHERE id = ?;", [.int(now), .int(now), .text(targetID)])
            default: break
            }
            try db.run("UPDATE conversion_log SET undone_at = ?, updated_at = ? WHERE id = ?;", [.int(now), .int(now), .text(log.text("id") ?? "")])
            try db.run("UPDATE inbox_items SET status = 'new', converted_type = NULL, converted_id = NULL, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.int(now), .text(itemID)])
        }
    }

    public func convertBatch(_ ids: [String], to target: ConversionTarget) -> [ConversionResult] {
        ids.map { id in
            do { return ConversionResult(itemID: id, targetID: try convert(itemID: id, to: target), error: nil) }
            catch { return ConversionResult(itemID: id, targetID: nil, error: (error as? LocalizedError)?.errorDescription ?? "\(error)") }
        }
    }

    public func delete(_ id: String) throws {
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run("UPDATE inbox_items SET deleted_at = ?, updated_at = ? WHERE id = ?;", [.int(now), .int(now), .text(id)])
        }
    }
}
