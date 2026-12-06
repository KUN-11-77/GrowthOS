import Foundation

public struct ExerciseSetInput: Sendable {
    public var exerciseName: String
    public var setIndex: Int
    public var weightKg: Double?
    public var reps: Int?
    public var distanceKm: Double?
    public var durationSeconds: Int?
    public var unit: String

    public init(exerciseName: String, setIndex: Int = 0, weightKg: Double? = nil, reps: Int? = nil,
                distanceKm: Double? = nil, durationSeconds: Int? = nil, unit: String = "kg") {
        self.exerciseName = exerciseName
        self.setIndex = setIndex
        self.weightKg = weightKg
        self.reps = reps
        self.distanceKm = distanceKm
        self.durationSeconds = durationSeconds
        self.unit = unit
    }
}

public final class HealthService {
    private let pool: DatabasePool
    private let audit: AuditService?

    public init(pool: DatabasePool, audit: AuditService? = nil) {
        self.pool = pool
        self.audit = audit
    }

    // MARK: - Workouts

    public func workouts(limit: Int = 100) -> [WorkoutRecord] {
        let rows = (try? pool.read { db in
            try db.query("SELECT * FROM workouts WHERE deleted_at IS NULL ORDER BY local_date DESC, created_at DESC LIMIT ?;", [.int(Int64(limit))])
        }) ?? []
        return rows.compactMap { row -> WorkoutRecord? in
            guard var workout = try? WorkoutRecord(row: row) else { return nil }
            workout.sets = sets(workoutID: workout.id)
            return workout
        }
    }

    public func workouts(on date: LocalDate) -> [WorkoutRecord] {
        workouts(limit: 1000).filter { $0.localDate == date.value }
    }

    public func sets(workoutID: String) -> [ExerciseSet] {
        (try? pool.read { db in
            try db.query("SELECT * FROM exercise_sets WHERE workout_id = ? AND deleted_at IS NULL ORDER BY set_index;", [.text(workoutID)]).map(ExerciseSet.init(row:))
        }) ?? []
    }

