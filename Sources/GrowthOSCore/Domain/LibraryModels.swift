import Foundation

public enum BookStatus: String, Codable, CaseIterable, Sendable {
    case want, reading, paused, finished

    public var label: String {
        switch self {
        case .want: return "想读"
        case .reading: return "在读"
        case .paused: return "暂停"
        case .finished: return "已读完"
        }
    }
}

public enum ProgressUnit: String, Codable, CaseIterable, Sendable {
    case page, percent, minute

    public var label: String {
        switch self {
        case .page: return "页"
        case .percent: return "%"
        case .minute: return "分钟"
        }
    }
}

public struct Book: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var titleZh: String
    public var subtitle: String
    public var isbn13: String?
    public var language: String
    public var publishYear: Int?
    public var publisher: String
    public var coverAttachmentID: String?
    public var status: BookStatus
    public var progressUnit: ProgressUnit
    public var progressValue: Double
    public var totalUnits: Double?
    public var readingReason: String
    public var sourceNote: String
    public var authors: [String]
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var version: Int

    public var authorLine: String { authors.isEmpty ? "未知作者" : authors.joined(separator: " / ") }

    public var displayTitle: String { titleZh.isEmpty ? title : titleZh }
    public var originalTitle: String? {
        guard !titleZh.isEmpty, titleZh != title else { return nil }
        return title
    }

    public var progressFraction: Double? {
        guard let totalUnits, totalUnits > 0 else { return nil }
        return min(1, max(0, progressValue / totalUnits))
    }

    public var progressText: String {
        if let totalUnits {
            return "\(Int(progressValue))/\(Int(totalUnits)) \(progressUnit.label)"
        }
        return "\(Int(progressValue)) \(progressUnit.label)"
    }

    public init(row: Row) throws {
        id = try row.requiredText("id")
        title = try row.requiredText("title")
        titleZh = row.text("title_zh") ?? ""
        subtitle = row.text("subtitle") ?? ""
        isbn13 = row.text("isbn13")
        language = row.text("language") ?? "zh"
        publishYear = row.int("publish_year").map(Int.init)
        publisher = row.text("publisher") ?? ""
        coverAttachmentID = row.text("cover_attachment_id")
        status = BookStatus(rawValue: row.text("status") ?? "want") ?? .want
        progressUnit = ProgressUnit(rawValue: row.text("progress_unit") ?? "page") ?? .page
        progressValue = row.double("progress_value") ?? 0
        totalUnits = row.double("total_units")
        readingReason = row.text("reading_reason") ?? ""
        sourceNote = row.text("source_note") ?? ""
        authors = []
        createdAt = DateUtils.date(millis: row.intOr("created_at"))
        updatedAt = DateUtils.date(millis: row.intOr("updated_at"))
        deletedAt = row.int("deleted_at").map(DateUtils.date(millis:))
        version = Int(row.intOr("version", 1))
    }
}

public struct ReadingSession: Identifiable, Hashable, Sendable {
    public var id: String
    public var bookID: String
    public var bookTitle: String
    public var cycleID: String?
    public var startedAt: Date
    public var endedAt: Date
    public var startProgress: Double?
    public var endProgress: Double?
    public var keyPoints: String
    public var questions: String
    public var applications: String

    public var minutes: Int { max(0, Int(endedAt.timeIntervalSince(startedAt) / 60)) }

    public init(row: Row) throws {
        id = try row.requiredText("id")
        bookID = try row.requiredText("book_id")
        bookTitle = row.text("book_title") ?? ""
        cycleID = row.text("cycle_id")
        startedAt = DateUtils.date(millis: row.intOr("started_at"))
        endedAt = DateUtils.date(millis: row.intOr("ended_at"))
        startProgress = row.double("start_progress")
        endProgress = row.double("end_progress")
        keyPoints = row.text("key_points") ?? ""
        questions = row.text("questions") ?? ""
        applications = row.text("applications") ?? ""
    }
}

public struct ReadingCycle: Identifiable, Hashable, Sendable {
    public var id: String
    public var bookID: String
    public var startDate: String
    public var endDate: String?
    public var status: String
}

public struct BookCollection: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var kind: String
    public var sortOrder: Int
    public var bookCount: Int
    public var curator: String
    public var sourceNote: String
    public var description: String
    public var verificationState: String
    public var isCurated: Bool

    public init(row: Row) throws {
        id = try row.requiredText("id")
        name = try row.requiredText("name")
        kind = row.text("kind") ?? "topic"
        sortOrder = Int(row.intOr("sort_order"))
        bookCount = Int(row.intOr("book_count"))
        curator = row.text("curator") ?? ""
        sourceNote = row.text("source_note") ?? ""
        description = row.text("description") ?? ""
        verificationState = row.text("verification_state") ?? "unverified"
        isCurated = row.bool("is_curated")
    }
}

