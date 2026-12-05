import Foundation

public enum TaskStatus: String, Codable, CaseIterable, Sendable {
    case inbox, planned, doing, done, cancelled

    public var label: String {
        switch self {
        case .inbox: return "未整理"
        case .planned: return "已计划"
        case .doing: return "进行中"
        case .done: return "已完成"
        case .cancelled: return "已取消"
        }
    }
}

public struct TaskItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var status: TaskStatus
    public var dueLocalDate: String?
    public var priority: Int
    public var estimateMinutes: Int?
    public var goalID: String?
    public var notes: String?
    public var completedAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var version: Int

    public var isDone: Bool { status == .done }
    public var isOpen: Bool { status == .inbox || status == .planned || status == .doing }

    public init(row: Row) throws {
        id = try row.requiredText("id")
        title = try row.requiredText("title")
        status = TaskStatus(rawValue: row.text("status") ?? "inbox") ?? .inbox
        dueLocalDate = row.text("due_local_date")
        priority = Int(row.intOr("priority"))
        estimateMinutes = row.int("estimate_minutes").map(Int.init)
        goalID = row.text("goal_id")
        notes = row.text("notes")
        completedAt = row.int("completed_at").map(DateUtils.date(millis:))
        createdAt = DateUtils.date(millis: row.intOr("created_at"))
        updatedAt = DateUtils.date(millis: row.intOr("updated_at"))
        deletedAt = row.int("deleted_at").map(DateUtils.date(millis:))
        version = Int(row.intOr("version", 1))
    }
}

public struct FocusItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var localDate: String
    public var taskID: String
    public var sortOrder: Int
    public var task: TaskItem?

    public init(row: Row) throws {
        id = try row.requiredText("id")
        localDate = try row.requiredText("local_date")
        taskID = try row.requiredText("task_id")
        sortOrder = Int(row.intOr("sort_order"))
        task = nil
    }
}

public struct CalendarEvent: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var startAt: Date
    public var endAt: Date
    public var zoneID: String
    public var allDay: Bool
    public var startLocalDate: String?
    public var endLocalDate: String?
    public var location: String?
    public var notes: String?
    public var recurrenceRule: String?
    public var recurrenceUntil: Date?
    public var predecessorID: String?
    public var reminderMinutes: Int?
    public var category: String?
    public var version: Int

    public var isRecurring: Bool { recurrenceRule != nil && !recurrenceRule!.isEmpty }
    public var duration: TimeInterval { endAt.timeIntervalSince(startAt) }

    public init(row: Row) throws {
        id = try row.requiredText("id")
        title = try row.requiredText("title")
        startAt = DateUtils.date(millis: row.intOr("start_at"))
        endAt = DateUtils.date(millis: row.intOr("end_at"))
        zoneID = row.text("zone") ?? DateUtils.currentZoneID
        allDay = row.bool("all_day")
        startLocalDate = row.text("start_local_date")
        endLocalDate = row.text("end_local_date")
        location = row.text("location")
        notes = row.text("notes")
        recurrenceRule = row.text("recurrence_rule")
        recurrenceUntil = row.int("recurrence_until").map(DateUtils.date(millis:))
        predecessorID = row.text("predecessor_id")
        reminderMinutes = row.int("reminder_minutes").map(Int.init)
        category = row.text("category")
        version = Int(row.intOr("version", 1))
    }
}

public struct EventOccurrence: Identifiable, Hashable, Sendable {
    public var event: CalendarEvent
    public var occurrenceStart: Date
    public var start: Date
    public var end: Date
    public var isCancelled: Bool

    public var id: String { "\(event.id)_\(DateUtils.millis(occurrenceStart))" }

    public init(event: CalendarEvent, occurrenceStart: Date, start: Date, end: Date, isCancelled: Bool) {
        self.event = event
        self.occurrenceStart = occurrenceStart
        self.start = start
        self.end = end
        self.isCancelled = isCancelled
    }
}

public struct TimeBlock: Identifiable, Hashable, Sendable {
    public var id: String
    public var taskID: String
    public var startAt: Date
    public var endAt: Date
    public var version: Int
    public var taskTitle: String?