    @discardableResult
    public func addWorkout(type: String, localDate: String, durationMinutes: Int?, intensity: Int?,
                           notes: String = "", sets inputs: [ExerciseSetInput] = []) throws -> WorkoutRecord {
        guard LocalDate(localDate) != nil else { throw DomainError.validation("训练日期格式无效") }
        if let intensity, !(1...5).contains(intensity) { throw DomainError.validation("主观强度需在 1–5 之间") }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("INSERT INTO workouts(id, created_at, updated_at, type, local_date, duration_minutes, intensity, notes) VALUES (?,?,?,?,?,?,?,?);",
                       [.text(id), .int(now), .int(now), .text(type), .text(localDate),
                        durationMinutes.map { .int(Int64($0)) } ?? .null,
                        intensity.map { .int(Int64($0)) } ?? .null, .text(notes)])
            for input in inputs {
                try db.run("""
                INSERT INTO exercise_sets(id, created_at, updated_at, workout_id, exercise_name, set_index, weight_kg, reps, distance_km, duration_seconds, unit)
                VALUES (?,?,?,?,?,?,?,?,?,?,?);
""",
                [.text(UUIDv7.generate()), .int(now), .int(now), .text(id), .text(input.exerciseName), .int(Int64(input.setIndex)),
                 input.weightKg.map(SQLValue.double) ?? .null, input.reps.map { .int(Int64($0)) } ?? .null,
                 input.distanceKm.map(SQLValue.double) ?? .null, input.durationSeconds.map { .int(Int64($0)) } ?? .null,
                 .text(input.unit)])
            }
        }
        audit?.record("create", type: .workout, id: id)
        return workouts(limit: 1000).first { $0.id == id }!
    }

    public func deleteWorkout(_ id: String) throws {
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run("UPDATE workouts SET deleted_at = ?, updated_at = ? WHERE id = ?;", [.int(now), .int(now), .text(id)])
        }
    }

    public func templates() -> [WorkoutTemplate] {
        (try? pool.read { db in try db.query("SELECT * FROM workout_templates WHERE deleted_at IS NULL ORDER BY name;").map(WorkoutTemplate.init(row:)) }) ?? []
    }

    public func workoutDayCount(from: Date, to: Date, zone: TimeZone = .current) -> Int {
        let rows = (try? pool.read { db in
            try db.query("SELECT DISTINCT local_date FROM workouts WHERE deleted_at IS NULL AND local_date >= ? AND local_date < ?;",
                         [.text(DateUtils.localDateString(from, zone: zone)), .text(DateUtils.localDateString(to, zone: zone))])
        }) ?? []
        return rows.count
    }

    // MARK: - Sleep

    public func sleepRecords(limit: Int = 90) -> [SleepRecord] {
        (try? pool.read { db in
            try db.query("SELECT * FROM sleep_records WHERE deleted_at IS NULL ORDER BY sleep_at DESC LIMIT ?;", [.int(Int64(limit))]).map(SleepRecord.init(row:))
        }) ?? []
    }

    public func latestSleep() -> SleepRecord? {
        sleepRecords(limit: 1).first
    }

    @discardableResult
    public func addSleep(sleepAt: Date, wakeAt: Date, quality: Int? = nil, energy: Int? = nil,
                         score: Int? = nil, kind: SleepKind = .night, manualDurationMinutes: Int? = nil,
                         correctionReason: String = "") throws -> SleepRecord {
        guard wakeAt > sleepAt else { throw DomainError.validation("起床时间必须晚于入睡时间") }
        if let quality, !(1...5).contains(quality) { throw DomainError.validation("睡眠质量需在 1–5 之间") }
        if let energy, !(1...5).contains(energy) { throw DomainError.validation("精力需在 1–5 之间") }
        if let score, !(0...100).contains(score) { throw DomainError.validation("睡眠评分需在 0–100 之间") }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("""
            INSERT INTO sleep_records(id, created_at, updated_at, sleep_at, wake_at, zone, quality, energy, sleep_score, kind, manual_duration_minutes, correction_reason)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?);
""",
            [.text(id), .int(now), .int(now), .int(DateUtils.millis(sleepAt)), .int(DateUtils.millis(wakeAt)),
             .text(DateUtils.currentZoneID), quality.map { .int(Int64($0)) } ?? .null, energy.map { .int(Int64($0)) } ?? .null,
             score.map { .int(Int64($0)) } ?? .null,
             .text(kind.rawValue), manualDurationMinutes.map { .int(Int64($0)) } ?? .null, .text(correctionReason)])
        }
        audit?.record("create", type: .workout, id: id)
        return sleepRecords(limit: 1).first!
    }

    public func updateSleep(_ id: String, wakeAt: Date? = nil, quality: Int? = nil, energy: Int? = nil,
                            score: Int? = nil, manualMinutes: Int? = nil, reason: String = "") throws {
        try pool.write { db in
            var assignments: [String] = []
            var params: [SQLValue] = []
            if let wakeAt { assignments.append("wake_at = ?"); params.append(.int(DateUtils.millis(wakeAt))) }
            if let quality { assignments.append("quality = ?"); params.append(.int(Int64(quality))) }
            if let energy { assignments.append("energy = ?"); params.append(.int(Int64(energy))) }
            if let score { assignments.append("sleep_score = ?"); params.append(.int(Int64(score))) }
            if let manualMinutes { assignments.append("manual_duration_minutes = ?"); params.append(.int(Int64(manualMinutes))) }
            if !reason.isEmpty { assignments.append("correction_reason = ?"); params.append(.text(reason)) }
            guard !assignments.isEmpty else { return }
            assignments.append("updated_at = ?"); params.append(.int(DateUtils.nowMillis()))
            params.append(.text(id))
            try db.run("UPDATE sleep_records SET \(assignments.joined(separator: ", ")) WHERE id = ?;", params)
        }
    }

    public func deleteSleep(_ id: String) throws {
        try pool.write { db in
            try db.run("UPDATE sleep_records SET deleted_at = ?, updated_at = ? WHERE id = ?;",
                       [.int(DateUtils.nowMillis()), .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    /// 7/30 天睡眠中位数；缺失夜晚单独返回，不当作 0。
    public func sleepStats(days: Int, endingAt date: Date = Date(), zone: TimeZone = .current) -> (median: Double?, nights: Int, missing: Int) {
        let end = DateUtils.localDateString(date, zone: zone)
        let endDate = LocalDate(end)!
        let startDate = endDate.adding(days: -(days - 1))
        let records = sleepRecords(limit: 900).filter { record in
            let d = DateUtils.localDateString(record.wakeAt, zone: zone)
            return d >= startDate.value && d <= end
        }.filter { $0.kind == .night }
        let values = records.map(\.hours).sorted()
        let median: Double?
        if values.isEmpty {
            median = nil
        } else if values.count % 2 == 1 {
            median = values[values.count / 2]
        } else {
            median = (values[values.count / 2 - 1] + values[values.count / 2]) / 2
        }
        let distinct = Set(records.map { DateUtils.localDateString($0.wakeAt, zone: zone) }).count
        return (median, distinct, max(0, days - distinct))
    }
}
