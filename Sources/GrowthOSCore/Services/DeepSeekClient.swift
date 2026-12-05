import Foundation

public struct DeepSeekConfig: Sendable {
    public var apiKey: String
    public var model: String
    public var baseURL: URL

    public init(apiKey: String, model: String = "deepseek-chat", baseURL: URL = URL(string: "https://api.deepseek.com")!) {
        self.apiKey = apiKey
        self.model = model
        self.baseURL = baseURL
    }
}

public enum DeepSeekError: LocalizedError {
    case missingKey
    case unauthorized
    case rateLimited
    case server(Int, String)
    case network(String)
    case emptyResponse

    public var errorDescription: String? {
        switch self {
        case .missingKey: return "尚未配置 DeepSeek API Key。请在设置中添加，或改用本地规则审阅。"
        case .unauthorized: return "DeepSeek 拒绝了请求：API Key 无效或余额不足（401）。"
        case .rateLimited: return "DeepSeek 请求过于频繁（429），请稍后重试。"
        case .server(let code, let message): return "DeepSeek 服务错误（HTTP \(code)）：\(message)"
        case .network(let message): return "无法连接 DeepSeek：\(message)"
        case .emptyResponse: return "DeepSeek 返回了空内容，原稿未被修改。"
        }
    }
}

/// DeepSeek OpenAI-compatible chat completions。只做结构化整理，不写数据库。
public final class DeepSeekClient {
    private let config: DeepSeekConfig
    private let session: URLSession

    public init(config: DeepSeekConfig, session: URLSession = .shared) {
        self.config = config
        self.session = session
    }

    public func complete(system: String, user: String, temperature: Double = 0.2,
                         maxTokens: Int = 2200) async throws -> String {
        let key = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw DeepSeekError.missingKey }
        guard var components = URLComponents(url: config.baseURL.appendingPathComponent("chat/completions"),
                                             resolvingAgainstBaseURL: false) else {
            throw DeepSeekError.network("Base URL 无效")
        }
        if components.path.hasSuffix("//chat/completions") {
            components.path = components.path.replacingOccurrences(of: "//", with: "/")
        }
        guard let url = components.url else { throw DeepSeekError.network("Base URL 无效") }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")

        let payload = Request(model: config.model,
                              messages: [Message(role: "system", content: system),
                                         Message(role: "user", content: user)],
                              temperature: temperature,
                              max_tokens: maxTokens,
                              stream: false)
        request.httpBody = try JSONEncoder().encode(payload)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw DeepSeekError.network("响应无效")
            }
            switch http.statusCode {
            case 200...299:
                guard let decoded = try? JSONDecoder().decode(Response.self, from: data),
                      let content = decoded.choices.first?.message.content.trimmingCharacters(in: .whitespacesAndNewlines),
                      !content.isEmpty else {
                    throw DeepSeekError.emptyResponse
                }
                return Self.stripCodeFence(content)
            case 401:
                throw DeepSeekError.unauthorized
            case 429:
                throw DeepSeekError.rateLimited
            default:
                let message = String(data: data, encoding: .utf8)?.prefix(240) ?? ""
                throw DeepSeekError.server(http.statusCode, String(message))
            }
        } catch let error as DeepSeekError {
            throw error
        } catch let error as URLError where error.code == .timedOut {
            throw DeepSeekError.network("请求超时")
        } catch {
            throw DeepSeekError.network((error as? LocalizedError)?.errorDescription ?? "\(error)")
        }
    }

    public func ping() async throws -> String {
        try await complete(system: "你是连通性测试。只回复 OK。",
                           user: "回复 OK", temperature: 0, maxTokens: 8)
    }

    private static func stripCodeFence(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasPrefix("```") {
            result = result.replacingOccurrences(of: "^```[a-zA-Z]*\\n", with: "", options: .regularExpression)
            if result.hasSuffix("```") { result.removeLast(3) }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct Request: Encodable {
        let model: String
        let messages: [Message]
        let temperature: Double
        let max_tokens: Int
        let stream: Bool
    }

    private struct Message: Codable {
        let role: String
        let content: String
    }

    private struct Response: Decodable {
        struct Choice: Decodable {
            struct Content: Decodable { let content: String }
            let message: Content
        }
        let choices: [Choice]
    }
}

public enum ReadingNotePrompt {
    public static let version = "deepseek-reading-note-v1"

    public static func system() -> String {
        """
        你是 GrowthOS 的读书笔记编辑。你的任务是把用户随手写下的阅读记录整理成清晰、可复查的 Markdown 笔记。

        规则：
        1. 只使用用户提供的原文与书目信息；不得补充原文没有的事实、引文、页码、作者观点或结论。
        2. 保留第一人称和原意；可以调整语序、分段、纠正明显错别字，但不得改变用户的判断。
        3. 不写客套话，不写"作为 AI"之类的话，不输出代码块围栏。
        4. 缺失的部分写"（原文未提及）"，不要自行发挥。
        5. 结构固定为：
        ## 一句话概括
        ## 关键观点
        ## 我的理解
        ## 质疑与反例
        ## 可应用
        ## 待查证
        6. 如果引用原文，使用 > 引用并保持简短。
        """
    }

    public static func user(text: String, bookTitle: String?, author: String?) -> String {
        var context: [String] = []
        if let bookTitle, !bookTitle.isEmpty { context.append("书名：《\(bookTitle)》") }
        if let author, !author.isEmpty { context.append("作者：\(author)") }
        return """
        \(context.joined(separator: "\n"))

        以下是用户的原始阅读记录（只做整理，不扩写）：
        ---
        \(text)
        ---
        """
    }
}
