import Foundation

public enum ObjectType: String, Sendable {
    case book, note, task, event, goal, capability, workout, decision, principle, source, sourceItem, inboxItem, externalReference
}

public final class AuditService {
    private let pool: DatabasePool
    public init(pool: DatabasePool) { self.pool = pool }

    public func record(_ action: String, type: ObjectType, id: String, detail: String? = nil) {
        let now = DateUtils.nowMillis()
        try? pool.write { db in
            try db.run(
                "INSERT INTO audit_log(id, at, action, object_type, object_id, detail) VALUES (?,?,?,?,?,?);",
                [.text(UUIDv7.generate()), .int(now), .text(action), .text(type.rawValue), .text(id), detail.map(SQLValue.text) ?? .null]
            )
        }
    }
}

public final class SettingsService {
    private let pool: DatabasePool
    public init(pool: DatabasePool) { self.pool = pool }

    public func string(_ key: String) -> String? {
        (try? pool.read { db in
            try db.query("SELECT value FROM app_settings WHERE key = ?;", [.text(key)]).first?.text("value")
        }) ?? nil
    }

    public func bool(_ key: String, default fallback: Bool = false) -> Bool {
        guard let raw = string(key) else { return fallback }
        return raw == "1" || raw.lowercased() == "true"
    }

    public func int(_ key: String) -> Int? { string(key).flatMap(Int.init) }

    public func set(_ key: String, _ value: String) throws {
        try pool.write { db in
            try db.run(
                "INSERT INTO app_settings(key, value, updated_at) VALUES (?,?,?) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at;",
                [.text(key), .text(value), .int(DateUtils.nowMillis())]
            )
        }
    }

    public func setBool(_ key: String, _ value: Bool) throws { try set(key, value ? "1" : "0") }

    public var onboardingCompleted: Bool { bool("onboarding_completed") }
}

public struct ObjectLink: Identifiable, Hashable, Sendable {
    public var id: String
    public var fromType: ObjectType
    public var fromID: String
    public var toType: ObjectType
    public var toID: String
    public var relation: String
}

public final class ObjectLinkService {
    private let pool: DatabasePool
    public init(pool: DatabasePool) { self.pool = pool }

    private static let tables: [ObjectType: String] = [
        .book: "books", .note: "notes", .task: "tasks", .event: "events", .goal: "goals",
        .capability: "capabilities", .workout: "workouts", .decision: "decisions",
        .principle: "principles", .source: "sources", .sourceItem: "source_items",
        .inboxItem: "inbox_items", .externalReference: "external_references",
    ]

    public func link(fromType: ObjectType, fromID: String, toType: ObjectType, toID: String, relation: String) throws {
        try pool.read { db in
            for (type, id) in [(fromType, fromID), (toType, toID)] {
                guard let table = ObjectLinkService.tables[type] else {
                    throw DomainError.validation("不支持的对象类型 \(type.rawValue)")
                }
                let count = try db.scalarInt("SELECT COUNT(*) AS v FROM \(table) WHERE id = ?;", [.text(id)])
                guard count > 0 else { throw DomainError.notFound("目标对象不存在（\(type.rawValue)）") }
            }
        }
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run(
                "INSERT OR IGNORE INTO object_links(id, created_at, updated_at, from_type, from_id, to_type, to_id, relation) VALUES (?,?,?,?,?,?,?,?);",
                [.text(UUIDv7.generate()), .int(now), .int(now), .text(fromType.rawValue), .text(fromID), .text(toType.rawValue), .text(toID), .text(relation)]
            )
        }
    }

    public func unlink(fromID: String, toID: String, relation: String? = nil) throws {
        try pool.write { db in
            if let relation {
                try db.run("DELETE FROM object_links WHERE from_id = ? AND to_id = ? AND relation = ?;", [.text(fromID), .text(toID), .text(relation)])
            } else {
                try db.run("DELETE FROM object_links WHERE from_id = ? AND to_id = ?;", [.text(fromID), .text(toID)])
            }
        }
    }

    public func links(fromType: ObjectType, fromID: String) -> [ObjectLink] {
        (try? pool.read { db in
            try db.query("SELECT * FROM object_links WHERE from_type = ? AND from_id = ?;", [.text(fromType.rawValue), .text(fromID)]).map { row in
                ObjectLink(
                    id: try row.requiredText("id"),
                    fromType: ObjectType(rawValue: row.text("from_type") ?? "") ?? .note,
                    fromID: try row.requiredText("from_id"),
                    toType: ObjectType(rawValue: row.text("to_type") ?? "") ?? .note,
                    toID: try row.requiredText("to_id"),
                    relation: row.text("relation") ?? ""
                )
            }
        }) ?? []
    }

    public func links(toType: ObjectType, toID: String) -> [ObjectLink] {
        (try? pool.read { db in
            try db.query("SELECT * FROM object_links WHERE to_type = ? AND to_id = ?;", [.text(toType.rawValue), .text(toID)]).map { row in
                ObjectLink(
                    id: try row.requiredText("id"),
                    fromType: ObjectType(rawValue: row.text("from_type") ?? "") ?? .note,
                    fromID: try row.requiredText("from_id"),
                    toType: ObjectType(rawValue: row.text("to_type") ?? "") ?? .note,
                    toID: try row.requiredText("to_id"),
                    relation: row.text("relation") ?? ""
                )
            }
        }) ?? []
    }

    /// 后台完整性扫描：返回指向不存在对象的链接数量。
    public func orphanCount() -> Int {
        (try? pool.read { db -> Int in
            var orphans = 0
            let rows = try db.query("SELECT from_type, from_id, to_type, to_id FROM object_links;")
            for row in rows {
                for (typeKey, idKey) in [("from_type", "from_id"), ("to_type", "to_id")] {
                    guard let type = ObjectType(rawValue: row.text(typeKey) ?? ""), let table = ObjectLinkService.tables[type] else { continue }
                    let id = row.text(idKey) ?? ""
                    let count = try db.scalarInt("SELECT COUNT(*) AS v FROM \(table) WHERE id = ?;", [.text(id)])
                    if count == 0 { orphans += 1 }
                }
            }
            return orphans
        }) ?? 0
    }
}
