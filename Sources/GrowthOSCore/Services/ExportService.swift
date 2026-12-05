import Foundation

public struct ExportResult: Sendable {
    public var url: URL
    public var fileCount: Int
}

public final class ExportService {
    private let env: AppEnvironment
    private let pool: DatabasePool

    private static let tables = [
        "tasks", "focus_items", "events", "event_exceptions", "time_blocks", "activities",
        "notes", "note_versions", "journal_entries", "decisions", "principles", "object_links",
        "attachments", "external_references", "inbox_items", "conversion_log",
        "books", "authors", "book_authors", "collections", "collection_items",
        "reading_cycles", "reading_sessions", "people", "sources", "source_items", "claims",
        "recommendations", "recommendation_evidence", "discovery_candidates",
        "workout_templates", "workouts", "exercise_sets", "sleep_records",
        "capabilities", "goals", "evidence_links", "ai_suggestions", "consent_log",
    ]

    public init(env: AppEnvironment, pool: DatabasePool) {
        self.env = env
        self.pool = pool
    }

    public func exportAll() throws -> ExportResult {
        let dir = env.exportsURL.appendingPathComponent("GrowthOS-export-\(DateUtils.format(Date(), format: "yyyyMMdd-HHmmss"))", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dataDir = dir.appendingPathComponent("data", isDirectory: true)
        try FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        var fileCount = 0

        for table in Self.tables {
            let rows = try pool.read { db in try db.query("SELECT * FROM \(table);") }
            var lines: [String] = []
            for row in rows {
                let object = row.jsonObject
                if let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]),
                   let line = String(data: data, encoding: .utf8) {
                    lines.append(line)
                }
            }
            try lines.joined(separator: "\n").write(to: dataDir.appendingPathComponent("\(table).jsonl"), atomically: true, encoding: .utf8)
            fileCount += 1
        }

        // Markdown 笔记（用户可读的长期资产）
        let noteDir = dir.appendingPathComponent("notes", isDirectory: true)
        try FileManager.default.createDirectory(at: noteDir, withIntermediateDirectories: true)
        let notes = try pool.read { db in try db.query("SELECT * FROM notes WHERE deleted_at IS NULL;") }
        for note in notes {
            let title = Self.safeName(note.text("title") ?? "untitled")
            let filename = "\(title)-\(note.text("id")?.prefix(8) ?? "note").md"
            let frontMatter = """
            ---
            id: \(note.text("id") ?? "")
            kind: \(note.text("kind") ?? "")
            status: \(note.text("status") ?? "draft")
            created: \(DateUtils.iso8601(DateUtils.date(millis: note.intOr("created_at"))))
            updated: \(DateUtils.iso8601(DateUtils.date(millis: note.intOr("updated_at"))))
            ---

            # \(note.text("title") ?? "无标题")

            \(note.text("body_md") ?? "")
            """
            try frontMatter.write(to: noteDir.appendingPathComponent(filename), atomically: true, encoding: .utf8)
            fileCount += 1
        }

        // 附件
        let attachments = try pool.read { db in try db.query("SELECT relative_path FROM attachments;") }
        for row in attachments {
            guard let relative = row.text("relative_path") else { continue }
            let source = env.root.appendingPathComponent(relative)
            let target = dir.appendingPathComponent(relative)
            guard FileManager.default.fileExists(atPath: source.path) else { continue }
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: source, to: target)
            fileCount += 1
        }

        // ICS（互通补充，不作为事实源）
        let events = try pool.read { db in try db.query("SELECT * FROM events WHERE deleted_at IS NULL;") }
        var ics = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//GrowthOS//GrowthOS 0.2//ZH\r\nCALSCALE:GREGORIAN\r\n"
        let stamp = DateUtils.format(Date(), format: "yyyyMMdd'T'HHmmss'Z'", zone: DateUtils.utc)
        for event in events {
            ics += "BEGIN:VEVENT\r\nUID:\(event.text("id") ?? UUIDv7.generate())\r\nDTSTAMP:\(stamp)\r\n"
            ics += "DTSTART:\(DateUtils.format(DateUtils.date(millis: event.intOr("start_at")), format: "yyyyMMdd'T'HHmmss'Z'", zone: DateUtils.utc))\r\n"
            ics += "DTEND:\(DateUtils.format(DateUtils.date(millis: event.intOr("end_at")), format: "yyyyMMdd'T'HHmmss'Z'", zone: DateUtils.utc))\r\n"
            ics += "SUMMARY:\(Self.escapeICS(event.text("title") ?? ""))\r\n"
            if let rule = event.text("recurrence_rule"), !rule.isEmpty {
                ics += "RRULE:\(rule.replacingOccurrences(of: "RRULE:", with: ""))\r\n"
            }
            ics += "END:VEVENT\r\n"
        }
        ics += "END:VCALENDAR\r\n"
        try ics.write(to: dir.appendingPathComponent("events.ics"), atomically: true, encoding: .utf8)
        fileCount += 1

        let schemaVersion = try pool.read { db in try db.schemaVersion() }
        var counts: [String: Int] = [:]
        for table in Self.tables {
            counts[table] = try pool.read { db in Int(try db.scalarInt("SELECT COUNT(*) AS v FROM \(table);")) }
        }
        let manifest: [String: Any] = [
            "app": "GrowthOS",
            "app_version": AppEnvironment.appVersion,
            "created_at": DateUtils.iso8601(Date()),
            "schema_version": "\(schemaVersion)",
            "format": "jsonl+markdown+attachments+ics",
            "counts": counts,
        ]
        let manifestData = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try manifestData.write(to: dir.appendingPathComponent("manifest.json"))
        fileCount += 1

        return ExportResult(url: dir, fileCount: fileCount)
    }

    public func exportNote(_ noteID: String, to directory: URL) throws -> URL {
        let row = try pool.read { db in try db.query("SELECT * FROM notes WHERE id = ?;", [.text(noteID)]).first }
        guard let row else { throw DomainError.notFound("笔记不存在") }
        let dir = directory.appendingPathComponent("GrowthOS-notes-\(DateUtils.format(Date(), format: "yyyyMMdd-HHmmss"))", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(Self.safeName(row.text("title") ?? "note")).md")
        try (row.text("body_md") ?? "").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func safeName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        let cleaned = name.components(separatedBy: invalid).joined(separator: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        return String((cleaned.isEmpty ? "untitled" : cleaned).prefix(80))
    }

    private static func escapeICS(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\n", with: "\\n")
    }
}
