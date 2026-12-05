import Foundation

public enum OccurrenceEditMode: String, Sendable {
    case thisOnly, thisAndFollowing, all
}

public final class CalendarService {
    private let pool: DatabasePool
    private let audit: AuditService?

    public init(pool: DatabasePool, audit: AuditService? = nil) {
        self.pool = pool
        self.audit = audit
    }

    // MARK: - Events

    public func event(_ id: String) throws -> CalendarEvent {
        let rows = try pool.read { db in
            try db.query("SELECT * FROM events WHERE id = ? AND deleted_at IS NULL;", [.text(id)])
        }
        guard let row = rows.first else { throw DomainError.notFound("日程不存在") }
        return try CalendarEvent(row: row)
    }

    @discardableResult
    public func createEvent(title: String, start: Date, end: Date, allDay: Bool = false,
                            zoneID: String? = nil, location: String? = nil, notes: String? = nil,
                            recurrenceRule: String? = nil, reminderMinutes: Int? = nil,
                            category: String? = nil) throws -> CalendarEvent {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 300 else { throw DomainError.validation("日程标题需为 1–300 个字符") }
        guard end > start else { throw DomainError.validation("结束时间必须晚于开始时间") }
        let zone = DateUtils.zone(zoneID)
        var startLocal: String? = nil
        var endLocal: String? = nil
        if allDay {
            startLocal = DateUtils.localDateString(start, zone: zone)
            endLocal = DateUtils.localDateString(end, zone: zone)
            guard endLocal! > startLocal! else { throw DomainError.validation("全天事件结束日期需晚于开始日期") }
        }
        if let recurrenceRule, !recurrenceRule.isEmpty {
            guard RecurrenceRule.parse(recurrenceRule) != nil else { throw DomainError.validation("重复规则无法识别（仅支持每天/每周/每月/每年及结束条件）") }
        }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("""
            INSERT INTO events(id, created_at, updated_at, title, start_at, end_at, zone, all_day, start_local_date, end_local_date, location, notes, recurrence_rule, reminder_minutes, category)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
""",
            [.text(id), .int(now), .int(now), .text(trimmed), .int(DateUtils.millis(start)), .int(DateUtils.millis(end)),
             .text(zone.identifier), .bool(allDay), startLocal.map(SQLValue.text) ?? .null, endLocal.map(SQLValue.text) ?? .null,
             location.map(SQLValue.text) ?? .null, notes.map(SQLValue.text) ?? .null,
             recurrenceRule.map(SQLValue.text) ?? .null, reminderMinutes.map { .int(Int64($0)) } ?? .null,
             category.map(SQLValue.text) ?? .null])
        }
        audit?.record("create", type: .event, id: id)
        return try event(id)
    }

    public func setRecurrence(_ id: String, rule: String?, until: Date?) throws {
        if let rule, !rule.isEmpty, RecurrenceRule.parse(rule) == nil {
            throw DomainError.validation("重复规则无法识别")
        }
        try pool.write { db in
            try db.run("UPDATE events SET recurrence_rule = ?, recurrence_until = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [rule.map(SQLValue.text) ?? .null, until.map { .int(DateUtils.millis($0)) } ?? .null, .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func setCategory(_ id: String, category: EventCategory?) throws {
        try pool.write { db in
            try db.run("UPDATE events SET category = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [category.map { .text($0.rawValue) } ?? .null, .int(DateUtils.nowMillis()), .text(id)])
        }
        audit?.record("update", type: .event, id: id)
    }

    public func setTitle(_ id: String, title: String) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DomainError.validation("标题不能为空") }
        try pool.write { db in
            try db.run("UPDATE events SET title = ?, updated_at = ?, version = version + 1 WHERE id = ?;", [.text(trimmed), .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    @discardableResult
    public func moveEvent(_ id: String, newStart: Date, newEnd: Date, expectedVersion: Int? = nil) throws -> UndoToken {
        guard newEnd > newStart else { throw DomainError.validation("结束时间必须晚于开始时间") }
        let current = try event(id)
        if let expectedVersion, current.version != expectedVersion {
            throw DomainError.conflict("日程已被其他窗口修改（版本 \(current.version) ≠ \(expectedVersion)）")
        }
        try pool.write { db in
            try db.run("UPDATE events SET start_at = ?, end_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.int(DateUtils.millis(newStart)), .int(DateUtils.millis(newEnd)), .int(DateUtils.nowMillis()), .text(id)])
        }
        return UndoToken(kind: .moveEvent, objectID: id, previousStart: current.startAt, previousEnd: current.endAt, previousVersion: current.version)
    }

    /// 编辑重复事件的单个 occurrence 或后续序列。
    public func editOccurrence(eventID: String, occurrenceStart: Date, mode: OccurrenceEditMode,
                               newStart: Date? = nil, newEnd: Date? = nil, title: String? = nil) throws {
        let current = try event(eventID)
        let targetStart = newStart ?? occurrenceStart
        let targetEnd = newEnd ?? targetStart.addingTimeInterval(current.duration)
        guard targetEnd > targetStart else { throw DomainError.validation("结束时间必须晚于开始时间") }

        switch mode {
        case .thisOnly:
            let now = DateUtils.nowMillis()
            try pool.write { db in
                try db.run("""
                INSERT INTO event_exceptions(id, created_at, updated_at, event_id, occurrence_start_at, is_cancelled, override_start_at, override_end_at, override_title)
                VALUES (?,?,?,?,?,0,?,?,?)
                ON CONFLICT(event_id, occurrence_start_at) DO UPDATE SET override_start_at = excluded.override_start_at,
                    override_end_at = excluded.override_end_at, override_title = excluded.override_title, is_cancelled = 0, updated_at = excluded.updated_at;
""",
                [.text(UUIDv7.generate()), .int(now), .int(now), .text(eventID), .int(DateUtils.millis(occurrenceStart)),
                 .int(DateUtils.millis(targetStart)), .int(DateUtils.millis(targetEnd)), title.map(SQLValue.text) ?? .null])
            }
        case .all:
            let delta = targetStart.timeIntervalSince(occurrenceStart)
            try pool.write { db in
                try db.run("UPDATE events SET start_at = start_at + ?, end_at = end_at + ?, title = COALESCE(?, title), updated_at = ?, version = version + 1 WHERE id = ?;",
                           [.int(Int64(delta * 1000)), .int(Int64(delta * 1000)), title.map(SQLValue.text) ?? .null, .int(DateUtils.nowMillis()), .text(eventID)])
            }
        case .thisAndFollowing:
            let now = DateUtils.nowMillis()
            let newID = UUIDv7.generate()
            try pool.write { db in
                // 旧规则在此次 occurrence 之前结束
                try db.run("UPDATE events SET recurrence_until = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                           [.int(DateUtils.millis(occurrenceStart) - 1), .int(now), .text(eventID)])
                try db.run("""
                INSERT INTO events(id, created_at, updated_at, title, start_at, end_at, zone, all_day, start_local_date, end_local_date, location, notes, recurrence_rule, predecessor_id, reminder_minutes, category)
                SELECT ?, ?, ?, COALESCE(?, title), ?, ?, zone, all_day, start_local_date, end_local_date, location, notes, recurrence_rule, ?, reminder_minutes, category
                FROM events WHERE id = ?;
""",
                [.text(newID), .int(now), .int(now), title.map(SQLValue.text) ?? .null, .int(DateUtils.millis(targetStart)), .int(DateUtils.millis(targetEnd)), .text(eventID), .text(eventID)])
            }
        }
        audit?.record("editOccurrence.\(mode.rawValue)", type: .event, id: eventID)
    }

    public func deleteOccurrence(eventID: String, occurrenceStart: Date) throws {
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("""
            INSERT INTO event_exceptions(id, created_at, updated_at, event_id, occurrence_start_at, is_cancelled)
            VALUES (?,?,?,?,?,1)
            ON CONFLICT(event_id, occurrence_start_at) DO UPDATE SET is_cancelled = 1, updated_at = excluded.updated_at;
""",
            [.text(UUIDv7.generate()), .int(now), .int(now), .text(eventID), .int(DateUtils.millis(occurrenceStart))])
        }
    }

    public func deleteEvent(_ id: String) throws {
        _ = try event(id)
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run("UPDATE events SET deleted_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;", [.int(now), .int(now), .text(id)])
        }
    }

    public func restoreEvent(_ id: String) throws {
        try pool.write { db in
            try db.run("UPDATE events SET deleted_at = NULL, updated_at = ? WHERE id = ?;", [.int(DateUtils.nowMillis()), .text(id)])
        }
    }

    // MARK: - Occurrences

    /// 展开 [from, to) 内的全部 occurrence（最多一年）。
    public func occurrences(from: Date, to: Date) -> [EventOccurrence] {
        var rangeEnd = to
        if rangeEnd.timeIntervalSince(from) > 366 * 86400 {
            rangeEnd = from.addingTimeInterval(366 * 86400)
        }
        guard rangeEnd > from else { return [] }

        let events = (try? pool.read { db in try db.query("SELECT * FROM events WHERE deleted_at IS NULL;").map(CalendarEvent.init(row:)) }) ?? []
        let exceptions = (try? pool.read { db in
            try db.query("SELECT * FROM event_exceptions WHERE deleted_at IS NULL;")
        }) ?? []
        var exceptionMap: [String: Row] = [:]
        for row in exceptions {
            if let eid = row.text("event_id"), let start = row.int("occurrence_start_at") {
                exceptionMap["\(eid)_\(start)"] = row
            }
        }

        var result: [EventOccurrence] = []
        for event in events {
            let zone = DateUtils.zone(event.zoneID)
            if let ruleText = event.recurrenceRule, let rule = RecurrenceRule.parse(ruleText) {
                if event.startAt > rangeEnd { continue }
                if let until = event.recurrenceUntil, until < from { continue }
                let expanded = rule.expand(start: event.startAt, end: event.endAt, zone: zone, rangeStart: from, rangeEnd: rangeEnd)
                for item in expanded {
                    if let until = event.recurrenceUntil, item.start > until { continue }
                    let key = "\(event.id)_\(DateUtils.millis(item.start))"
                    if let ex = exceptionMap[key] {
                        if ex.bool("is_cancelled") { continue }
                        let s = ex.int("override_start_at").map(DateUtils.date(millis:)) ?? item.start
                        let e = ex.int("override_end_at").map(DateUtils.date(millis:)) ?? item.end
                        result.append(EventOccurrence(event: event, occurrenceStart: item.start, start: s, end: e, isCancelled: false))
                    } else {
                        result.append(EventOccurrence(event: event, occurrenceStart: item.start, start: item.start, end: item.end, isCancelled: false))
                    }
                }
            } else {
                guard DateUtils.overlaps(event.startAt, event.endAt, from, rangeEnd) else { continue }
                result.append(EventOccurrence(event: event, occurrenceStart: event.startAt, start: event.startAt, end: event.endAt, isCancelled: false))
            }
        }
        return result.sorted { $0.start < $1.start }
    }

    public func occurrences(on localDate: LocalDate, zone: TimeZone = .current) -> [EventOccurrence] {
        let interval = DateUtils.dayInterval(localDate, zone: zone)
        return occurrences(from: interval.start, to: interval.end)
    }

    public func conflictCount(in occurrences: [EventOccurrence]) -> Int {
        guard occurrences.count > 1 else { return 0 }
        var count = 0
        for i in 0..<occurrences.count {
            for j in (i + 1)..<occurrences.count {
                if DateUtils.overlaps(occurrences[i].start, occurrences[i].end, occurrences[j].start, occurrences[j].end) {
                    count += 1
                }
            }
        }
        return count
    }

    // MARK: - Time blocks

    public func blocks(from: Date, to: Date) -> [TimeBlock] {
        let rows = (try? pool.read { db in
            try db.query("""
            SELECT b.*, t.title AS task_title FROM time_blocks b JOIN tasks t ON t.id = b.task_id
            WHERE b.deleted_at IS NULL AND b.start_at < ? AND b.end_at > ? ORDER BY b.start_at;
""",
            [.int(DateUtils.millis(to)), .int(DateUtils.millis(from))])
        }) ?? []
        return rows.compactMap { row in
            guard var block = try? TimeBlock(row: row) else { return nil }
            block.taskTitle = row.text("task_title")
            return block
        }
    }

    public func blocks(on localDate: LocalDate, zone: TimeZone = .current) -> [TimeBlock] {
        let interval = DateUtils.dayInterval(localDate, zone: zone)
        return blocks(from: interval.start, to: interval.end)
    }

    @discardableResult
    public func createBlock(taskID: String, start: Date, end: Date) throws -> TimeBlock {
        guard end > start else { throw DomainError.validation("时间块结束必须晚于开始") }
        let taskCount = try pool.read { db in
            try db.scalarInt("SELECT COUNT(*) AS v FROM tasks WHERE id = ? AND deleted_at IS NULL;", [.text(taskID)])
        }
        guard taskCount > 0 else { throw DomainError.notFound("任务不存在") }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("INSERT INTO time_blocks(id, created_at, updated_at, task_id, start_at, end_at) VALUES (?,?,?,?,?,?);",
                       [.text(id), .int(now), .int(now), .text(taskID), .int(DateUtils.millis(start)), .int(DateUtils.millis(end))])
            // 首次安排时把任务从 inbox 提升为 planned（仍保留 Task 本体与截止日）。
            try db.run("UPDATE tasks SET status = 'planned', updated_at = ? WHERE id = ? AND status = 'inbox';", [.int(now), .text(taskID)])
        }
        let rows = try pool.read { db in
            try db.query("SELECT b.*, t.title AS task_title FROM time_blocks b JOIN tasks t ON t.id = b.task_id WHERE b.id = ?;", [.text(id)])
        }
        guard let row = rows.first, var block = try? TimeBlock(row: row) else { throw DomainError.storage("时间块创建失败") }
        block.taskTitle = row.text("task_title")
        audit?.record("create", type: .task, id: taskID)
        return block
    }

    @discardableResult
    public func moveBlock(_ id: String, newStart: Date, newEnd: Date, expectedVersion: Int? = nil) throws -> UndoToken {
        guard newEnd > newStart else { throw DomainError.validation("结束时间必须晚于开始时间") }
        let rows = try pool.read { db in try db.query("SELECT * FROM time_blocks WHERE id = ? AND deleted_at IS NULL;", [.text(id)]) }
        guard let row = rows.first else { throw DomainError.notFound("时间块不存在") }
        let block = try TimeBlock(row: row)
        if let expectedVersion, block.version != expectedVersion {
            throw DomainError.conflict("时间块已被修改（版本 \(block.version) ≠ \(expectedVersion)）")
        }
        try pool.write { db in
            try db.run("UPDATE time_blocks SET start_at = ?, end_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.int(DateUtils.millis(newStart)), .int(DateUtils.millis(newEnd)), .int(DateUtils.nowMillis()), .text(id)])
        }
        return UndoToken(kind: .moveTimeBlock, objectID: id, previousStart: block.startAt, previousEnd: block.endAt, previousVersion: block.version)
    }

    public func deleteBlock(_ id: String) throws {
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run("UPDATE time_blocks SET deleted_at = ?, updated_at = ? WHERE id = ?;", [.int(now), .int(now), .text(id)])
        }
    }

    public func undo(_ token: UndoToken) throws {
        switch token.kind {
        case .moveTimeBlock:
            guard let start = token.previousStart, let end = token.previousEnd else { return }
            try pool.write { db in
                try db.run("UPDATE time_blocks SET start_at = ?, end_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                           [.int(DateUtils.millis(start)), .int(DateUtils.millis(end)), .int(DateUtils.nowMillis()), .text(token.objectID)])
            }
        case .moveEvent:
            guard let start = token.previousStart, let end = token.previousEnd else { return }
            try pool.write { db in
                try db.run("UPDATE events SET start_at = ?, end_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                           [.int(DateUtils.millis(start)), .int(DateUtils.millis(end)), .int(DateUtils.nowMillis()), .text(token.objectID)])
            }
        default:
            throw DomainError.validation("该操作不支持撤销")
        }
    }

    // MARK: - Activities

    @discardableResult
    public func startActivity(kind: String, taskID: String? = nil, notes: String? = nil) throws -> Activity {
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("INSERT INTO activities(id, created_at, updated_at, kind, started_at, task_id, notes) VALUES (?,?,?,?,?,?,?);",
                       [.text(id), .int(now), .int(now), .text(kind), .int(now), taskID.map(SQLValue.text) ?? .null, notes.map(SQLValue.text) ?? .null])
        }
        let rows = try pool.read { db in try db.query("SELECT * FROM activities WHERE id = ?;", [.text(id)]) }
        return try Activity(row: rows[0])
    }

    public func stopActivity(_ id: String, at end: Date = Date()) throws {
        try pool.write { db in
            try db.run("UPDATE activities SET ended_at = ?, updated_at = ? WHERE id = ? AND ended_at IS NULL;",
                       [.int(DateUtils.millis(end)), .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    @discardableResult
    public func addManualActivity(kind: String, start: Date, end: Date, taskID: String? = nil, notes: String? = nil) throws -> Activity {
        guard end > start else { throw DomainError.validation("活动结束必须晚于开始") }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("INSERT INTO activities(id, created_at, updated_at, kind, started_at, ended_at, task_id, notes) VALUES (?,?,?,?,?,?,?,?);",
                       [.text(id), .int(now), .int(now), .text(kind), .int(DateUtils.millis(start)), .int(DateUtils.millis(end)),
                        taskID.map(SQLValue.text) ?? .null, notes.map(SQLValue.text) ?? .null])
        }
        let rows = try pool.read { db in try db.query("SELECT * FROM activities WHERE id = ?;", [.text(id)]) }
        return try Activity(row: rows[0])
    }

    public func runningActivity() -> Activity? {
        (try? pool.read { db in
            try db.query("SELECT * FROM activities WHERE ended_at IS NULL AND deleted_at IS NULL ORDER BY started_at DESC LIMIT 1;").first.map(Activity.init(row:))
        }) ?? nil
    }

    public func activities(from: Date, to: Date) -> [Activity] {
        (try? pool.read { db in
            try db.query("SELECT * FROM activities WHERE deleted_at IS NULL AND started_at < ? AND (ended_at IS NULL OR ended_at > ?) ORDER BY started_at;",
                         [.int(DateUtils.millis(to)), .int(DateUtils.millis(from))]).map(Activity.init(row:))
        }) ?? []
    }

    public func activities(on localDate: LocalDate, zone: TimeZone = .current) -> [Activity] {
        let interval = DateUtils.dayInterval(localDate, zone: zone)
        return activities(from: interval.start, to: interval.end)
    }
}