public struct Person: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var aliases: String
    public var expertise: String
    public var website: String
    public var blog: String
    public var notes: String

    public init(row: Row) throws {
        id = try row.requiredText("id")
        name = try row.requiredText("name")
        aliases = row.text("aliases") ?? ""
        expertise = row.text("expertise") ?? ""
        website = row.text("website") ?? ""
        blog = row.text("blog") ?? ""
        notes = row.text("notes") ?? ""
    }
}

public struct BookSource: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var kind: String
    public var url: String
    public var feedURL: String
    public var ownerPersonID: String?
    public var description: String
    public var isPaused: Bool
    public var lastCheckedAt: Date?
    public var failureCode: String?

    public init(row: Row) throws {
        id = try row.requiredText("id")
        name = try row.requiredText("name")
        kind = row.text("kind") ?? "website"
        url = row.text("url") ?? ""
        feedURL = row.text("feed_url") ?? ""
        ownerPersonID = row.text("owner_person_id")
        description = row.text("description") ?? ""
        isPaused = row.bool("is_paused")
        lastCheckedAt = row.int("last_checked_at").map(DateUtils.date(millis:))
        failureCode = row.text("failure_code")
    }
}

public struct SourceItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var sourceID: String
    public var sourceName: String
    public var kind: String
    public var title: String
    public var summary: String
    public var canonicalURL: String
    public var publishedAt: Date?
    public var retrievedAt: Date
    public var durationSeconds: Int?
    public var listeningStatus: String
    public var extractionState: String

    public init(row: Row) throws {
        id = try row.requiredText("id")
        sourceID = try row.requiredText("source_id")
        sourceName = row.text("source_name") ?? ""
        kind = row.text("kind") ?? "article"
        title = try row.requiredText("title")
        summary = row.text("summary") ?? ""
        canonicalURL = row.text("canonical_url") ?? ""
        publishedAt = row.int("published_at").map(DateUtils.date(millis:))
        retrievedAt = DateUtils.date(millis: row.intOr("retrieved_at"))
        durationSeconds = row.int("duration_seconds").map(Int.init)
        listeningStatus = row.text("listening_status") ?? "unlistened"
        extractionState = row.text("extraction_state") ?? "ok"
    }
}

public enum VerificationState: String, Codable, CaseIterable, Sendable {
    case unverified, verified, disputed

    public var label: String {
        switch self {
        case .unverified: return "未核验"
        case .verified: return "已核验"
        case .disputed: return "有争议"
        }
    }
}

public struct Claim: Identifiable, Hashable, Sendable {
    public var id: String
    public var sourceItemID: String
    public var sourceTitle: String
    public var claimType: String
    public var speakerName: String
    public var contextExcerpt: String
    public var locationHint: String
    public var capturedAt: Date
    public var verificationState: VerificationState
    public var isPrimary: Bool

    public init(row: Row) throws {
        id = try row.requiredText("id")
        sourceItemID = try row.requiredText("source_item_id")
        sourceTitle = row.text("source_title") ?? ""
        claimType = row.text("claim_type") ?? "book_recommendation"
        speakerName = row.text("speaker_name") ?? ""
        contextExcerpt = row.text("context_excerpt") ?? ""
        locationHint = row.text("location_hint") ?? ""
        capturedAt = DateUtils.date(millis: row.intOr("captured_at"))
        verificationState = VerificationState(rawValue: row.text("verification_state") ?? "unverified") ?? .unverified
        isPrimary = row.bool("is_primary")
    }
}

public struct Recommendation: Identifiable, Hashable, Sendable {
    public var id: String
    public var targetTitle: String
    public var targetISBN: String?
    public var score: Double
    public var rationale: String
    public var status: String
    public var evidenceCount: Int
    public var independentSourceCount: Int

    public init(row: Row) throws {
        id = try row.requiredText("id")
        targetTitle = try row.requiredText("target_title")
        targetISBN = row.text("target_isbn")
        score = row.double("score") ?? 0
        rationale = row.text("rationale") ?? ""
        status = row.text("status") ?? "proposed"
        evidenceCount = Int(row.intOr("evidence_count"))
        independentSourceCount = Int(row.intOr("source_count"))
    }
}

public struct DiscoveryCandidate: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var targetType: String
    public var isbn: String?
    public var canonicalURL: String?
    public var confidence: Double
    public var reason: String
    public var status: String

    public init(row: Row) throws {
        id = try row.requiredText("id")
        title = try row.requiredText("title")
        targetType = row.text("target_type") ?? "book"
        isbn = row.text("isbn")
        canonicalURL = row.text("canonical_url")
        confidence = row.double("confidence") ?? 0
        reason = row.text("reason") ?? ""
        status = row.text("status") ?? "new"
    }
}
