import Foundation

public enum TaskScope: Sendable {
    case all
    case open
    case inbox
    case completed
    case due(String)
}

public final class TaskService {
    private let pool: DatabasePool
    private let audit: AuditService?

    public init(pool: DatabasePool, audit: AuditService? = nil) {
        self.pool = pool
        self.audit = audit
    }

    // MARK: - Queries

    public func list(_ scope: TaskScope = .all, limit: Int = 500) -> [TaskItem] {
        var sql = "SELECT * FROM tasks WHERE deleted_at IS NULL"
        var params: [SQLValue] = []
        switch scope {
        case .all:
            break
        case .open:
            sql += " AND status IN ('inbox','planned','doing')"
        case .inbox:
            sql += " AND status = 'inbox'"
        case .completed:
            sql += " AND status = 'done'"
        case .due(let date):
            sql += " AND due_local_date = ? AND status IN ('inbox','planned','doing')"
            params.append(.text(date))
        }
        sql += " ORDER BY CASE status WHEN 'doing' THEN 0 WHEN 'planned' THEN 1 WHEN 'inbox' THEN 2 ELSE 3 END, priority DESC, COALESCE(due_local_date, '9999-12-31'), created_at DESC LIMIT ?;"
        params.append(.int(Int64(limit)))
        return (try? pool.read { db in try db.query(sql, params).map(TaskItem.init(row:)) }) ?? []
    }

    public func get(_ id: String) throws -> TaskItem {
        let rows = try pool.read { db in
            try db.query("SELECT * FROM tasks WHERE id = ? AND deleted_at IS NULL;", [.text(id)])
        }
        guard let row = rows.first else { throw DomainError.notFound("任务不存在") }
        return try TaskItem(row: row)
    }

    public func countOpen() -> Int {
        (try? pool.read { db in
            Int(try db.scalarInt("SELECT COUNT(*) AS v FROM tasks WHERE deleted_at IS NULL AND status IN ('inbox','planned','doing');"))
        }) ?? 0
    }

    public func countPlanned(on date: String) -> Int {
        (try? pool.read { db in
            Int(try db.scalarInt("SELECT COUNT(*) AS v FROM tasks WHERE deleted_at IS NULL AND due_local_date = ? AND status IN ('inbox','planned','doing');", [.text(date)]))
        }) ?? 0
    }

    public func scheduleHint() -> String {
        let open = countOpen()
        return open == 0 ? "没有待办任务" : "\(open) 项待办"
    }

    // MARK: - Writes

