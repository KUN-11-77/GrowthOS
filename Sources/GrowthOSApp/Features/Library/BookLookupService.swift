import Foundation
import GrowthOSCore

struct BookLookupResult: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let authors: [String]
    let year: Int?
    let publisher: String
    let pages: Int?
    let isbn13: String?
    let coverURL: URL?
}


private struct ChineseAlias {
    let chinese: String
    let english: String
    let author: String
}

private enum ChineseBookAliases {
    static let all: [ChineseAlias] = [
        ChineseAlias(chinese: "原则", english: "Principles", author: "Ray Dalio"),
        ChineseAlias(chinese: "纳瓦尔宝典", english: "The Almanack of Naval Ravikant", author: "Eric Jorgenson"),
        ChineseAlias(chinese: "穷查理宝典", english: "Poor Charlie's Almanack", author: "Charles T. Munger"),
        ChineseAlias(chinese: "人类简史", english: "Sapiens", author: "Yuval Noah Harari"),
        ChineseAlias(chinese: "未来简史", english: "Homo Deus", author: "Yuval Noah Harari"),
        ChineseAlias(chinese: "思考，快与慢", english: "Thinking, Fast and Slow", author: "Daniel Kahneman"),
        ChineseAlias(chinese: "反脆弱", english: "Antifragile", author: "Nassim Nicholas Taleb"),
        ChineseAlias(chinese: "从0到1", english: "Zero to One", author: "Peter Thiel"),
        ChineseAlias(chinese: "被讨厌的勇气", english: "The Courage to Be Disliked", author: "Ichiro Kishimi"),
        ChineseAlias(chinese: "高效能人士的七个习惯", english: "The 7 Habits of Highly Effective People", author: "Stephen R. Covey"),
        ChineseAlias(chinese: "卓有成效的管理者", english: "The Effective Executive", author: "Peter F. Drucker"),
        ChineseAlias(chinese: "管理的实践", english: "The Practice of Management", author: "Peter F. Drucker"),
        ChineseAlias(chinese: "原子习惯", english: "Atomic Habits", author: "James Clear"),
        ChineseAlias(chinese: "深度工作", english: "Deep Work", author: "Cal Newport"),
        ChineseAlias(chinese: "影响力", english: "Influence", author: "Robert B. Cialdini"),
        ChineseAlias(chinese: "黑天鹅", english: "The Black Swan", author: "Nassim Nicholas Taleb"),
    ]

    static func match(_ query: String) -> ChineseAlias? {
        let normalized = TextNormalizer.normalize(query)
        return all.first { alias in
            let key = TextNormalizer.normalize(alias.chinese)
            return normalized == key || normalized.contains(key)
        }
    }
}

enum BookLookupError: LocalizedError {
    case emptyQuery
    case network(String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .emptyQuery: return "请先输入书名或 ISBN。"
        case .network(let message): return "无法连接 Open Library：\(message)"
        case .badResponse: return "Open Library 返回了无法识别的数据。"
        }
    }
}

/// 只发送书名或 ISBN 到 Open Library；不发送笔记、目标或健康数据。
struct BookLookupService {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func search(title: String) async throws -> [BookLookupResult] {
        let query = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { throw BookLookupError.emptyQuery }
        let alias = ChineseBookAliases.match(query)
        var components = URLComponents(string: "https://openlibrary.org/search.json")!
        if let alias {
            components.queryItems = [
                URLQueryItem(name: "q", value: "\(alias.english) \(alias.author)"),
                URLQueryItem(name: "limit", value: "6"),
                URLQueryItem(name: "fields", value: "title,author_name,first_publish_year,publisher,number_of_pages_median,isbn,cover_i"),
            ]
        } else {
            components.queryItems = [
                URLQueryItem(name: "title", value: query),
                URLQueryItem(name: "limit", value: "6"),
                URLQueryItem(name: "fields", value: "title,author_name,first_publish_year,publisher,number_of_pages_median,isbn,cover_i"),
            ]
        }
        let data = try await request(components.url!)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let docs = object["docs"] as? [[String: Any]] else {
            throw BookLookupError.badResponse
        }
        var results: [BookLookupResult] = docs.compactMap { doc in
            guard let title = doc["title"] as? String else { return nil }
            let authors = (doc["author_name"] as? [String]) ?? []
            let year = doc["first_publish_year"] as? Int
            let publisher = (doc["publisher"] as? [String])?.first ?? ""
            let pages = doc["number_of_pages_median"] as? Int
            let isbns = (doc["isbn"] as? [String]) ?? []
            let isbn13 = isbns.first { value in
                let digits = value.filter { $0.isNumber }
                return digits.count == 13 && ISBN.isValid(digits)
            }
            let coverID = doc["cover_i"] as? Int
            let coverURL = coverID.flatMap { URL(string: "https://covers.openlibrary.org/b/id/\($0)-M.jpg") }
            return BookLookupResult(id: "\(title)-\(isbn13 ?? String(coverID ?? 0))",
                                    title: title, authors: authors, year: year,
                                    publisher: publisher, pages: pages, isbn13: isbn13,
                                    coverURL: coverURL)
        }
        if let alias, let first = results.first, first.authors.contains(where: { $0.localizedCaseInsensitiveContains(alias.author) }) {
            results[0] = BookLookupResult(id: first.id, title: alias.chinese, authors: first.authors,
                                          year: first.year, publisher: first.publisher,
                                          pages: first.pages, isbn13: first.isbn13, coverURL: first.coverURL)
        }
        return results
    }

    func lookup(isbn raw: String) async throws -> BookLookupResult? {
        let digits = raw.filter { $0.isNumber }
        guard digits.count == 13 else { throw BookLookupError.emptyQuery }
        var components = URLComponents(string: "https://openlibrary.org/api/books")!
        components.queryItems = [
            URLQueryItem(name: "bibkeys", value: "ISBN:\(digits)"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "jscmd", value: "data"),
        ]
        let data = try await request(components.url!)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entry = object["ISBN:\(digits)"] as? [String: Any],
              let title = entry["title"] as? String else {
            return nil
        }
        let authors = (entry["authors"] as? [[String: Any]])?.compactMap { $0["name"] as? String } ?? []
        let publisher = (entry["publishers"] as? [[String: Any]])?.first?["name"] as? String ?? ""
        let pages = entry["number_of_pages"] as? Int
        let cover = entry["cover"] as? [String: Any]
        let coverString = (cover?["medium"] as? String) ?? (cover?["small"] as? String)
        return BookLookupResult(id: digits, title: title, authors: authors, year: nil,
                                publisher: publisher, pages: pages, isbn13: digits,
                                coverURL: coverString.flatMap(URL.init(string:)))
    }

    private func request(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("GrowthOS/0.2 (personal library)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw BookLookupError.badResponse
            }
            return data
        } catch let error as BookLookupError {
            throw error
        } catch {
            throw BookLookupError.network(error.localizedDescription)
        }
    }
}
