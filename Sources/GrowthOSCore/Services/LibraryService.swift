import Foundation

public struct BookCandidate: Sendable {
    public var title: String
    public var subtitle: String
    public var isbn: String?
    public var authors: [String]
    public var language: String
    public var publishYear: Int?
    public var publisher: String
    public var readingReason: String
    public var sourceNote: String
    public var status: BookStatus
    public var totalUnits: Double?
    public var progressUnit: ProgressUnit

    public init(title: String, subtitle: String = "", isbn: String? = nil, authors: [String] = [],
                language: String = "zh", publishYear: Int? = nil, publisher: String = "",
                readingReason: String = "", sourceNote: String = "", status: BookStatus = .want,
                totalUnits: Double? = nil, progressUnit: ProgressUnit = .page) {
        self.title = title
        self.subtitle = subtitle
        self.isbn = isbn
        self.authors = authors
        self.language = language
        self.publishYear = publishYear
        self.publisher = publisher
        self.readingReason = readingReason
        self.sourceNote = sourceNote
        self.status = status
        self.totalUnits = totalUnits
        self.progressUnit = progressUnit
    }
}

public enum DuplicateDecision: String, Sendable {
    case prompt
    case merge
    case createAnyway
}

public final class LibraryService {
    private let pool: DatabasePool
    private let audit: AuditService?

    public init(pool: DatabasePool, audit: AuditService? = nil) {
        self.pool = pool
        self.audit = audit
    }

    // MARK: - Books

    /// 为已有英文书目补齐中文常用译名；不覆盖用户已填写的 title_zh。
    public func backfillChineseTitles() {
        let map = LocalizedTitles.zhByISBN
        guard !map.isEmpty else { return }
        _ = try? pool.write { db in
            for (isbn, zh) in map {
                try db.run("UPDATE books SET title_zh = ? WHERE isbn13 = ? AND (title_zh IS NULL OR title_zh = '');",
                           [.text(zh), .text(isbn)])
            }
        }
    }

    public func books(status: BookStatus? = nil, collectionID: String? = nil, includeDeleted: Bool = false) -> [Book] {
        var sql = """
        SELECT DISTINCT b.* FROM books b
        """
        var params: [SQLValue] = []
        if let collectionID {
            sql += " JOIN collection_items ci ON ci.book_id = b.id AND ci.collection_id = ?"
            params.append(.text(collectionID))
        }
        sql += " WHERE " + (includeDeleted ? "1=1" : "b.deleted_at IS NULL")
        if let status {
            sql += " AND b.status = ?"
            params.append(.text(status.rawValue))
        }
        sql += collectionID != nil ? " ORDER BY ci.position, b.updated_at DESC;" : " ORDER BY b.updated_at DESC;"
        let rows = (try? pool.read { db in try db.query(sql, params) }) ?? []
        var result: [Book] = []
        for row in rows {
            guard var book = try? Book(row: row) else { continue }
            book.authors = authors(for: book.id)
            result.append(book)
        }
        return result
    }

    public func book(_ id: String) throws -> Book {
        let rows = try pool.read { db in try db.query("SELECT * FROM books WHERE id = ? AND deleted_at IS NULL;", [.text(id)]) }
        guard let row = rows.first else { throw DomainError.notFound("书籍不存在") }
        var book = try Book(row: row)
        book.authors = authors(for: id)
        return book
    }

    public func authors(for bookID: String) -> [String] {
        (try? pool.read { db in
            try db.query("""
            SELECT a.name FROM book_authors ba JOIN authors a ON a.id = ba.author_id
            WHERE ba.book_id = ? ORDER BY ba.position;
""", [.text(bookID)]).compactMap { $0.text("name") }
        }) ?? []
    }

    /// 同 ISBN / 近似标题的本地去重结果，UI 用来提示「合并」或「继续添加」。
    public struct DuplicateMatch: Sendable {
        public var bookID: String
        public var title: String
        public var reason: String
    }