    public init(row: Row) throws {
        id = try row.requiredText("id")
        taskID = try row.requiredText("task_id")
        startAt = DateUtils.date(millis: row.intOr("start_at"))
        endAt = DateUtils.date(millis: row.intOr("end_at"))
        version = Int(row.intOr("version", 1))
        taskTitle = nil
    }
}

public struct Activity: Identifiable, Hashable, Sendable {
    public var id: String
    public var kind: String
    public var startedAt: Date
    public var endedAt: Date?
    public var taskID: String?
    public var notes: String?

    public var durationMinutes: Int? {
        guard let endedAt else { return nil }
        return Int(endedAt.timeIntervalSince(startedAt) / 60)
    }

    public init(row: Row) throws {
        id = try row.requiredText("id")
        kind = try row.requiredText("kind")
        startedAt = DateUtils.date(millis: row.intOr("started_at"))
        endedAt = row.int("ended_at").map(DateUtils.date(millis:))
        taskID = row.text("task_id")
        notes = row.text("notes")
    }
}

public enum NoteKind: String, Codable, CaseIterable, Sendable {
    case dailyJournal, dailyReflection, weeklyReview, monthlyReview, quarterlyReview, annualReview
    case decision, principle, readingNote, thinkingNote, article, projectRetro, freeform

    public var label: String {
        switch self {
        case .dailyJournal: return "每日记录"
        case .dailyReflection: return "每日复盘"
        case .weeklyReview: return "每周复盘"
        case .monthlyReview: return "每月复盘"
        case .quarterlyReview: return "每季复盘"
        case .annualReview: return "年度复盘"
        case .decision: return "决策日志"
        case .principle: return "原则"
        case .readingNote: return "阅读笔记"
        case .thinkingNote: return "思考笔记"
        case .article: return "独立文章"
        case .projectRetro: return "项目复盘"
        case .freeform: return "自由笔记"
        }
    }

    public var isReview: Bool {
        [.weeklyReview, .monthlyReview, .quarterlyReview, .annualReview, .projectRetro].contains(self)
    }
}

public struct Note: Identifiable, Hashable, Sendable {
    public var id: String
    public var kind: NoteKind
    public var title: String
    public var bodyMD: String
    public var privacyLevel: String
    public var status: String
    public var publishedAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var version: Int

    public var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        let firstLine = bodyMD.split(separator: "\n").first.map(String.init) ?? ""
        return firstLine.isEmpty ? "无标题笔记" : String(firstLine.prefix(60))
    }

    public init(row: Row) throws {
        id = try row.requiredText("id")
        kind = NoteKind(rawValue: row.text("kind") ?? "freeform") ?? .freeform
        title = row.text("title") ?? ""
        bodyMD = row.text("body_md") ?? ""
        privacyLevel = row.text("privacy_level") ?? "private"
        status = row.text("status") ?? "draft"
        publishedAt = row.int("published_at").map(DateUtils.date(millis:))
        createdAt = DateUtils.date(millis: row.intOr("created_at"))
        updatedAt = DateUtils.date(millis: row.intOr("updated_at"))
        deletedAt = row.int("deleted_at").map(DateUtils.date(millis:))
        version = Int(row.intOr("version", 1))
    }
}

public struct NoteVersion: Identifiable, Hashable, Sendable {
    public var id: String
    public var version: Int
    public var savedAt: Date
    public var reason: String
}

public struct JournalEntry: Identifiable, Hashable, Sendable {
    public var id: String
    public var kind: NoteKind
    public var localDate: String
    public var noteID: String

    public init(row: Row) throws {
        id = try row.requiredText("id")
        kind = NoteKind(rawValue: row.text("kind") ?? "daily") ?? .dailyJournal
        localDate = try row.requiredText("local_date")
        noteID = try row.requiredText("note_id")
    }
}

public struct DecisionEntry: Identifiable, Hashable, Sendable {
    public var id: String
    public var question: String
    public var context: String
    public var options: [String]
    public var chosenOption: String
    public var expectedOutcome: String
    public var confidence: String
    public var assumptions: String
    public var disconfirming: String
    public var reviewLocalDate: String?
    public var outcome: String
    public var reviewedAt: Date?
    public var noteID: String?
    public var createdAt: Date