    @discardableResult
    public func create(title: String, dueLocalDate: String? = nil, priority: Int = 0,
                       estimateMinutes: Int? = nil, goalID: String? = nil,
                       notes: String? = nil, status: TaskStatus = .inbox) throws -> TaskItem {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 500 else {
            throw DomainError.validation("任务标题需为 1–500 个字符")
        }
        if let dueLocalDate, LocalDate(dueLocalDate) == nil {
            throw DomainError.validation("到期日期格式无效")
        }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run(
                "INSERT INTO tasks(id, created_at, updated_at, title, status, due_local_date, priority, estimate_minutes, goal_id, notes) VALUES (?,?,?,?,?,?,?,?,?,?);",
                [.text(id), .int(now), .int(now), .text(trimmed), .text(status.rawValue),
                 dueLocalDate.map(SQLValue.text) ?? .null, .int(Int64(priority)),
                 estimateMinutes.map { .int(Int64($0)) } ?? .null,
                 goalID.map(SQLValue.text) ?? .null, notes.map(SQLValue.text) ?? .null]
            )
        }
        audit?.record("create", type: .task, id: id)
        return try get(id)
    }

    public func setStatus(_ id: String, _ next: TaskStatus) throws {
        let task = try get(id)
        guard TaskStateMachine.canTransition(from: task.status, to: next) else {
            throw DomainError.validation("任务不能从「\(task.status.label)」直接变为「\(next.label)」")
        }
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run(
                "UPDATE tasks SET status = ?, completed_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                [.text(next.rawValue), next == .done ? .int(now) : .null, .int(now), .text(id)]
            )
        }
        audit?.record("status.\(next.rawValue)", type: .task, id: id)
    }

    public func complete(_ id: String) throws { try setStatus(id, .done) }
    public func reopen(_ id: String) throws { try setStatus(id, .planned) }
    public func cancel(_ id: String) throws { try setStatus(id, .cancelled) }
    public func plan(_ id: String) throws { try setStatus(id, .planned) }
    public func start(_ id: String) throws { try setStatus(id, .doing) }

    public func rename(_ id: String, title: String) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 500 else {
            throw DomainError.validation("任务标题需为 1–500 个字符")
        }
        try update(id, "title = ?", [.text(trimmed)])
    }

    public func setDueDate(_ id: String, _ date: String?) throws {
        if let date, LocalDate(date) == nil { throw DomainError.validation("到期日期格式无效") }
        try update(id, "due_local_date = ?", [date.map(SQLValue.text) ?? .null])
    }

    public func setPriority(_ id: String, _ priority: Int) throws {
        try update(id, "priority = ?", [.int(Int64(priority))])
    }

    public func setEstimate(_ id: String, minutes: Int?) throws {
        if let minutes, minutes < 0 || minutes > 24 * 60 { throw DomainError.validation("预计时长不合法") }
        try update(id, "estimate_minutes = ?", [minutes.map { .int(Int64($0)) } ?? .null])
    }

    public func setNotes(_ id: String, _ notes: String) throws {
        try update(id, "notes = ?", [.text(notes)])
    }

    public func setGoal(_ id: String, _ goalID: String?) throws {
        try update(id, "goal_id = ?", [goalID.map(SQLValue.text) ?? .null])
    }

    private func update(_ id: String, _ assignment: String, _ params: [SQLValue]) throws {
        _ = try get(id)
        try pool.write { db in
            try db.run(
                "UPDATE tasks SET \(assignment), updated_at = ?, version = version + 1 WHERE id = ?;",
                params + [.int(DateUtils.nowMillis()), .text(id)]
            )
        }
        audit?.record("update", type: .task, id: id)
    }

    public func softDelete(_ id: String) throws {
        _ = try get(id)
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run("UPDATE tasks SET deleted_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;", [.int(now), .int(now), .text(id)])
        }
        audit?.record("delete", type: .task, id: id)
    }

    public func restore(_ id: String) throws {
        try pool.write { db in try db.run("UPDATE tasks SET deleted_at = NULL, updated_at = ? WHERE id = ?;", [.int(DateUtils.nowMillis()), .text(id)]) }
    }

    // MARK: - Focus 3

    public func focusItems(on date: LocalDate, zone: TimeZone = .current) -> [FocusItem] {
        let day = date.value
        let rows = try? pool.read { db in
            try db.query("""
            SELECT f.id, f.local_date, f.task_id, f.sort_order,
                   t.title, t.status, t.due_local_date, t.priority, t.estimate_minutes, t.goal_id, t.notes,
                   t.completed_at, t.created_at, t.updated_at, t.deleted_at, t.version
            FROM focus_items f JOIN tasks t ON t.id = f.task_id
            WHERE f.local_date = ? AND f.deleted_at IS NULL AND t.deleted_at IS NULL
            ORDER BY f.sort_order;
""", [.text(day)])
        }
        return (rows ?? []).compactMap { row in
            guard var item = try? FocusItem(row: row) else { return nil }
            item.task = try? TaskItem(row: row)
            return item
        }
    }

    @discardableResult
    public func addFocus(taskID: String, on date: LocalDate) throws -> FocusItem {
        let task = try get(taskID)
        guard task.isOpen else { throw DomainError.validation("已完成或取消的任务不能加入今日重点") }
        let existing = focusItems(on: date)
        if existing.contains(where: { $0.taskID == taskID }) {
            return existing.first(where: { $0.taskID == taskID })!
        }
        guard existing.count < 3 else {
            throw DomainError.validation("今日重点最多 3 项。请先移除一项，或把其他任务留到以后。")
        }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        let order = (existing.map(\.sortOrder).max() ?? -1) + 1
        try pool.write { db in
            try db.run(
                "INSERT INTO focus_items(id, created_at, updated_at, local_date, task_id, sort_order) VALUES (?,?,?,?,?,?);",
                [.text(id), .int(now), .int(now), .text(date.value), .text(taskID), .int(Int64(order))]
            )
        }
        return focusItems(on: date).first(where: { $0.taskID == taskID })!
    }

    public func removeFocus(taskID: String, on date: LocalDate) throws {
        try pool.write { db in
            try db.run("DELETE FROM focus_items WHERE local_date = ? AND task_id = ?;", [.text(date.value), .text(taskID)])
        }
    }

    public func reorderFocus(_ taskIDs: [String], on date: LocalDate) throws {
        let current = focusItems(on: date).map(\.taskID)
        guard Set(current) == Set(taskIDs) else { throw DomainError.validation("重点顺序与当前列表不一致，请刷新后重试") }
        try pool.write { db in
            for (index, taskID) in taskIDs.enumerated() {
                try db.run("UPDATE focus_items SET sort_order = ?, updated_at = ? WHERE local_date = ? AND task_id = ?;",
                           [.int(Int64(index)), .int(DateUtils.nowMillis()), .text(date.value), .text(taskID)])
            }
        }
    }
}

public enum TaskStateMachine {
    public static func canTransition(from: TaskStatus, to: TaskStatus) -> Bool {
        if from == to { return true }
        switch (from, to) {
        case (.inbox, .planned), (.inbox, .cancelled), (.inbox, .done):
            return true
        case (.planned, .doing), (.planned, .done), (.planned, .cancelled), (.planned, .inbox):
            return true
        case (.doing, .done), (.doing, .planned), (.doing, .cancelled):
            return true
        case (.done, .planned), (.done, .doing):
            return true
        case (.cancelled, .inbox), (.cancelled, .planned):
            return true
        default:
            return false
        }
    }
}
