import Foundation

public enum ReflectionTemplate {
    public static func prompt(for kind: NoteKind) -> String {
        switch kind {
        case .dailyReflection:
            return """
            ## 今天值得保留的
            -
            ## 主要阻碍
            -
            ## 明天的一个调整
            -
            """
        case .weeklyReview:
            return """
            ## 本周真正的成果（附证据）
            -
            ## 没做好的事与原因
            -
            ## 被推翻的假设
            -
            ## 身体与精力
            -
            ## 下周唯一改变
            -
            """
        case .monthlyReview:
            return """
            ## 目标变化
            -
            ## 重复出现的阻碍
            -
            ## 本月证据
            -
            """
        case .quarterlyReview:
            return """
            ## 过去（半年前的我）
            -
            ## 现在（代表证据）
            -
            ## 仍然不足
            -
            ## 方向选择
            -
            """
        case .annualReview:
            return """
            ## 这一年创造了什么
            -
            ## 原则修订
            -
            ## 重大决策结果
            -
            """
        case .decision:
            return """
            ## 问题
            ## 当时的信息与选项
            ## 预期与关键假设
            ## 复查
            """
        case .projectRetro:
            return """
            ## 背景与最初的问题定义
            ## 当时的选择与依据
            ## 偏差、根因与被忽视的变量
            ## 可迁移的经验
            """
        case .readingNote:
            return """
            ## 关键观点
            ## 我的理解与质疑
            ## 可应用之处
            """
        case .thinkingNote, .article, .freeform, .dailyJournal, .principle:
            return ""
        }
    }
}

public final class ReflectionService {
    private let pool: DatabasePool
    private let audit: AuditService?

    public init(pool: DatabasePool, audit: AuditService? = nil) {
        self.pool = pool
        self.audit = audit
    }

    // MARK: - Notes

    public func notes(kind: NoteKind? = nil, includeDeleted: Bool = false, limit: Int = 500) -> [Note] {
        var sql = "SELECT * FROM notes WHERE " + (includeDeleted ? "1=1" : "deleted_at IS NULL")
        var params: [SQLValue] = []
        if let kind {
            sql += " AND kind = ?"
            params.append(.text(kind.rawValue))
        }
        sql += " ORDER BY updated_at DESC LIMIT ?;"
        params.append(.int(Int64(limit)))
        return (try? pool.read { db in try db.query(sql, params).map(Note.init(row:)) }) ?? []
    }

    public func note(_ id: String) throws -> Note {
        let rows = try pool.read { db in try db.query("SELECT * FROM notes WHERE id = ? AND deleted_at IS NULL;", [.text(id)]) }
        guard let row = rows.first else { throw DomainError.notFound("笔记不存在") }
        return try Note(row: row)
    }