    public init(row: Row) throws {
        id = try row.requiredText("id")
        question = try row.requiredText("question")
        context = row.text("context") ?? ""
        let json = row.text("options_json") ?? "[]"
        if let data = json.data(using: .utf8),
           let list = try? JSONDecoder().decode([String].self, from: data) {
            options = list
        } else {
            options = []
        }
        chosenOption = row.text("chosen_option") ?? ""
        expectedOutcome = row.text("expected_outcome") ?? ""
        confidence = row.text("confidence") ?? ""
        assumptions = row.text("assumptions") ?? ""
        disconfirming = row.text("disconfirming") ?? ""
        reviewLocalDate = row.text("review_local_date")
        outcome = row.text("outcome") ?? ""
        reviewedAt = row.int("reviewed_at").map(DateUtils.date(millis:))
        noteID = row.text("note_id")
        createdAt = DateUtils.date(millis: row.intOr("created_at"))
    }
}

public struct Principle: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var context: String
    public var counterexamples: String
    public var evidence: String
    public var bodyMD: String
    public var versionNo: Int
    public var supersedesID: String?
    public var updatedAt: Date

    public init(row: Row) throws {
        id = try row.requiredText("id")
        title = try row.requiredText("title")
        context = row.text("context") ?? ""
        counterexamples = row.text("counterexamples") ?? ""
        evidence = row.text("evidence") ?? ""
        bodyMD = row.text("body_md") ?? ""
        versionNo = Int(row.intOr("version_no", 1))
        supersedesID = row.text("supersedes_id")
        updatedAt = DateUtils.date(millis: row.intOr("updated_at"))
    }
}

public enum InboxStatus: String, Codable, Sendable {
    case new, triaged, converted, archived
}

public struct InboxItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var kind: String
    public var rawText: String
    public var url: String?
    public var title: String?
    public var status: InboxStatus
    public var convertedType: String?
    public var convertedID: String?
    public var createdAt: Date
    public var deletedAt: Date?

    public var displayText: String {
        if let title, !title.isEmpty { return title }
        return rawText
    }

    public init(row: Row) throws {
        id = try row.requiredText("id")
        kind = row.text("kind") ?? "text"
        rawText = try row.requiredText("raw_text")
        url = row.text("url")
        title = row.text("title")
        status = InboxStatus(rawValue: row.text("status") ?? "new") ?? .new
        convertedType = row.text("converted_type")
        convertedID = row.text("converted_id")
        createdAt = DateUtils.date(millis: row.intOr("created_at"))
        deletedAt = row.int("deleted_at").map(DateUtils.date(millis:))
    }
}

public struct SearchHit: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable {
        case book, note, sourceItem, task, event
        public var label: String {
            switch self {
            case .book: return "书籍"
            case .note: return "笔记"
            case .sourceItem: return "来源条目"
            case .task: return "任务"
            case .event: return "日程"
            }
        }
    }

    public var id: String
    public var kind: Kind
    public var title: String
    public var snippet: String
    public var updatedAt: Date?

    public init(id: String, kind: Kind, title: String, snippet: String, updatedAt: Date?) {
        self.id = id
        self.kind = kind
        self.title = title
        self.snippet = snippet
        self.updatedAt = updatedAt
    }
}

public struct UndoToken: Hashable, Sendable {
    public enum Kind: String, Sendable {
        case moveTimeBlock, moveEvent, deleteObject, convertInbox
    }

    public var kind: Kind
    public var objectID: String
    public var previousStart: Date?
    public var previousEnd: Date?
    public var previousVersion: Int?
    public var payloadJSON: String?

    public init(kind: Kind, objectID: String, previousStart: Date? = nil, previousEnd: Date? = nil, previousVersion: Int? = nil, payloadJSON: String? = nil) {
        self.kind = kind
        self.objectID = objectID
        self.previousStart = previousStart
        self.previousEnd = previousEnd
        self.previousVersion = previousVersion
        self.payloadJSON = payloadJSON
    }
}

public struct SnapshotManifest: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var createdAt: Date
    public var files: [FileDigest]
    public var appVersion: String

    public struct FileDigest: Codable, Hashable, Sendable {
        public var path: String
        public var sha256: String
        public var bytes: Int
    }
}
