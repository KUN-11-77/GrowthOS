import Foundation

public enum SearchScope: String, CaseIterable, Sendable {
    case all, books, notes, sources
}

public final class SearchService {
    private let pool: DatabasePool

    public init(pool: DatabasePool) { self.pool = pool }

    public func search(_ rawQuery: String, scope: SearchScope = .all, limit: Int = 30) -> [SearchHit] {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        var hits: [SearchHit] = []
        if scope == .all || scope == .books { hits.append(contentsOf: searchBooks(query, limit: limit)) }
        if scope == .all || scope == .notes { hits.append(contentsOf: searchNotes(query, limit: limit)) }
        if scope == .all || scope == .sources { hits.append(contentsOf: searchSources(query, limit: limit)) }
        if scope == .all {
            hits.append(contentsOf: searchTasks(query, limit: 10))
            hits.append(contentsOf: searchEvents(query, limit: 10))
        }
        return hits.sorted { ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast) }.prefix(limit).map { $0 }
    }

    private func ftsQuery(_ query: String) -> String {
        let tokens = query.split(whereSeparator: { $0.isWhitespace || $0 == "\"" }).map(String.init)
        return tokens.map { "\"\($0.replacingOccurrences(of: "\"", with: ""))\"" + "*" }.joined(separator: " AND ")
    }

    private func searchBooks(_ query: String, limit: Int) -> [SearchHit] {
        var results: [SearchHit] = []
        let match = ftsQuery(query)
        if !match.isEmpty {
            let rows = (try? pool.read { db in
                try db.query("""
                SELECT b.id, b.title, b.title_zh, b.subtitle, b.updated_at, b.authors AS authors_text
                FROM books_fts f JOIN books b ON b.id = f.book_id
                WHERE books_fts MATCH ? AND b.deleted_at IS NULL
                ORDER BY bm25(books_fts) LIMIT ?;
""", [.text(match), .int(Int64(limit))])
            }) ?? []
            results = rows.compactMap { row in
                guard let id = row.text("id") else { return nil }
                let title = (row.text("title_zh") ?? "").isEmpty ? (row.text("title") ?? "") : row.text("title_zh")!
                var snippet = row.text("subtitle") ?? ""
                if snippet.isEmpty { snippet = row.text("authors_text") ?? "" }
                return SearchHit(id: id, kind: .book, title: title, snippet: snippet,
                                 updatedAt: row.int("updated_at").map(DateUtils.date(millis:)))
            }
        }
        if results.isEmpty {
            results = ((try? pool.read { db in
                try db.query("SELECT id, title, title_zh, subtitle, updated_at FROM books WHERE deleted_at IS NULL AND (title LIKE ? OR title_zh LIKE ? OR subtitle LIKE ? OR isbn13 LIKE ?) ORDER BY updated_at DESC LIMIT ?;",
                             [.text("%\(query)%"), .text("%\(query)%"), .text("%\(query)%"), .text("%\(query)%"), .int(Int64(limit))])
            }) ?? []).compactMap { row in
                guard let id = row.text("id") else { return nil }
                let title = (row.text("title_zh") ?? "").isEmpty ? (row.text("title") ?? "") : row.text("title_zh")!
                return SearchHit(id: id, kind: .book, title: title, snippet: row.text("subtitle") ?? "",
                                 updatedAt: row.int("updated_at").map(DateUtils.date(millis:)))
            }
        }
        return results
    }

    private func searchNotes(_ query: String, limit: Int) -> [SearchHit] {
        var results: [SearchHit] = []
        let match = ftsQuery(query)
        if !match.isEmpty {
            let rows = (try? pool.read { db in
                try db.query("""
                SELECT n.id, n.title, n.body_md, n.updated_at, snippet(notes_fts, 2, '「', '」', '…', 16) AS snip
                FROM notes_fts f JOIN notes n ON n.id = f.note_id
                WHERE notes_fts MATCH ? AND n.deleted_at IS NULL
                ORDER BY bm25(notes_fts) LIMIT ?;
""", [.text(match), .int(Int64(limit))])
            }) ?? []
            results = rows.compactMap { row in
                guard let id = row.text("id") else { return nil }
                let title = (row.text("title") ?? "").isEmpty ? "无标题笔记" : row.text("title")!
                return SearchHit(id: id, kind: .note, title: title, snippet: row.text("snip") ?? "",
                                 updatedAt: row.int("updated_at").map(DateUtils.date(millis:)))
            }
        }
        if results.isEmpty {
            results = ((try? pool.read { db in
                try db.query("SELECT id, title, body_md, updated_at FROM notes WHERE deleted_at IS NULL AND (title LIKE ? OR body_md LIKE ?) ORDER BY updated_at DESC LIMIT ?;",
                             [.text("%\(query)%"), .text("%\(query)%"), .int(Int64(limit))])
            }) ?? []).compactMap { row in
                guard let id = row.text("id") else { return nil }
                let title = (row.text("title") ?? "").isEmpty ? "无标题笔记" : row.text("title")!
                let body = row.text("body_md") ?? ""
                let range = body.range(of: query, options: .caseInsensitive)
                let snippet: String
                if let range {
                    let lower = body.index(range.lowerBound, offsetBy: -20, limitedBy: body.startIndex) ?? body.startIndex
                    let upper = body.index(range.upperBound, offsetBy: 40, limitedBy: body.endIndex) ?? body.endIndex
                    snippet = "…" + body[lower..<upper].replacingOccurrences(of: "\n", with: " ") + "…"
                } else { snippet = "" }
                return SearchHit(id: id, kind: .note, title: title, snippet: snippet,
                                 updatedAt: row.int("updated_at").map(DateUtils.date(millis:)))
            }
        }
        return results
    }

    private func searchSources(_ query: String, limit: Int) -> [SearchHit] {
        var results: [SearchHit] = []
        let match = ftsQuery(query)
        if !match.isEmpty {
            let rows = (try? pool.read { db in
                try db.query("""
                SELECT si.id, si.title, si.summary, si.retrieved_at
                FROM source_items_fts f JOIN source_items si ON si.id = f.item_id
                WHERE source_items_fts MATCH ? AND si.deleted_at IS NULL
                ORDER BY bm25(source_items_fts) LIMIT ?;
""", [.text(match), .int(Int64(limit))])
            }) ?? []
            results = rows.compactMap { row in
                guard let id = row.text("id") else { return nil }
                return SearchHit(id: id, kind: .sourceItem, title: row.text("title") ?? "", snippet: row.text("summary") ?? "",
                                 updatedAt: row.int("retrieved_at").map(DateUtils.date(millis:)))
            }
        }
        if results.isEmpty {
            results = ((try? pool.read { db in
                try db.query("SELECT id, title, summary, retrieved_at FROM source_items WHERE deleted_at IS NULL AND (title LIKE ? OR summary LIKE ?) ORDER BY retrieved_at DESC LIMIT ?;",
                             [.text("%\(query)%"), .text("%\(query)%"), .int(Int64(limit))])
            }) ?? []).compactMap { row in
                guard let id = row.text("id") else { return nil }
                return SearchHit(id: id, kind: .sourceItem, title: row.text("title") ?? "", snippet: row.text("summary") ?? "",
                                 updatedAt: row.int("retrieved_at").map(DateUtils.date(millis:)))
            }
        }
        return results
    }

    private func searchTasks(_ query: String, limit: Int) -> [SearchHit] {
        ((try? pool.read { db in
            try db.query("SELECT id, title, notes, updated_at FROM tasks WHERE deleted_at IS NULL AND (title LIKE ? OR notes LIKE ?) ORDER BY updated_at DESC LIMIT ?;",
                         [.text("%\(query)%"), .text("%\(query)%"), .int(Int64(limit))])
        }) ?? []).compactMap { row in
            guard let id = row.text("id") else { return nil }
            return SearchHit(id: id, kind: .task, title: row.text("title") ?? "", snippet: row.text("notes") ?? "",
                             updatedAt: row.int("updated_at").map(DateUtils.date(millis:)))
        }
    }

    private func searchEvents(_ query: String, limit: Int) -> [SearchHit] {
        ((try? pool.read { db in
            try db.query("SELECT id, title, location, start_at FROM events WHERE deleted_at IS NULL AND (title LIKE ? OR notes LIKE ? OR location LIKE ?) ORDER BY start_at DESC LIMIT ?;",
                         [.text("%\(query)%"), .text("%\(query)%"), .text("%\(query)%"), .text("%\(query)%"), .int(Int64(limit))])
        }) ?? []).compactMap { row in
            guard let id = row.text("id") else { return nil }
            return SearchHit(id: id, kind: .event, title: row.text("title") ?? "",
                             snippet: DateUtils.format(DateUtils.date(millis: row.intOr("start_at")), format: "MM-dd HH:mm"),
                             updatedAt: row.int("start_at").map(DateUtils.date(millis:)))
        }
    }
}
