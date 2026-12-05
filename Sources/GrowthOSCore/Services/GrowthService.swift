import Foundation

public final class GrowthService {
    private let pool: DatabasePool
    private let audit: AuditService?

    public init(pool: DatabasePool, audit: AuditService? = nil) {
        self.pool = pool
        self.audit = audit
    }

    // MARK: - Capabilities

    public func capabilities(includeInactive: Bool = false) -> [Capability] {
        let sql = "SELECT * FROM capabilities WHERE deleted_at IS NULL" + (includeInactive ? "" : " AND is_active = 1") + " ORDER BY sort_order, name;"
        return (try? pool.read { db in try db.query(sql).map(Capability.init(row:)) }) ?? []
    }

    public func linkedEvidenceTitles(_ capabilityID: String) -> [String] {
        evidence(capabilityID: capabilityID).map(\.objectTitle)
    }

    public func capability(_ id: String) throws -> Capability {
        let rows = try pool.read { db in try db.query("SELECT * FROM capabilities WHERE id = ? AND deleted_at IS NULL;", [.text(id)]) }
        guard let row = rows.first else { throw DomainError.notFound("能力不存在") }
        return try Capability(row: row)
    }

    @discardableResult
    public func createCapability(name: String, definition: String = "") throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DomainError.validation("能力名称不能为空") }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            let order = try db.scalarInt("SELECT COALESCE(MAX(sort_order), -1) + 1 AS v FROM capabilities;")
            try db.run("INSERT INTO capabilities(id, created_at, updated_at, name, definition, sort_order) VALUES (?,?,?,?,?,?);",
                       [.text(id), .int(now), .int(now), .text(trimmed), .text(definition), .int(order)])
        }
        return id
    }

    public func updateCapability(_ id: String, name: String? = nil, definition: String? = nil,
                                 subskills: String? = nil, practiceMethods: String? = nil,
                                 reviewPrompt: String? = nil, evidencePolicy: String? = nil) throws {
        _ = try capability(id)
        var assignments: [String] = []
        var params: [SQLValue] = []
        if let name { assignments.append("name = ?"); params.append(.text(name)) }
        if let definition { assignments.append("definition = ?"); params.append(.text(definition)) }
        if let subskills { assignments.append("subskills = ?"); params.append(.text(subskills)) }
        if let practiceMethods { assignments.append("practice_methods = ?"); params.append(.text(practiceMethods)) }
        if let reviewPrompt { assignments.append("review_prompt = ?"); params.append(.text(reviewPrompt)) }
        if let evidencePolicy { assignments.append("evidence_policy = ?"); params.append(.text(evidencePolicy)) }
        guard !assignments.isEmpty else { return }
        assignments.append("updated_at = ?"); params.append(.int(DateUtils.nowMillis()))
        params.append(.text(id))
        try pool.write { db in
            try db.run("UPDATE capabilities SET \(assignments.joined(separator: ", ")) WHERE id = ?;", params)
        }
    }

    /// 停用而非删除：证据永远保留。
    public func setCapabilityActive(_ id: String, active: Bool) throws {
        try pool.write { db in
            try db.run("UPDATE capabilities SET is_active = ?, updated_at = ? WHERE id = ?;",
                       [.bool(active), .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    // MARK: - Goals

    public func goals(status: GoalStatus? = nil) -> [GrowthGoal] {
        var sql = "SELECT * FROM goals WHERE deleted_at IS NULL"
        var params: [SQLValue] = []
        if let status { sql += " AND status = ?"; params.append(.text(status.rawValue)) }
        sql += " ORDER BY CASE status WHEN 'active' THEN 0 ELSE 1 END, created_at DESC;"
        return (try? pool.read { db in try db.query(sql, params).map(GrowthGoal.init(row:)) }) ?? []
    }

    @discardableResult
    public func createGoal(title: String, direction: String, outcome: String,
                           startDate: String?, endDate: String?, reviewDate: String?,
                           targetValue: Double? = nil, unit: String = "") throws -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DomainError.validation("目标标题不能为空") }
        for date in [startDate, endDate, reviewDate].compactMap({ $0 }) where LocalDate(date) == nil {
            throw DomainError.validation("日期格式无效：\(date)")
        }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("""
            INSERT INTO goals(id, created_at, updated_at, title, direction, outcome, start_date, end_date, review_date, target_value, current_value, unit)
            VALUES (?,?,?,?,?,?,?,?,?,?,0,?);
""",
            [.text(id), .int(now), .int(now), .text(trimmed), .text(direction), .text(outcome),
             startDate.map(SQLValue.text) ?? .null, endDate.map(SQLValue.text) ?? .null, reviewDate.map(SQLValue.text) ?? .null,
             targetValue.map(SQLValue.double) ?? .null, .text(unit)])
        }
        audit?.record("create", type: .goal, id: id)
        return id
    }

    public func setGoalStatus(_ id: String, _ status: GoalStatus) throws {
        try pool.write { db in
            try db.run("UPDATE goals SET status = ?, updated_at = ?, version = version + 1 WHERE id = ?;",
                       [.text(status.rawValue), .int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func deleteGoal(_ id: String) throws {
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run("UPDATE goals SET deleted_at = ?, updated_at = ? WHERE id = ?;", [.int(now), .int(now), .text(id)])
        }
    }

    public func linkedTaskCount(goalID: String) -> Int {
        (try? pool.read { db in
            Int(try db.scalarInt("SELECT COUNT(*) AS v FROM tasks WHERE goal_id = ? AND deleted_at IS NULL;", [.text(goalID)]))
        }) ?? 0
    }

    // MARK: - Evidence

    private static let objectTables: [ObjectType: String] = [
        .book: "books", .note: "notes", .task: "tasks", .event: "events", .goal: "goals",
        .capability: "capabilities", .workout: "workouts", .decision: "decisions",
        .principle: "principles", .source: "sources", .sourceItem: "source_items",
        .inboxItem: "inbox_items", .externalReference: "external_references",
    ]

    private func objectTitle(type: ObjectType, id: String, db: Database) -> String? {
        guard let table = GrowthService.objectTables[type] else { return nil }
        switch type {
        case .book:
            return try? db.query("SELECT title FROM books WHERE id = ?;", [.text(id)]).first?.text("title")
        case .note:
            let row = try? db.query("SELECT title, body_md FROM notes WHERE id = ?;", [.text(id)]).first
            let title = row?.text("title") ?? ""
            if !title.isEmpty { return title }
            return (row?.text("body_md") ?? "").split(separator: "\n").first.map(String.init)
        case .task:
            return try? db.query("SELECT title FROM tasks WHERE id = ?;", [.text(id)]).first?.text("title")
        case .event:
            return try? db.query("SELECT title FROM events WHERE id = ?;", [.text(id)]).first?.text("title")
        case .goal:
            return try? db.query("SELECT title FROM goals WHERE id = ?;", [.text(id)]).first?.text("title")
        case .capability:
            return try? db.query("SELECT name FROM capabilities WHERE id = ?;", [.text(id)]).first?.text("name")
        case .workout:
            let row = try? db.query("SELECT type, local_date FROM workouts WHERE id = ?;", [.text(id)]).first
            return row.map { "\($0.text("type") ?? "训练") · \($0.text("local_date") ?? "")" }
        case .decision:
            return try? db.query("SELECT question FROM decisions WHERE id = ?;", [.text(id)]).first?.text("question")
        case .principle:
            return try? db.query("SELECT title FROM principles WHERE id = ?;", [.text(id)]).first?.text("title")
        case .source:
            return try? db.query("SELECT name FROM sources WHERE id = ?;", [.text(id)]).first?.text("name")
        case .sourceItem:
            return try? db.query("SELECT title FROM source_items WHERE id = ?;", [.text(id)]).first?.text("title")
        case .inboxItem:
            return try? db.query("SELECT raw_text FROM inbox_items WHERE id = ?;", [.text(id)]).first?.text("raw_text")
        case .externalReference:
            return try? db.query("SELECT title FROM external_references WHERE id = ?;", [.text(id)]).first?.text("title")
        }
    }

    @discardableResult
    public func addEvidence(capabilityID: String, objectType: ObjectType, objectID: String,
                            explanation: String, confidence: String = "", observedAt: Date = Date()) throws -> String {
        _ = try capability(capabilityID)
        let trimmed = explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DomainError.validation("请写下这条证据「证明了什么 / 仍不确定什么」") }
        let exists = try pool.read { db in
            try objectTitle(type: objectType, id: objectID, db: db) != nil
        }
        guard exists else { throw DomainError.notFound("证据指向的对象不存在") }
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("""
            INSERT INTO evidence_links(id, created_at, updated_at, capability_id, object_type, object_id, user_explanation, confidence_text, observed_at)
            VALUES (?,?,?,?,?,?,?,?,?);
""",
            [.text(id), .int(now), .int(now), .text(capabilityID), .text(objectType.rawValue), .text(objectID),
             .text(trimmed), .text(confidence), .int(DateUtils.millis(observedAt))])
            try db.run("INSERT OR IGNORE INTO object_links(id, created_at, updated_at, from_type, from_id, to_type, to_id, relation) VALUES (?,?,?,?,?,?,?,?);",
                       [.text(UUIDv7.generate()), .int(now), .int(now), .text(objectType.rawValue), .text(objectID), .text("capability"), .text(capabilityID), .text("evidence")])
        }
        return id
    }

    public func evidence(capabilityID: String) -> [EvidenceLink] {
        let rows = (try? pool.read { db in
            try db.query("SELECT * FROM evidence_links WHERE capability_id = ? AND deleted_at IS NULL ORDER BY observed_at DESC;", [.text(capabilityID)])
        }) ?? []
        return rows.compactMap { row -> EvidenceLink? in
            guard var link = try? EvidenceLink(row: row) else { return nil }
            if let type = ObjectType(rawValue: link.objectType) {
                link.objectTitle = (try? pool.read { db in try objectTitle(type: type, id: link.objectID, db: db) }) ?? nil ?? "(对象已删除)"
            }
            return link
        }
    }

    public func removeEvidence(_ id: String) throws {
        try pool.write { db in
            let now = DateUtils.nowMillis()
            try db.run("UPDATE evidence_links SET deleted_at = ?, updated_at = ? WHERE id = ?;", [.int(now), .int(now), .text(id)])
        }
    }

    public func evidenceCount(capabilityID: String) -> Int {
        (try? pool.read { db in
            Int(try db.scalarInt("SELECT COUNT(*) AS v FROM evidence_links WHERE capability_id = ? AND deleted_at IS NULL;", [.text(capabilityID)]))
        }) ?? 0
    }
}
