import Foundation

public struct WorkoutRecord: Identifiable, Hashable, Sendable {
    public var id: String
    public var type: String
    public var localDate: String
    public var durationMinutes: Int?
    public var intensity: Int?
    public var notes: String
    public var sets: [ExerciseSet]

    public var setCount: Int { sets.count }
    public var volumeKg: Double {
        sets.reduce(0) { $0 + (($1.weightKg ?? 0) * Double($1.reps ?? 0)) }
    }

    public init(row: Row) throws {
        id = try row.requiredText("id")
        type = try row.requiredText("type")
        localDate = try row.requiredText("local_date")
        durationMinutes = row.int("duration_minutes").map(Int.init)
        intensity = row.int("intensity").map(Int.init)
        notes = row.text("notes") ?? ""
        sets = []
    }
}

public struct ExerciseSet: Identifiable, Hashable, Sendable {
    public var id: String
    public var workoutID: String
    public var exerciseName: String
    public var setIndex: Int
    public var weightKg: Double?
    public var reps: Int?
    public var distanceKm: Double?
    public var durationSeconds: Int?
    public var unit: String

    public var summary: String {
        var parts: [String] = []
        if let weightKg { parts.append("\(Int(weightKg)) kg") }
        if let reps { parts.append("\(reps) 次") }
        if let distanceKm { parts.append(String(format: "%.1f km", distanceKm)) }
        if let durationSeconds { parts.append("\(durationSeconds / 60) 分") }
        return parts.isEmpty ? "—" : parts.joined(separator: " × ")
    }

    public init(row: Row) throws {
        id = try row.requiredText("id")
        workoutID = try row.requiredText("workout_id")
        exerciseName = try row.requiredText("exercise_name")
        setIndex = Int(row.intOr("set_index"))
        weightKg = row.double("weight_kg")
        reps = row.int("reps").map(Int.init)
        distanceKm = row.double("distance_km")
        durationSeconds = row.int("duration_seconds").map(Int.init)
        unit = row.text("unit") ?? "count"
    }
}

public struct WorkoutTemplate: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var type: String
    public var itemsJSON: String

    public init(row: Row) throws {
        id = try row.requiredText("id")
        name = try row.requiredText("name")
        type = try row.requiredText("type")
        itemsJSON = row.text("items_json") ?? "[]"
    }
}

public enum SleepKind: String, Codable, Sendable {
    case night, nap
}

public struct SleepRecord: Identifiable, Hashable, Sendable {
    public var id: String
    public var sleepAt: Date
    public var wakeAt: Date
    public var zoneID: String
    public var quality: Int?
    public var energy: Int?
    public var score: Int?
    public var kind: SleepKind
    public var manualDurationMinutes: Int?
    public var correctionReason: String

    public var hours: Double {
        if let manualDurationMinutes { return Double(manualDurationMinutes) / 60.0 }
        return wakeAt.timeIntervalSince(sleepAt) / 3600.0
    }

    public init(row: Row) throws {
        id = try row.requiredText("id")
        sleepAt = DateUtils.date(millis: row.intOr("sleep_at"))
        wakeAt = DateUtils.date(millis: row.intOr("wake_at"))
        zoneID = row.text("zone") ?? DateUtils.currentZoneID
        quality = row.int("quality").map(Int.init)
        energy = row.int("energy").map(Int.init)
        score = row.int("sleep_score").map(Int.init)
        kind = SleepKind(rawValue: row.text("kind") ?? "night") ?? .night
        manualDurationMinutes = row.int("manual_duration_minutes").map(Int.init)
        correctionReason = row.text("correction_reason") ?? ""
    }
}

public struct Capability: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var definition: String
    public var subskills: String
    public var practiceMethods: String
    public var reviewPrompt: String
    public var evidencePolicy: String
    public var sortOrder: Int
    public var isActive: Bool
    public var layer: String

    public init(row: Row) throws {
        id = try row.requiredText("id")
        name = try row.requiredText("name")
        definition = row.text("definition") ?? ""
        subskills = row.text("subskills") ?? ""
        practiceMethods = row.text("practice_methods") ?? ""
        reviewPrompt = row.text("review_prompt") ?? ""
        evidencePolicy = row.text("evidence_policy") ?? ""
        sortOrder = Int(row.intOr("sort_order"))
        isActive = row.bool("is_active")
        layer = row.text("layer") ?? "core"
    }
}

public enum GoalStatus: String, Codable, CaseIterable, Sendable {
    case active, achieved, paused, abandoned

    public var label: String {
        switch self {
        case .active: return "进行中"
        case .achieved: return "已达成"
        case .paused: return "已暂停"
        case .abandoned: return "已放弃"
        }
    }
}