    @discardableResult
    public func createNote(kind: NoteKind, title: String = "", body: String = "", privacy: String = "private") throws -> Note {
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("INSERT INTO notes(id, created_at, updated_at, kind, title, body_md, privacy_level) VALUES (?,?,?,?,?,?,?);",
                       [.text(id), .int(now), .int(now), .text(kind.rawValue), .text(title), .text(body), .text(privacy)])
        }
        audit?.record("create", type: .note, id: id)
        return try note(id)
    }

    /// 自动保存：expectedVersion 不匹配时抛冲突，绝不静默覆盖。
    @discardableResult
    public func saveDraft(noteID: String, expectedVersion: Int?, body: String, title: String? = nil) throws -> Int {
        try pool.write { db in
            let row = try db.query("SELECT version, deleted_at FROM notes WHERE id = ?;", [.text(noteID)]).first
            guard let row else { throw DomainError.notFound("笔记不存在") }
            if let deletedAt = row.int("deleted_at"), deletedAt > 0 { throw DomainError.notFound("笔记已删除") }
            let version = Int(row.intOr("version", 1))
            if let expectedVersion, expectedVersion != version {
                throw DomainError.conflict("笔记版本冲突（本地 \(version)，预期 \(expectedVersion)）")
            }
            let now = DateUtils.nowMillis()
            if let title {
                try db.run("UPDATE notes SET body_md = ?, title = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                           [.text(body), .text(title), .int(now), .text(noteID)])
            } else {
                try db.run("UPDATE notes SET body_md = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                           [.text(body), .int(now), .text(noteID)])
            }
            return version + 1
        }
    }

    /// 手动版本快照（AI 接受改写前、大幅删除前也会调用）。
    @discardableResult
    public func snapshot(noteID: String, reason: String = "manual") throws -> Int {
        try pool.write { db in
            guard let row = try db.query("SELECT body_md FROM notes WHERE id = ?;", [.text(noteID)]).first else {
                throw DomainError.notFound("笔记不存在")
            }
            let body = row.text("body_md") ?? ""
            let next = Int(try db.scalarInt("SELECT COALESCE(MAX(version), 0) + 1 AS v FROM note_versions WHERE note_id = ?;", [.text(noteID)]))
            let now = DateUtils.nowMillis()
            try db.run("INSERT INTO note_versions(id, created_at, updated_at, note_id, version, body_md, reason, saved_at) VALUES (?,?,?,?,?,?,?,?);",
                       [.text(UUIDv7.generate()), .int(now), .int(now), .text(noteID), .int(Int64(next)), .text(body), .text(reason), .int(now)])
            return next
        }
    }

    public func versions(noteID: String) -> [NoteVersion] {
        (try? pool.read { db in
            try db.query("SELECT id, version, saved_at, reason FROM note_versions WHERE note_id = ? ORDER BY version DESC;", [.text(noteID)]).map { row in
                NoteVersion(id: row.text("id") ?? "", version: Int(row.intOr("version")),
                            savedAt: DateUtils.date(millis: row.intOr("saved_at")), reason: row.text("reason") ?? "manual")
            }
        }) ?? []
    }

    public func restoreVersion(noteID: String, versionID: String) throws {
        let body = try pool.read { db -> String? in
            try db.query("SELECT body_md FROM note_versions WHERE id = ? AND note_id = ?;", [.text(versionID), .text(noteID)]).first?.text("body_md")
        }
        guard let body else { throw DomainError.notFound("版本不存在") }
        try snapshot(noteID: noteID, reason: "beforeRestore")
        _ = try saveDraft(noteID: noteID, expectedVersion: nil, body: body)
        try snapshot(noteID: noteID, reason: "restored")
    }

    public func setPublished(_ id: String, published: Bool) throws {
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run("UPDATE notes SET status = ?, published_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.text(published ? "published" : "draft"), published ? .int(now) : .null, .int(now), .text(id)])
        }
    }

    public func softDelete(_ id: String) throws {
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run("UPDATE notes SET deleted_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;", [.int(now), .int(now), .text(id)])
        }
        audit?.record("delete", type: .note, id: id)
    }

    public func restore(_ id: String) throws {
        try pool.write { db in
            try db.run("UPDATE notes SET deleted_at = NULL, updated_at = ? WHERE id = ?;", [.int(DateUtils.nowMillis()), .text(id)])
        }
    }

    // MARK: - Journal entries

    /// 取得或创建指定周期/日期的复盘笔记；同一 kind+date 唯一。
    public func journalEntry(kind: NoteKind, localDate: String) throws -> Note {
        guard LocalDate(localDate) != nil else { throw DomainError.validation("日期格式无效") }
        if let existing = try pool.read({ db in
            try db.query("SELECT note_id FROM journal_entries WHERE kind = ? AND local_date = ? AND deleted_at IS NULL;",
                         [.text(kind.rawValue), .text(localDate)]).first?.text("note_id")
        }) {
            return try note(existing)
        }
        let noteID = UUIDv7.generate()
        let entryID = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        let body = ReflectionTemplate.prompt(for: kind)
        try pool.write { db in
            try db.run("INSERT INTO notes(id, created_at, updated_at, kind, title, body_md) VALUES (?,?,?,?,?,?);",
                       [.text(noteID), .int(now), .int(now), .text(kind.rawValue), .text(defaultTitle(kind, localDate)), .text(body)])
            try db.run("INSERT INTO journal_entries(id, created_at, updated_at, kind, local_date, note_id) VALUES (?,?,?,?,?,?);",
                       [.text(entryID), .int(now), .int(now), .text(kind.rawValue), .text(localDate), .text(noteID)])
        }
        return try note(noteID)
    }

    public func existingJournalEntry(kind: NoteKind, localDate: String) -> Note? {
        guard let noteID = try? pool.read({ db in
            try db.query("SELECT note_id FROM journal_entries WHERE kind = ? AND local_date = ? AND deleted_at IS NULL;",
                         [.text(kind.rawValue), .text(localDate)]).first?.text("note_id")
        }) else { return nil }
        return try? note(noteID)
    }

    private func defaultTitle(_ kind: NoteKind, _ date: String) -> String {
        switch kind {
        case .dailyJournal: return "\(date) 记录"
        case .dailyReflection: return "\(date) 复盘"
        case .weeklyReview: return "\(date) 周复盘"
        case .monthlyReview: return "\(date) 月复盘"
        case .quarterlyReview: return "\(date) 季复盘"
        case .annualReview: return "\(date) 年复盘"
        case .projectRetro: return "\(date) 项目复盘"
        default: return kind.label
        }
    }

    public func weeklyEntry(containing date: Date, zone: TimeZone = .current) throws -> Note {
        let week = DateUtils.weekInterval(containing: date, zone: zone)
        let local = DateUtils.localDateString(week.start, zone: zone)
        return try journalEntry(kind: .weeklyReview, localDate: local)
    }

    // MARK: - Decisions

    public func decisions() -> [DecisionEntry] {
        (try? pool.read { db in try db.query("SELECT * FROM decisions WHERE deleted_at IS NULL ORDER BY created_at DESC;").map(DecisionEntry.init(row:)) }) ?? []
    }

    @discardableResult
    public func createDecision(question: String, context: String, options: [String], chosen: String,
                               expected: String, confidence: String, assumptions: String,
                               disconfirming: String, reviewDate: String?) throws -> String {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DomainError.validation("决策问题不能为空") }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        let optionsJSON = (try? JSONEncoder().encode(options)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        try pool.write { db in
            try db.run("""
            INSERT INTO decisions(id, created_at, updated_at, question, context, options_json, chosen_option, expected_outcome, confidence, assumptions, disconfirming, review_local_date)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?);
""",
            [.text(id), .int(now), .int(now), .text(trimmed), .text(context), .text(optionsJSON), .text(chosen),
             .text(expected), .text(confidence), .text(assumptions), .text(disconfirming), reviewDate.map(SQLValue.text) ?? .null])
        }
        return id
    }

    /// 复查只追加 outcome/reviewed_at，不覆盖当时快照。
    public func reviewDecision(_ id: String, outcome: String) throws {
        try pool.write { db in
            try db.run("UPDATE decisions SET outcome = ?, reviewed_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.text(outcome), .int(DateUtils.nowMillis()), .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    // MARK: - Principles

    public func principles() -> [Principle] {
        (try? pool.read { db in try db.query("SELECT * FROM principles WHERE deleted_at IS NULL ORDER BY updated_at DESC;").map(Principle.init(row:)) }) ?? []
    }

    @discardableResult
    public func createPrinciple(title: String, context: String, counterexamples: String, evidence: String, body: String) throws -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DomainError.validation("原则标题不能为空") }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("INSERT INTO principles(id, created_at, updated_at, title, context, counterexamples, evidence, body_md, version_no) VALUES (?,?,?,?,?,?,?,?,1);",
                       [.text(id), .int(now), .int(now), .text(trimmed), .text(context), .text(counterexamples), .text(evidence), .text(body)])
        }
        return id
    }

    @discardableResult
    public func revisePrinciple(_ id: String, title: String, context: String, counterexamples: String, evidence: String, body: String) throws -> String {
        let old = try pool.read { db -> Row? in
            try db.query("SELECT * FROM principles WHERE id = ?;", [.text(id)]).first
        }
        guard let old else { throw DomainError.notFound("原则不存在") }
        let newID = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("INSERT INTO principles(id, created_at, updated_at, title, context, counterexamples, evidence, body_md, version_no, supersedes_id) VALUES (?,?,?,?,?,?,?,?,?,?);",
                       [.text(newID), .int(now), .int(now), .text(title), .text(context), .text(counterexamples), .text(evidence),
                        .text(body), .int(old.intOr("version_no", 1) + 1), .text(id)])
        }
        return newID
    }
}
