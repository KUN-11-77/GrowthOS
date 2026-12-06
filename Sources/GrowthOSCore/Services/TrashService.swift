import Foundation

public struct TrashItem: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable {
        case book, note, task, event, sleep, workout
        public var label: String {
            switch self {
            case .book: return "书籍"
            case .note: return "笔记"
            case .task: return "任务"
            case .event: return "日程"
            case .sleep: return "睡眠"
            case .workout: return "训练"
            }
        }
        var table: String {
            switch self {
            case .book: return "books"
            case .note: return "notes"
            case .task: return "tasks"
            case .event: return "events"
            case .sleep: return "sleep_records"
            case .workout: return "workouts"
            }
        }
    }

    public var id: String
    public var kind: Kind
    public var title: String
    public var deletedAt: Date

    public init(id: String, kind: Kind, title: String, deletedAt: Date) {
        self.id = id
        self.kind = kind
        self.title = title
        self.deletedAt = deletedAt
    }
}

/// 软删除对象的统一恢复入口。恢复前由各表自身约束检查冲突（如 ISBN 唯一）。
public final class TrashService {
    private let pool: DatabasePool
    public init(pool: DatabasePool) { self.pool = pool }

    public func items() -> [TrashItem] {
        (try? pool.read { db -> [TrashItem] in
            var results: [TrashItem] = []
            let books = try db.query("SELECT id, title, deleted_at FROM books WHERE deleted_at IS NOT NULL;")
            results += books.compactMap { row in
                guard let time = row.int("deleted_at") else { return nil }
                return TrashItem(id: row.text("id") ?? "", kind: .book, title: row.text("title") ?? "未命名书籍", deletedAt: DateUtils.date(millis: time))
            }
            let notes = try db.query("SELECT id, title, body_md, deleted_at FROM notes WHERE deleted_at IS NOT NULL;")
            results += notes.compactMap { row in
                guard let time = row.int("deleted_at") else { return nil }
                let title = (row.text("title") ?? "").isEmpty
                    ? String((row.text("body_md") ?? "").prefix(40))
                    : (row.text("title") ?? "")
                return TrashItem(id: row.text("id") ?? "", kind: .note, title: title.isEmpty ? "无标题笔记" : title, deletedAt: DateUtils.date(millis: time))
            }
            let tasks = try db.query("SELECT id, title, deleted_at FROM tasks WHERE deleted_at IS NOT NULL;")
            results += tasks.compactMap { row in
                guard let time = row.int("deleted_at") else { return nil }
                return TrashItem(id: row.text("id") ?? "", kind: .task, title: row.text("title") ?? "", deletedAt: DateUtils.date(millis: time))
            }
            let events = try db.query("SELECT id, title, deleted_at FROM events WHERE deleted_at IS NOT NULL;")
            results += events.compactMap { row in
                guard let time = row.int("deleted_at") else { return nil }
                return TrashItem(id: row.text("id") ?? "", kind: .event, title: row.text("title") ?? "", deletedAt: DateUtils.date(millis: time))
            }
            let sleeps = try db.query("SELECT id, sleep_at, deleted_at FROM sleep_records WHERE deleted_at IS NOT NULL;")
            results += sleeps.compactMap { row in
                guard let time = row.int("deleted_at") else { return nil }
                let date = DateUtils.format(DateUtils.date(millis: row.intOr("sleep_at")), format: "M月d日 HH:mm")
                return TrashItem(id: row.text("id") ?? "", kind: .sleep, title: "睡眠 \(date)", deletedAt: DateUtils.date(millis: time))
            }
            let workouts = try db.query("SELECT id, type, local_date, deleted_at FROM workouts WHERE deleted_at IS NOT NULL;")
            results += workouts.compactMap { row in
                guard let time = row.int("deleted_at") else { return nil }
                let title = "\(row.text("type") ?? "训练") · \(row.text("local_date") ?? "")"
                return TrashItem(id: row.text("id") ?? "", kind: .workout, title: title, deletedAt: DateUtils.date(millis: time))
            }
            return results.sorted { $0.deletedAt > $1.deletedAt }
        }) ?? []
    }

    public func restore(_ item: TrashItem) throws {
        let table = item.kind.table
        try pool.write { db in
            let exists = try db.scalarInt("SELECT COUNT(*) AS v FROM \(table) WHERE id = ?;", [.text(item.id)])
            guard exists > 0 else { throw DomainError.notFound("对象不存在") }
            try db.run("UPDATE \(table) SET deleted_at = NULL, updated_at = ? WHERE id = ?;",
                       [.int(DateUtils.nowMillis()), .text(item.id)])
        }
    }

    public func purge(_ item: TrashItem) throws {
        let table = item.kind.table
        try pool.write { db in
            try db.run("DELETE FROM \(table) WHERE id = ?;", [.text(item.id)])
        }
    }
}
