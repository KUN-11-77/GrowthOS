import Foundation

public enum InsightRange: String, CaseIterable, Sendable {
    case week, month, quarter

    public var label: String {
        switch self {
        case .week: return "本周"
        case .month: return "本月"
        case .quarter: return "本季度"
        }
    }

    public func interval(containing date: Date = Date(), zone: TimeZone = .current) -> (start: Date, end: Date) {
        switch self {
        case .week: return DateUtils.weekInterval(containing: date, zone: zone)
        case .month: return DateUtils.monthInterval(containing: date, zone: zone)
        case .quarter: return DateUtils.quarterInterval(containing: date, zone: zone)
        }
    }
}

public final class InsightsService {
    private let pool: DatabasePool

    public init(pool: DatabasePool) { self.pool = pool }

    public func snapshot(range: InsightRange, zone: TimeZone = .current) -> InsightsSnapshot {
        let (start, end) = range.interval(zone: zone)
        let startMillis = DateUtils.millis(start)
        let endMillis = DateUtils.millis(end)
        let days = max(1, Int(round(end.timeIntervalSince(start) / 86400)))

        // 时间分配：按 Activity 分类求和，未记录不虚构。
        let activities = (try? pool.read { db in
            try db.query("SELECT kind, started_at, ended_at FROM activities WHERE deleted_at IS NULL AND ended_at IS NOT NULL AND started_at < ? AND ended_at > ?;",
                         [.int(endMillis), .int(startMillis)]).map { row in
                (kind: row.text("kind") ?? "其他", started: row.intOr("started_at"), ended: row.intOr("ended_at"))
            }
        }) ?? []
        var perKind: [String: (seconds: Double, count: Int)] = [:]
        for activity in activities {
            let overlap = Double(min(activity.ended, endMillis) - max(activity.started, startMillis)) / 1000.0
            guard overlap > 0 else { continue }
            var entry = perKind[activity.kind] ?? (0, 0)
            entry.seconds += overlap
            entry.count += 1
            perKind[activity.kind] = entry
        }
        let timeBuckets = perKind.map { key, value in
            InsightsSnapshot.Bucket(label: key, value: value.seconds / 60.0, sampleCount: value.count)
        }.sorted { $0.value > $1.value }

        // 任务完成率：分母为期间计划完成的任务（有到期日）。
        let taskRows = (try? pool.read { db in
            try db.query("SELECT status, due_local_date, completed_at FROM tasks WHERE deleted_at IS NULL;")
        }) ?? []
        let startLocal = DateUtils.localDateString(start, zone: zone)
        let endLocal = DateUtils.localDateString(end.addingTimeInterval(-1), zone: zone)
        let planned = taskRows.filter { row in
            guard let due = row.text("due_local_date") else { return false }
            return due >= startLocal && due <= endLocal
        }
        let completed = planned.filter { $0.text("status") == "done" }
        let rate: Double? = planned.isEmpty ? nil : Double(completed.count) / Double(planned.count)

        // 阅读：合并重叠区间，避免同一时间重复计算。
        let sessions = (try? pool.read { db in
            try db.query("SELECT started_at, ended_at FROM reading_sessions WHERE deleted_at IS NULL AND started_at < ? AND ended_at > ?;",
                         [.int(endMillis), .int(startMillis)]).map { (start: max($0.intOr("started_at"), startMillis), end: min($0.intOr("ended_at"), endMillis)) }
        }) ?? []
        var merged: [(Int64, Int64)] = []
        for s in sessions.sorted(by: { $0.start < $1.start }) where s.end > s.start {
            if var last = merged.last, s.start <= last.1 {
                last.1 = max(last.1, s.end)
                merged[merged.count - 1] = last
            } else {
                merged.append((s.start, s.end))
            }
        }
        let readingMinutes = Int(merged.reduce(0.0) { $0 + Double($1.1 - $1.0) / 60000.0 })

        let finishedBooks = (try? pool.read { db in
            Int(try db.scalarInt("""
            SELECT COUNT(DISTINCT book_id) AS v FROM reading_cycles
            WHERE status = 'finished' AND end_date >= ? AND end_date <= ? AND deleted_at IS NULL;
""",
            [.text(startLocal), .text(endLocal)]))
        }) ?? 0

        let writingRows = (try? pool.read { db in
            try db.query("SELECT status, COUNT(*) AS c FROM notes WHERE deleted_at IS NULL AND updated_at >= ? AND updated_at < ? GROUP BY status;",
                         [.int(startMillis), .int(endMillis)])
        }) ?? []
        var drafts = 0, published = 0
        for row in writingRows {
            if row.text("status") == "published" { published = Int(row.intOr("c")) }
            if row.text("status") == "draft" { drafts = Int(row.intOr("c")) }
        }

        let workoutDays = (try? pool.read { db in
            try db.query("SELECT COUNT(DISTINCT local_date) AS v FROM workouts WHERE deleted_at IS NULL AND local_date >= ? AND local_date <= ?;",
                         [.text(startLocal), .text(endLocal)]).first?.intOr("v")
        }) ?? 0

        let sleepRows = (try? pool.read { db in
            try db.query("SELECT sleep_at, wake_at, manual_duration_minutes, kind FROM sleep_records WHERE deleted_at IS NULL AND sleep_at < ? AND wake_at > ?;",
                         [.int(endMillis), .int(startMillis)])
        }) ?? []
        let sleepHours = sleepRows.filter { $0.text("kind") != "nap" }.map { row -> Double in
            if let manual = row.int("manual_duration_minutes") { return Double(manual) / 60.0 }
            return Double(row.intOr("wake_at") - row.intOr("sleep_at")) / 3600000.0
        }.sorted()
        let sleepMedian: Double?
        if sleepHours.isEmpty {
            sleepMedian = nil
        } else if sleepHours.count % 2 == 1 {
            sleepMedian = sleepHours[sleepHours.count / 2]
        } else {
            sleepMedian = (sleepHours[sleepHours.count / 2 - 1] + sleepHours[sleepHours.count / 2]) / 2
        }

        let pairs = (try? pool.read { db in
            Int(try db.scalarInt("""
            SELECT COUNT(*) AS v FROM object_links
            WHERE created_at >= ? AND created_at < ? AND (
                (from_type IN ('book','sourceItem','source') AND to_type IN ('note','decision','principle'))
                OR (from_type = 'note' AND to_type IN ('note','article','decision'))
            );
""", [.int(startMillis), .int(endMillis)]))
        }) ?? 0

        // 样本日：任何活动/阅读/训练/睡眠记录覆盖的日期数。
        var sampleDates = Set<String>()
        for activity in activities {
            sampleDates.insert(DateUtils.localDateString(DateUtils.date(millis: activity.started), zone: zone))
        }
        for s in sessions {
            sampleDates.insert(DateUtils.localDateString(DateUtils.date(millis: s.start), zone: zone))
        }
        for row in sleepRows {
            sampleDates.insert(DateUtils.localDateString(DateUtils.date(millis: row.intOr("wake_at")), zone: zone))
        }
        let workoutDates = (try? pool.read { db in
            try db.query("SELECT DISTINCT local_date FROM workouts WHERE deleted_at IS NULL AND local_date >= ? AND local_date <= ?;",
                         [.text(startLocal), .text(endLocal)]).compactMap { $0.text("local_date") }
        }) ?? []
        sampleDates.formUnion(workoutDates)
        let sampleDays = min(days, sampleDates.count)
        let missing = max(0, days - sampleDays)

        return InsightsSnapshot(
            rangeLabel: range.label,
            sampleDays: sampleDays,
            missingDays: missing,
            timeAllocation: timeBuckets,
            taskCompletionRate: rate,
            plannedTaskCount: planned.count,
            completedTaskCount: completed.count,
            readingMinutes: readingMinutes,
            booksFinished: finishedBooks,
            writingDrafts: drafts,
            writingPublished: published,
            workoutDays: Int(workoutDays),
            sleepMedianHours: sleepMedian,
            sleepNights: sleepRows.count,
            inputOutputPairs: pairs
        )
    }

