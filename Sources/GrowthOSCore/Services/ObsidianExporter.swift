import Foundation

/// 单向导出：数据库是事实源，Obsidian 是可读副本。
/// 不把 Obsidian 端的手工修改回写到数据库。
public enum ObsidianExporter {
    public static func folderName(for kind: NoteKind) -> String {
        switch kind {
        case .readingNote: return "Reading Notes"
        case .thinkingNote, .freeform: return "Thinking"
        case .article: return "Articles"
        case .dailyJournal, .dailyReflection, .weeklyReview, .monthlyReview,
             .quarterlyReview, .annualReview, .projectRetro:
            return "Journal"
        case .decision: return "Decisions"
        case .principle: return "Principles"
        }
    }

    public static func markdown(note: Note, book: Book?) -> String {
        var lines: [String] = ["---"]
        lines.append("growthos_id: \(yaml(note.id))")
        lines.append("title: \(yaml(note.displayTitle))")
        lines.append("kind: \(note.kind.rawValue)")
        lines.append("status: \(note.status)")
        lines.append("created: \(DateUtils.iso8601(note.createdAt))")
        lines.append("updated: \(DateUtils.iso8601(note.updatedAt))")
        if let book {
            lines.append("book: \(yaml(book.title))")
            lines.append("author: \(yaml(book.authorLine))")
            if let isbn = book.isbn13 { lines.append("isbn: \(yaml(isbn))") }
        }
        lines.append("tags: [growthos, \(note.kind.rawValue)]")
        lines.append("---")
        lines.append("")
        lines.append("# \(note.displayTitle)")
        lines.append("")
        if let book {
            var meta = "书目：《\(book.title)》"
            if !book.authors.isEmpty { meta += " · \(book.authorLine)" }
            if let isbn = book.isbn13 { meta += " · ISBN \(isbn)" }
            lines.append(meta)
            lines.append("")
        }
        lines.append(note.bodyMD)
        lines.append("")
        return lines.joined(separator: "\n")
    }

    @discardableResult
    public static func export(note: Note, book: Book?, vaultURL: URL, folder: String) throws -> URL {
        let sub = folderName(for: note.kind)
        let base = folder.isEmpty ? vaultURL : vaultURL.appendingPathComponent(folder, isDirectory: true)
        let directory = base.appendingPathComponent(sub, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var file = directory.appendingPathComponent("\(safeName(note.displayTitle)).md")
        if FileManager.default.fileExists(atPath: file.path) {
            let existing = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            if !existing.contains("growthos_id: \(note.id)") {
                file = directory.appendingPathComponent("\(safeName(note.displayTitle))-\(note.id.prefix(8)).md")
            }
        }
        try markdown(note: note, book: book).write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    public static func safeName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:\n\r\t")
        let cleaned = trimmed.components(separatedBy: invalid).joined(separator: "-")
        let result = cleaned.isEmpty ? "Untitled" : cleaned
        return String(result.prefix(90))
    }

    private static func yaml(_ value: String) -> String {
        "\"" + value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
            + "\""
    }
}