public struct GrowthGoal: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var direction: String
    public var outcome: String
    public var startDate: String?
    public var endDate: String?
    public var status: GoalStatus
    public var reviewDate: String?
    public var targetValue: Double?
    public var currentValue: Double?
    public var unit: String

    public init(row: Row) throws {
        id = try row.requiredText("id")
        title = try row.requiredText("title")
        direction = row.text("direction") ?? ""
        outcome = row.text("outcome") ?? ""
        startDate = row.text("start_date")
        endDate = row.text("end_date")
        status = GoalStatus(rawValue: row.text("status") ?? "active") ?? .active
        reviewDate = row.text("review_date")
        targetValue = row.double("target_value")
        currentValue = row.double("current_value")
        unit = row.text("unit") ?? ""
    }
}

public struct EvidenceLink: Identifiable, Hashable, Sendable {
    public var id: String
    public var capabilityID: String
    public var objectType: String
    public var objectID: String
    public var objectTitle: String
    public var userExplanation: String
    public var confidenceText: String
    public var observedAt: Date

    public init(row: Row) throws {
        id = try row.requiredText("id")
        capabilityID = try row.requiredText("capability_id")
        objectType = try row.requiredText("object_type")
        objectID = try row.requiredText("object_id")
        objectTitle = row.text("object_title") ?? ""
        userExplanation = row.text("user_explanation") ?? ""
        confidenceText = row.text("confidence_text") ?? ""
        observedAt = DateUtils.date(millis: row.intOr("observed_at"))
    }
}

public struct ExternalReference: Identifiable, Hashable, Sendable {
    public var id: String
    public var sourceSystem: String
    public var externalID: String
    public var title: String
    public var url: String
    public var snapshotNote: String
    public var observedAt: Date
}

// MARK: - Insights

public struct MetricSample: Hashable, Sendable, Identifiable {
    public var id: String { label }
    public var label: String
    public var value: Double
    public var unit: String

    public init(label: String, value: Double, unit: String) {
        self.label = label
        self.value = value
        self.unit = unit
    }
}

public struct InsightsSnapshot: Hashable, Sendable {
    public struct Bucket: Hashable, Identifiable, Sendable {
        public var id: String { label }
        public var label: String
        public var value: Double
        public var sampleCount: Int
    }

    public var rangeLabel: String
    public var sampleDays: Int
    public var missingDays: Int
    public var timeAllocation: [Bucket]
    public var taskCompletionRate: Double?
    public var plannedTaskCount: Int
    public var completedTaskCount: Int
    public var readingMinutes: Int
    public var booksFinished: Int
    public var writingDrafts: Int
    public var writingPublished: Int
    public var workoutDays: Int
    public var sleepMedianHours: Double?
    public var sleepNights: Int
    public var inputOutputPairs: Int
}


// MARK: - Compounding / accumulation

public struct AccumulationMonth: Identifiable, Hashable, Sendable {
    public var id: String { key }
    public var key: String          // yyyy-MM
    public var label: String        // 2026年3月
    public var readingMinutes: Int
    public var courseMinutes: Int
    public var researchMinutes: Int
    public var writingNotes: Int
    public var publishedNotes: Int
    public var reviewCount: Int
    public var workoutDays: Int
    public var activityMinutes: Int
    public var sleepNights: Int
    public var cumulativeReadingHours: Double
    public var cumulativeFocusHours: Double

    public init(key: String, label: String, readingMinutes: Int, courseMinutes: Int, researchMinutes: Int,
                writingNotes: Int, publishedNotes: Int, reviewCount: Int,
                workoutDays: Int, activityMinutes: Int, sleepNights: Int,
                cumulativeReadingHours: Double, cumulativeFocusHours: Double) {
        self.key = key
        self.label = label
        self.readingMinutes = readingMinutes
        self.courseMinutes = courseMinutes
        self.researchMinutes = researchMinutes
        self.writingNotes = writingNotes
        self.publishedNotes = publishedNotes
        self.reviewCount = reviewCount
        self.workoutDays = workoutDays
        self.activityMinutes = activityMinutes
        self.sleepNights = sleepNights
        self.cumulativeReadingHours = cumulativeReadingHours
        self.cumulativeFocusHours = cumulativeFocusHours
    }
}

public struct AccumulationReport: Sendable {
    public var months: [AccumulationMonth]
    public var totalReadingMinutes: Int
    public var totalCourseMinutes: Int
    public var totalResearchMinutes: Int
    public var totalReviewCount: Int
    public var totalWritingNotes: Int
    public var totalPublishedNotes: Int
    public var totalWorkoutDays: Int
    public var totalActivityMinutes: Int
    public var totalSleepNights: Int
    public var activeMonths: Int
    public var streakMonths: Int
    public var currentMonth: AccumulationMonth?
}