    public func findDuplicate(_ candidate: BookCandidate) -> DuplicateMatch? {
        let normalizedISBN = candidate.isbn.flatMap(ISBN.normalize)
        if let normalizedISBN {
            if let row = try? pool.read({ db in
                try db.query("SELECT id, title FROM books WHERE isbn13 = ? AND deleted_at IS NULL LIMIT 1;", [.text(normalizedISBN)]).first
            }) {
                return DuplicateMatch(bookID: row.text("id") ?? "", title: row.text("title") ?? "", reason: "相同 ISBN")
            }
        }
        let key = TextNormalizer.normalize(candidate.title)
        guard !key.isEmpty else { return nil }
        if let row = try? pool.read({ db in
            try db.query("""
            SELECT b.id, b.title FROM books b
            WHERE b.deleted_at IS NULL AND lower(trim(b.title)) = lower(trim(?)) LIMIT 1;
""",
            [.text(candidate.title)]).first
        }) {
            return DuplicateMatch(bookID: row.text("id") ?? "", title: row.text("title") ?? "", reason: "标题相同")
        }
        return nil
    }

    @discardableResult
    public func add(_ candidate: BookCandidate, duplicateDecision: DuplicateDecision = .prompt) throws -> Book {
        let title = candidate.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.count <= 500 else { throw DomainError.validation("书名需为 1–500 个字符") }
        var isbn: String? = nil
        if let raw = candidate.isbn?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            guard let normalized = ISBN.normalize(raw), ISBN.isValid(normalized) else {
                throw DomainError.validation("ISBN-13 校验失败，请检查 13 位数字（可含连字符）")
            }
            isbn = normalized
        }
        if let duplicate = findDuplicate(candidate) {
            if duplicate.reason == "相同 ISBN" {
                if duplicateDecision == .merge {
                    try mergeAuthors(bookID: duplicate.bookID, authors: candidate.authors)
                    return try book(duplicate.bookID)
                }
                if duplicateDecision == .createAnyway {
                    throw DomainError.conflict("同一 ISBN 不能创建重复书籍。请选择合并，或修正 ISBN 以表示不同版次。")
                }
                throw DomainError.conflict("资料库中已有相同 ISBN 的《\(duplicate.title)》，请选择合并。")
            }
            if duplicateDecision == .merge {
                try mergeAuthors(bookID: duplicate.bookID, authors: candidate.authors)
                return try book(duplicate.bookID)
            }
        }
        if candidate.status == .reading, isbn == nil {
            // 允许无 ISBN 的在读书，便于离线手填。
        }

        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("""
            INSERT INTO books(id, created_at, updated_at, title, subtitle, isbn13, language, publish_year, publisher, status, progress_unit, progress_value, total_units, reading_reason, source_note)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
""",
            [.text(id), .int(now), .int(now), .text(title), .text(candidate.subtitle), isbn.map(SQLValue.text) ?? .null,
             .text(candidate.language), candidate.publishYear.map { .int(Int64($0)) } ?? .null, .text(candidate.publisher),
             .text(candidate.status.rawValue), .text(candidate.progressUnit.rawValue), .double(0),
             candidate.totalUnits.map(SQLValue.double) ?? .null, .text(candidate.readingReason), .text(candidate.sourceNote)])
        }
        try mergeAuthors(bookID: id, authors: candidate.authors)
        audit?.record("create", type: .book, id: id)
        return try book(id)
    }

    private func mergeAuthors(bookID: String, authors: [String]) throws {
        let cleaned = authors.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return }
        var names: [String] = []
        for (index, name) in cleaned.enumerated() {
            let normalized = TextNormalizer.normalize(name)
            guard !normalized.isEmpty else { continue }
            let existing = try pool.read { db in
                try db.query("SELECT id FROM authors WHERE normalized_name = ? AND deleted_at IS NULL LIMIT 1;", [.text(normalized)]).first
            }
            let authorID: String
            if let existing, let eid = existing.text("id") {
                authorID = eid
            } else {
                authorID = UUIDv7.generate()
                let now = DateUtils.nowMillis()
                try pool.write { db in
                    try db.run("INSERT INTO authors(id, created_at, updated_at, name, normalized_name) VALUES (?,?,?,?,?);",
                               [.text(authorID), .int(now), .int(now), .text(name), .text(normalized)])
                }
            }
            try pool.write { db in
                try db.run("INSERT OR IGNORE INTO book_authors(book_id, author_id, position) VALUES (?,?,?);",
                           [.text(bookID), .text(authorID), .int(Int64(index))])
            }
            names.append(name)
        }
        try refreshBookAuthorsFTS(bookID: bookID)
    }

    private func refreshBookAuthorsFTS(bookID: String) throws {
        let authors = authorList(bookID: bookID).joined(separator: " ")
        try pool.write { db in
            try db.run("UPDATE books_fts SET authors = ? WHERE book_id = ?;", [.text(authors), .text(bookID)])
        }
    }

    private func authorList(bookID: String) -> [String] {
        (try? pool.read { db in
            try db.query("SELECT a.name FROM book_authors ba JOIN authors a ON a.id = ba.author_id WHERE ba.book_id = ? ORDER BY ba.position;", [.text(bookID)]).compactMap { $0.text("name") }
        }) ?? []
    }

    public func setStatus(_ id: String, _ status: BookStatus) throws {
        let current = try book(id)
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("UPDATE books SET status = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.text(status.rawValue), .int(now), .text(id)])
            if status == .finished {
                try db.run("UPDATE reading_cycles SET status = 'finished', end_date = ?, updated_at = ? WHERE book_id = ? AND status = 'active';",
                           [.text(DateUtils.localDateString(Date(), zone: .current)), .int(now), .text(id)])
            }
            if status == .reading, current.status == .finished {
                try db.run("INSERT INTO reading_cycles(id, created_at, updated_at, book_id, start_date, status) VALUES (?,?,?,?,?,'active');",
                           [.text(UUIDv7.generate()), .int(now), .int(now), .text(id), .text(DateUtils.localDateString(Date(), zone: .current))])
            }
        }
    }

    public func setProgress(_ id: String, value: Double) throws {
        let book = try book(id)
        if let total = book.totalUnits, total > 0, value > total {
            throw DomainError.validation("进度不能超过总量 \(Int(total)) \(book.progressUnit.label)")
        }
        guard value >= 0 else { throw DomainError.validation("进度不能为负数") }
        try pool.write { db in
            try db.run("UPDATE books SET progress_value = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.double(value), .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func setTotalUnits(_ id: String, _ total: Double?) throws {
        if let total, total <= 0 { throw DomainError.validation("总量需大于 0") }
        try pool.write { db in
            try db.run("UPDATE books SET total_units = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [total.map(SQLValue.double) ?? .null, .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func setCover(_ id: String, attachmentID: String?) throws {
        try pool.write { db in
            try db.run("UPDATE books SET cover_attachment_id = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [attachmentID.map(SQLValue.text) ?? .null, .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func setReadingReason(_ id: String, _ reason: String) throws {
        try pool.write { db in
            try db.run("UPDATE books SET reading_reason = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.text(reason), .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func setNotes(id: String, sourceNote: String) throws {
        try pool.write { db in
            try db.run("UPDATE books SET source_note = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.text(sourceNote), .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func softDelete(_ id: String) throws {
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run("UPDATE books SET deleted_at = ?, updated_at = ?, version = version + 1 WHERE id = ?;", [.int(now), .int(now), .text(id)])
        }
        audit?.record("delete", type: .book, id: id)
    }

    public func restore(_ id: String) throws {
        try pool.write { db in
            try db.run("UPDATE books SET deleted_at = NULL, updated_at = ? WHERE id = ?;", [.int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func recentlyReadBooks(limit: Int = 3) -> [Book] {
        let ids = (try? pool.read { db in
            try db.query("""
            SELECT b.id, MAX(rs.started_at) AS last_at FROM books b JOIN reading_sessions rs ON rs.book_id = b.id
            WHERE b.deleted_at IS NULL AND rs.deleted_at IS NULL AND b.status = 'reading'
            GROUP BY b.id ORDER BY last_at DESC LIMIT ?;
""", [.int(Int64(limit))]).compactMap { $0.text("id") }
        }) ?? []
        return ids.compactMap { try? book($0) }
    }

    // MARK: - Reading sessions & cycles

    public func sessions(bookID: String) -> [ReadingSession] {
        (try? pool.read { db in
            try db.query("""
            SELECT rs.*, b.title AS book_title FROM reading_sessions rs JOIN books b ON b.id = rs.book_id
            WHERE rs.book_id = ? AND rs.deleted_at IS NULL ORDER BY rs.started_at DESC;
""",
            [.text(bookID)]).map(ReadingSession.init(row:))
        }) ?? []
    }

    public func sessions(on localDate: LocalDate, zone: TimeZone = .current) -> [ReadingSession] {
        let interval = DateUtils.dayInterval(localDate, zone: zone)
        return (try? pool.read { db in
            try db.query("""
            SELECT rs.*, b.title AS book_title FROM reading_sessions rs JOIN books b ON b.id = rs.book_id
            WHERE rs.deleted_at IS NULL AND rs.started_at < ? AND rs.ended_at > ? ORDER BY rs.started_at;
""",
            [.int(DateUtils.millis(interval.end)), .int(DateUtils.millis(interval.start))]).map(ReadingSession.init(row:))
        }) ?? []
    }

    public func recentSessions(limit: Int = 10) -> [ReadingSession] {
        (try? pool.read { db in
            try db.query("""
            SELECT rs.*, b.title AS book_title FROM reading_sessions rs JOIN books b ON b.id = rs.book_id
            WHERE rs.deleted_at IS NULL ORDER BY rs.started_at DESC LIMIT ?;
""",
            [.int(Int64(limit))]).map(ReadingSession.init(row:))
        }) ?? []
    }

    @discardableResult
    public func addSession(bookID: String, start: Date, end: Date, startProgress: Double? = nil,
                           endProgress: Double? = nil, keyPoints: String = "", questions: String = "",
                           applications: String = "") throws -> ReadingSession {
        let book = try book(bookID)
        guard end > start else { throw DomainError.validation("阅读结束时间必须晚于开始时间") }
        if let total = book.totalUnits, let endProgress, endProgress > total {
            throw DomainError.validation("页码不能超过总页数 \(Int(total))")
        }
        let sessionID = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        let cycleID: String
        if let existing = try pool.read({ db in
            try db.query("SELECT id FROM reading_cycles WHERE book_id = ? AND status = 'active' AND deleted_at IS NULL ORDER BY start_date DESC LIMIT 1;", [.text(bookID)]).first?.text("id")
        }) {
            cycleID = existing
        } else {
            cycleID = UUIDv7.generate()
            try pool.write { db in
                try db.run("INSERT INTO reading_cycles(id, created_at, updated_at, book_id, start_date, status) VALUES (?,?,?,?,?,'active');",
                           [.text(cycleID), .int(now), .int(now), .text(bookID), .text(DateUtils.localDateString(start, zone: .current))])
            }
        }
        try pool.write { db in
            try db.run("""
            INSERT INTO reading_sessions(id, created_at, updated_at, book_id, cycle_id, started_at, ended_at, start_progress, end_progress, key_points, questions, applications)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?);
""",
            [.text(sessionID), .int(now), .int(now), .text(bookID), .text(cycleID), .int(DateUtils.millis(start)), .int(DateUtils.millis(end)),
             startProgress.map(SQLValue.double) ?? .null, endProgress.map(SQLValue.double) ?? .null,
             .text(keyPoints), .text(questions), .text(applications)])
            if let endProgress {
                try db.run("UPDATE books SET progress_value = ?, status = CASE WHEN status = 'want' THEN 'reading' ELSE status END, updated_at = ?, version = version + 1 WHERE id = ?;",
                           [.double(endProgress), .int(now), .text(bookID)])
            } else if book.status == .want {
                try db.run("UPDATE books SET status = 'reading', updated_at = ?, version = version + 1 WHERE id = ?;", [.int(now), .text(bookID)])
            }
        }
        audit?.record("create", type: .book, id: bookID)
        let rows = try pool.read { db in
            try db.query("SELECT rs.*, b.title AS book_title FROM reading_sessions rs JOIN books b ON b.id = rs.book_id WHERE rs.id = ?;", [.text(sessionID)])
        }
        return try ReadingSession(row: rows[0])
    }

    public func deleteSession(_ id: String) throws {
        try pool.write { db in
            try db.run("UPDATE reading_sessions SET deleted_at = ?, updated_at = ? WHERE id = ?;",
                       [.int(DateUtils.nowMillis()), .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func cycles(for bookID: String) -> [ReadingCycle] {
        (try? pool.read { db in
            try db.query("SELECT * FROM reading_cycles WHERE book_id = ? AND deleted_at IS NULL ORDER BY start_date DESC;", [.text(bookID)]).map { row in
                ReadingCycle(id: try row.requiredText("id"), bookID: try row.requiredText("book_id"),
                             startDate: try row.requiredText("start_date"), endDate: row.text("end_date"),
                             status: row.text("status") ?? "active")
            }
        }) ?? []
    }

    // MARK: - Collections

    public func collections() -> [BookCollection] {
        (try? pool.read { db in
            try db.query("""
            SELECT c.*, (SELECT COUNT(*) FROM collection_items ci JOIN books b ON b.id = ci.book_id AND b.deleted_at IS NULL WHERE ci.collection_id = c.id) AS book_count
            FROM collections c WHERE c.deleted_at IS NULL ORDER BY c.sort_order, c.name;
""").map(BookCollection.init(row:))
        }) ?? []
    }

    @discardableResult
    public func createCollection(name: String, kind: String = "topic") throws -> BookCollection {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DomainError.validation("书架名称不能为空") }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            let order = try db.scalarInt("SELECT COALESCE(MAX(sort_order), -1) + 1 AS v FROM collections;")
            try db.run("INSERT INTO collections(id, created_at, updated_at, name, kind, sort_order) VALUES (?,?,?,?,?,?);",
                       [.text(id), .int(now), .int(now), .text(trimmed), .text(kind), .int(order)])
        }
        return collections().first { $0.id == id }!
    }

    @discardableResult
    public func createCuratedCollection(name: String, curator: String, sourceNote: String,
                                        description: String, isbns: [String]) throws -> String {
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            let order = try db.scalarInt("SELECT COALESCE(MAX(sort_order), -1) + 1 AS v FROM collections;")
            try db.run("""
            INSERT INTO collections(id, created_at, updated_at, name, kind, sort_order, curator, source_note, description, verification_state, is_curated)
            VALUES (?,?,?,?, 'curated', ?,?,?,?, 'unverified', 1);
            """,
            [.text(id), .int(now), .int(now), .text(name), .int(order), .text(curator), .text(sourceNote), .text(description)])
            for (index, isbn) in isbns.enumerated() {
                guard let row = try db.query("SELECT id FROM books WHERE isbn13 = ? AND deleted_at IS NULL LIMIT 1;", [.text(isbn)]).first,
                      let bookID = row.text("id") else { continue }
                try db.run("INSERT OR IGNORE INTO collection_items(collection_id, book_id, position) VALUES (?,?,?);",
                           [.text(id), .text(bookID), .int(Int64(index))])
            }
        }
        return id
    }

    public func addToCollection(bookID: String, collectionID: String) throws {
        try pool.write { db in
            try db.run("INSERT OR IGNORE INTO collection_items(collection_id, book_id, position) VALUES (?,?,0);", [.text(collectionID), .text(bookID)])
        }
    }

    public func removeFromCollection(bookID: String, collectionID: String) throws {
        try pool.write { db in
            try db.run("DELETE FROM collection_items WHERE collection_id = ? AND book_id = ?;", [.text(collectionID), .text(bookID)])
        }
    }

    // MARK: - Discovery / sources

    public func sourceItems(limit: Int = 200) -> [SourceItem] {
        (try? pool.read { db in
            try db.query("""
            SELECT si.*, s.name AS source_name FROM source_items si JOIN sources s ON s.id = si.source_id
            WHERE si.deleted_at IS NULL ORDER BY COALESCE(si.published_at, si.retrieved_at) DESC LIMIT ?;
""",
            [.int(Int64(limit))]).map(SourceItem.init(row:))
        }) ?? []
    }

    public func sources() -> [BookSource] {
        (try? pool.read { db in try db.query("SELECT * FROM sources WHERE deleted_at IS NULL ORDER BY name;").map(BookSource.init(row:)) }) ?? []
    }

    public func people() -> [Person] {
        (try? pool.read { db in try db.query("SELECT * FROM people WHERE deleted_at IS NULL ORDER BY name;").map(Person.init(row:)) }) ?? []
    }

    @discardableResult
    public func addSource(name: String, kind: String, url: String, feedURL: String = "", ownerPersonID: String? = nil, description: String = "") throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DomainError.validation("来源名称不能为空") }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("INSERT INTO sources(id, created_at, updated_at, name, kind, url, feed_url, owner_person_id, description) VALUES (?,?,?,?,?,?,?,?,?);",
                       [.text(id), .int(now), .int(now), .text(trimmed), .text(kind), .text(url), .text(feedURL),
                        ownerPersonID.map(SQLValue.text) ?? .null, .text(description)])
        }
        return id
    }

    public func discoveryCandidates(status: String = "new") -> [DiscoveryCandidate] {
        (try? pool.read { db in
            try db.query("SELECT * FROM discovery_candidates WHERE status = ? AND deleted_at IS NULL ORDER BY confidence DESC, created_at DESC;", [.text(status)]).map(DiscoveryCandidate.init(row:))
        }) ?? []
    }

    /// 接受候选：写入书架并记录来源关系。候选本身保留，状态改为 accepted。
    public func acceptCandidate(_ id: String) throws -> Book {
        let row = try pool.read { db -> Row? in
            try db.query("SELECT * FROM discovery_candidates WHERE id = ? AND deleted_at IS NULL;", [.text(id)]).first
        }
        guard let row else { throw DomainError.notFound("候选不存在") }
        let title = row.text("title") ?? ""
        let isbn = row.text("isbn")
        let book = try add(BookCandidate(title: title, isbn: isbn, sourceNote: "来自发现候选：\(row.text("reason") ?? "")"), duplicateDecision: .merge)
        try pool.write { db in
            try db.run("UPDATE discovery_candidates SET status = 'accepted', updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.int(DateUtils.nowMillis()), .text(id)])
        }
        return book
    }

    public func dismissCandidate(_ id: String) throws {
        try pool.write { db in
            try db.run("UPDATE discovery_candidates SET status = 'dismissed', updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.int(DateUtils.nowMillis()), .text(id)])
        }
    }

    // MARK: - Recommendations

    public struct RankedCandidate: Sendable {
        public var title: String
        public var isbn: String?
        public var score: Double
        public var breakdown: [String: Double]
        public var rationale: String
        public var hasEvidence: Bool
    }

    /// 透明排序：能力匹配 25% + 来源证据 25% + 当前主题 20% + 深度 15% + 难度 10% + 新鲜度 5%。
    public func rank(candidates: [(title: String, isbn: String?, hasVerifiedSource: Bool, topicMatch: Double, depth: Double, difficultyFit: Double, freshness: Double)]) -> [RankedCandidate] {
        candidates.compactMap { c in
            guard c.hasVerifiedSource else { return nil } // 缺失来源证据时不发布推荐
            let goal = c.topicMatch
            let evidence = c.hasVerifiedSource ? 1.0 : 0.0
            let topic = c.topicMatch
            let depth = c.depth
            let difficulty = c.difficultyFit
            let freshness = c.freshness
            let score = goal * 0.25 + evidence * 0.25 + topic * 0.20 + depth * 0.15 + difficulty * 0.10 + freshness * 0.05
            let breakdown = ["能力目标匹配": goal, "来源证据": evidence, "当前主题": topic, "内容深度": depth, "难度匹配": difficulty, "新鲜度": freshness]
            let rationale = breakdown.sorted { $0.key < $1.key }.map { "\($0.key) \(Int($0.value * 100))%" }.joined(separator: " · ")
            return RankedCandidate(title: c.title, isbn: c.isbn, score: score, breakdown: breakdown, rationale: rationale, hasEvidence: true)
        }.sorted { $0.score > $1.score }
    }
}