    /// 周复盘事实卡：按天汇总，供用户选用或删除，不自动生成因果结论。
    public func weeklyFacts(containing date: Date = Date(), zone: TimeZone = .current) -> [String] {
        let (start, end) = DateUtils.weekInterval(containing: date, zone: zone)
        var facts: [String] = []
        let tasks = (try? pool.read { db in
            try db.query("SELECT title, status, completed_at FROM tasks WHERE deleted_at IS NULL AND completed_at >= ? AND completed_at < ? ORDER BY completed_at;",
                         [.int(DateUtils.millis(start)), .int(DateUtils.millis(end))])
        }) ?? []
        for task in tasks {
            facts.append("完成任务：\(task.text("title") ?? "")")
        }
        let sessions = (try? pool.read { db in
            try db.query("""
            SELECT b.title, rs.started_at, rs.ended_at FROM reading_sessions rs JOIN books b ON b.id = rs.book_id
            WHERE rs.deleted_at IS NULL AND rs.started_at >= ? AND rs.started_at < ? ORDER BY rs.started_at;
""",
            [.int(DateUtils.millis(start)), .int(DateUtils.millis(end))])
        }) ?? []
        for session in sessions {
            let minutes = Int((session.intOr("ended_at") - session.intOr("started_at")) / 60000)
            facts.append("阅读：《\(session.text("title") ?? "")》\(minutes) 分钟")
        }
        let workouts = (try? pool.read { db in
            try db.query("SELECT type, local_date, duration_minutes FROM workouts WHERE deleted_at IS NULL AND local_date >= ? AND local_date <= ? ORDER BY local_date;",
                         [.text(DateUtils.localDateString(start, zone: zone)), .text(DateUtils.localDateString(end.addingTimeInterval(-1), zone: zone))])
        }) ?? []
        for workout in workouts {
            facts.append("训练：\(workout.text("type") ?? "")（\(workout.intOr("duration_minutes")) 分钟）")
        }
        let writing = (try? pool.read { db in
            try db.query("SELECT title, updated_at FROM notes WHERE deleted_at IS NULL AND updated_at >= ? AND updated_at < ? AND kind IN ('article','thinkingNote','readingNote');",
                         [.int(DateUtils.millis(start)), .int(DateUtils.millis(end))])
        }) ?? []
        for note in writing {
            facts.append("写作：\(note.text("title") ?? "无标题")")
        }
        return facts
    }
}
