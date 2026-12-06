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


extension InsightsService {
    /// 复利账本：近 N 个月的累计阅读、写作、训练与活动。
    /// 只统计实际记录；缺失月份保留为 0，不做趋势推断。
    public func accumulation(monthsBack: Int = 12, endingAt date: Date = Date(), zone: TimeZone = .current) -> AccumulationReport {
        let monthsBack = max(2, monthsBack)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let currentMonthStart = DateUtils.monthInterval(containing: date, zone: zone).start
        let start = cal.date(byAdding: .month, value: -(monthsBack - 1), to: currentMonthStart)!
        let end = DateUtils.monthInterval(containing: date, zone: zone).end
        let startMillis = DateUtils.millis(start)
        let endMillis = DateUtils.millis(end)

        let sessions = (try? pool.read { db in
            try db.query("SELECT started_at, ended_at FROM reading_sessions WHERE deleted_at IS NULL AND started_at < ? AND ended_at > ?;",
                         [.int(endMillis), .int(startMillis)]).map { (start: $0.intOr("started_at"), end: $0.intOr("ended_at")) }
        }) ?? []
        let notes = (try? pool.read { db in
            try db.query("SELECT kind, status, created_at FROM notes WHERE deleted_at IS NULL AND created_at >= ? AND created_at < ?;",
                         [.int(startMillis), .int(endMillis)]).map { (kind: $0.text("kind") ?? "", status: $0.text("status") ?? "draft", created: $0.intOr("created_at")) }
        }) ?? []
        let workouts = (try? pool.read { db in
            try db.query("SELECT local_date FROM workouts WHERE deleted_at IS NULL AND local_date >= ? AND local_date <= ?;",
                         [.text(DateUtils.localDateString(start, zone: zone)), .text(DateUtils.localDateString(end.addingTimeInterval(-1), zone: zone))]).compactMap { $0.text("local_date") }
        }) ?? []
        let activities = (try? pool.read { db in
            try db.query("SELECT started_at, ended_at FROM activities WHERE deleted_at IS NULL AND ended_at IS NOT NULL AND started_at < ? AND ended_at > ?;",
                         [.int(endMillis), .int(startMillis)]).map { (start: $0.intOr("started_at"), end: $0.intOr("ended_at")) }
        }) ?? []
        let sleep = (try? pool.read { db in
            try db.query("SELECT wake_at FROM sleep_records WHERE deleted_at IS NULL AND wake_at >= ? AND wake_at < ?;",
                         [.int(startMillis), .int(endMillis)]).map { $0.intOr("wake_at") }
        }) ?? []
        let events = (try? pool.read { db in
            try db.query("""
            SELECT title, start_at, end_at, zone, all_day, recurrence_rule, category
            FROM events WHERE deleted_at IS NULL;
            """).map { row in
                (title: row.text("title") ?? "", start: row.intOr("start_at"), end: row.intOr("end_at"),
                 zone: row.text("zone") ?? DateUtils.currentZoneID,
                 allDay: row.bool("all_day"), rule: row.text("recurrence_rule"), category: row.text("category"))
            }
        }) ?? []

        func key(for millis: Int64) -> String {
            String(DateUtils.localDateString(DateUtils.date(millis: millis), zone: zone).prefix(7))
        }
        func key(for date: Date) -> String {
            String(DateUtils.localDateString(date, zone: zone).prefix(7))
        }

        var readingByMonth: [String: Int] = [:]
        for session in sessions {
            let overlap = max(0, min(session.end, endMillis) - max(session.start, startMillis))
            readingByMonth[key(for: session.start), default: 0] += Int(overlap / 60000)
        }
        var writingByMonth: [String: Int] = [:]
        var publishedByMonth: [String: Int] = [:]
        for note in notes where ["article", "thinkingNote", "readingNote"].contains(note.kind) {
            writingByMonth[key(for: note.created), default: 0] += 1
            if note.status == "published" { publishedByMonth[key(for: note.created), default: 0] += 1 }
        }
        var workoutByMonth: [String: Set<String>] = [:]
        for day in workouts { workoutByMonth[String(day.prefix(7)), default: []].insert(day) }
        var activityByMonth: [String: Int] = [:]
        for activity in activities {
            let overlap = max(0, min(activity.end, endMillis) - max(activity.start, startMillis))
            activityByMonth[key(for: activity.start), default: 0] += Int(overlap / 60000)
        }
        var sleepByMonth: [String: Set<String>] = [:]
        for wake in sleep { sleepByMonth[key(for: wake), default: []].insert(DateUtils.localDateString(DateUtils.date(millis: wake), zone: zone)) }

        var courseByMonth: [String: Int] = [:]
        var researchByMonth: [String: Int] = [:]
        for event in events where !event.allDay {
            let eventZone = DateUtils.zone(event.zone)
            let baseStart = DateUtils.date(millis: event.start)
            let baseEnd = DateUtils.date(millis: event.end)
            let category = EventCategory(rawValue: event.category ?? "") ?? EventCategory.infer(event.title)
            guard category == .course || category == .research else { continue }
            var occurrences: [(start: Date, end: Date)] = []
            if let rule = RecurrenceRule.parse(event.rule) {
                occurrences = rule.expand(start: baseStart, end: baseEnd, zone: eventZone, rangeStart: start, rangeEnd: end)
            } else if baseStart < end && baseEnd > start {
                occurrences = [(baseStart, baseEnd)]
            }
            for occurrence in occurrences {
                let overlap = max(0, min(DateUtils.millis(occurrence.end), endMillis) - max(DateUtils.millis(occurrence.start), startMillis))
                guard overlap > 0 else { continue }
                let month = key(for: occurrence.start)
                if category == .course {
                    courseByMonth[month, default: 0] += Int(overlap / 60000)
                } else {
                    researchByMonth[month, default: 0] += Int(overlap / 60000)
                }
            }
        }
        var reviewByMonth: [String: Int] = [:]
        for note in notes where note.kind == "dailyReflection" {
            reviewByMonth[key(for: note.created), default: 0] += 1
        }

        var monthList: [AccumulationMonth] = []
        var cumulative = 0.0
        var cumulativeFocus = 0.0
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy年M月"
        for index in 0..<monthsBack {
            let monthStart = cal.date(byAdding: .month, value: index, to: start)!
            let key = key(for: monthStart)
            let minutes = readingByMonth[key] ?? 0
            let course = courseByMonth[key] ?? 0
            let research = researchByMonth[key] ?? 0
            cumulative += Double(minutes) / 60.0
            cumulativeFocus += Double(minutes + course + research) / 60.0
            monthList.append(AccumulationMonth(
                key: key,
                label: formatter.string(from: monthStart),
                readingMinutes: minutes,
                courseMinutes: course,
                researchMinutes: research,
                writingNotes: writingByMonth[key] ?? 0,
                publishedNotes: publishedByMonth[key] ?? 0,
                reviewCount: reviewByMonth[key] ?? 0,
                workoutDays: workoutByMonth[key]?.count ?? 0,
                activityMinutes: activityByMonth[key] ?? 0,
                sleepNights: sleepByMonth[key]?.count ?? 0,
                cumulativeReadingHours: cumulative,
                cumulativeFocusHours: cumulativeFocus
            ))
        }

        let active = monthList.filter { $0.readingMinutes > 0 || $0.courseMinutes > 0 || $0.researchMinutes > 0 || $0.writingNotes > 0 || $0.reviewCount > 0 || $0.workoutDays > 0 || $0.activityMinutes > 0 }
        var streak = 0
        for month in monthList.reversed() {
            if month.readingMinutes > 0 || month.courseMinutes > 0 || month.researchMinutes > 0 || month.writingNotes > 0 || month.reviewCount > 0 || month.workoutDays > 0 || month.activityMinutes > 0 {
                streak += 1
            } else {
                break
            }
        }

        return AccumulationReport(
            months: monthList,
            totalReadingMinutes: monthList.reduce(0) { $0 + $1.readingMinutes },
            totalCourseMinutes: monthList.reduce(0) { $0 + $1.courseMinutes },
            totalResearchMinutes: monthList.reduce(0) { $0 + $1.researchMinutes },
            totalReviewCount: monthList.reduce(0) { $0 + $1.reviewCount },
            totalWritingNotes: monthList.reduce(0) { $0 + $1.writingNotes },
            totalPublishedNotes: monthList.reduce(0) { $0 + $1.publishedNotes },
            totalWorkoutDays: monthList.reduce(0) { $0 + $1.workoutDays },
            totalActivityMinutes: monthList.reduce(0) { $0 + $1.activityMinutes },
            totalSleepNights: monthList.reduce(0) { $0 + $1.sleepNights },
            activeMonths: active.count,
            streakMonths: streak,
            currentMonth: monthList.last
        )
    }
}
