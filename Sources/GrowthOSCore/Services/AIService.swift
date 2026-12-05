import Foundation
import CryptoKit

public enum AITaskKind: String, CaseIterable, Sendable {
    case readingReview = "AI-READ-01"
    case discovery = "AI-DISC-01"
    case podcast = "AI-POD-01"
    case comprehension = "AI-COMP-01"
    case writingReview = "AI-WRITE-01"
    case logic = "AI-LOGIC-01"
    case daily = "AI-DAILY-01"
    case weekly = "AI-WEEK-01"
    case knowledge = "AI-KNOW-01"
    case growthAnalysis = "AI-GROW-01"

    public var label: String {
        switch self {
        case .readingReview: return "阅读推荐"
        case .discovery: return "内容发现"
        case .podcast: return "播客分析"
        case .comprehension: return "阅读理解"
        case .writingReview: return "写作审阅"
        case .logic: return "逻辑追问"
        case .daily: return "每日复盘"
        case .weekly: return "周复盘"
        case .knowledge: return "知识搜索"
        case .growthAnalysis: return "能力分析"
        }
    }

    public var promptVersion: String { "v0.2-\(rawValue.lowercased())" }
}

public struct AISuggestionRecord: Identifiable, Hashable, Sendable {
    public var id: String
    public var kind: String
    public var model: String
    public var promptVersion: String
    public var content: String
    public var status: String
    public var createdAt: Date

    public init(row: Row) throws {
        id = try row.requiredText("id")
        kind = try row.requiredText("kind")
        model = row.text("model") ?? ""
        promptVersion = row.text("prompt_version") ?? ""
        content = try row.requiredText("content")
        status = row.text("status") ?? "proposed"
        createdAt = DateUtils.date(millis: row.intOr("created_at"))
    }
}

/// AI 层：默认关闭、按次授权、只产生 Suggestion，绝不直接写业务对象。
/// 当前实现使用本地规则审阅（不联网），保留 ProviderAdapter 以便后续接入外部模型。
public final class AIService {
    private let pool: DatabasePool
    private let settings: SettingsService

    public init(pool: DatabasePool, settings: SettingsService) {
        self.pool = pool
        self.settings = settings
    }

    public var isEnabled: Bool { settings.bool("ai_enabled") }
    public var hasConsent: Bool { settings.bool("ai_consent_granted") }

    public func grantConsent(purpose: String, scope: [String: [String]], provider: String = "local-rules") throws {
        let now = DateUtils.nowMillis()
        let scopeJSON = (try? JSONSerialization.data(withJSONObject: scope, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        try pool.write { db in
            try db.run("INSERT INTO consent_log(id, created_at, updated_at, purpose, scope_json, provider, granted_at) VALUES (?,?,?,?,?,?,?);",
                       [.text(UUIDv7.generate()), .int(now), .int(now), .text(purpose), .text(scopeJSON), .text(provider), .int(now)])
        }
        try settings.setBool("ai_consent_granted", true)
    }

    public func revokeConsent() throws {
        try pool.write { db in
            try db.run("UPDATE consent_log SET revoked_at = ?, updated_at = ? WHERE revoked_at IS NULL;",
                       [.int(DateUtils.nowMillis()), .int(DateUtils.nowMillis())])
        }
        try settings.setBool("ai_consent_granted", false)
    }

    /// 生成建议：先展示发送范围与供应商由 UI 负责；这里只做本地规则分析。
    @discardableResult
    public func preview(task: AITaskKind, input: String, objectRefs: [String: [String]] = [:]) throws -> AISuggestionRecord {
        guard isEnabled else { throw DomainError.permission("AI 已关闭。核心功能不需要 AI 也可正常使用。") }
        guard hasConsent else { throw DomainError.permission("尚未授权 AI 处理范围。请先在设置中确认发送字段。") }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DomainError.validation("请先选择要审阅的文本") }
        guard trimmed.count <= 60000 else { throw DomainError.validation("单次审阅文本不超过 60000 字符") }

        let content = Self.localReview(task: task, input: trimmed)
        let hash = SHA256.hash(data: Data(trimmed.utf8)).map { String(format: "%02x", $0) }.joined()
        let scopeJSON = (try? JSONSerialization.data(withJSONObject: objectRefs, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("""
            INSERT INTO ai_suggestions(id, created_at, updated_at, kind, model, prompt_version, input_hash, content, status, scope_json)
            VALUES (?,?,?,?,?,?,?,?, 'proposed', ?);
""",
            [.text(id), .int(now), .int(now), .text(task.rawValue), .text("local-rules"), .text(task.promptVersion),
             .text(hash), .text(content), .text(scopeJSON)])
        }
        return try suggestion(id)
    }

    /// 记录外部 Provider（如 DeepSeek）返回的审阅结果；仍然只是 Suggestion。
    @discardableResult
    public func recordSuggestion(kind: AITaskKind, model: String, promptVersion: String,
                                 input: String, content: String,
                                 objectRefs: [String: [String]] = [:]) throws -> AISuggestionRecord {
        let hash = SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
        let scopeJSON = (try? JSONSerialization.data(withJSONObject: objectRefs, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run("""
            INSERT INTO ai_suggestions(id, created_at, updated_at, kind, model, prompt_version, input_hash, content, status, scope_json)
            VALUES (?,?,?,?,?,?,?,?, 'proposed', ?);
""",
            [.text(id), .int(now), .int(now), .text(kind.rawValue), .text(model), .text(promptVersion),
             .text(hash), .text(content), .text(scopeJSON)])
        }
        return try suggestion(id)
    }

    public func suggestion(_ id: String) throws -> AISuggestionRecord {
        let rows = try pool.read { db in try db.query("SELECT * FROM ai_suggestions WHERE id = ?;", [.text(id)]) }
        guard let row = rows.first else { throw DomainError.notFound("建议不存在") }
        return try AISuggestionRecord(row: row)
    }

    public func suggestions(limit: Int = 50) -> [AISuggestionRecord] {
        (try? pool.read { db in
            try db.query("SELECT * FROM ai_suggestions ORDER BY created_at DESC LIMIT ?;", [.int(Int64(limit))]).map(AISuggestionRecord.init(row:))
        }) ?? []
    }

    public func accept(_ id: String) throws {
        try pool.write { db in
            try db.run("UPDATE ai_suggestions SET status = 'accepted', updated_at = ? WHERE id = ?;", [.int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func reject(_ id: String) throws {
        try pool.write { db in
            try db.run("UPDATE ai_suggestions SET status = 'rejected', updated_at = ? WHERE id = ?;", [.int(DateUtils.nowMillis()), .text(id)])
        }
    }

    public func delete(_ id: String) throws {
        try pool.write { db in try db.run("DELETE FROM ai_suggestions WHERE id = ?;", [.text(id)]) }
    }

    /// 明确标注为本地规则的审阅结果；不返回整篇代写，不虚构引文。
    static func localReview(task: AITaskKind, input: String) -> String {
        let paragraphs = input.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let sentences = input.components(separatedBy: CharacterSet(charactersIn: "。！？.!?")).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let hasEvidenceMarker = input.contains("因为") || input.contains("例如") || input.contains("数据") || input.contains("根据")
        var lines: [String] = ["**本地规则审阅（未调用外部模型）**", ""]
        switch task {
        case .writingReview:
            lines.append("## 结构")
            lines.append("- 当前 \(paragraphs.count) 段、约 \(sentences.count) 句。建议每段只承载一个论点。")
            lines.append("## 证据缺口")
            if !hasEvidenceMarker {
                lines.append("- 没有检测到「因为 / 例如 / 根据」等证据连接词。至少为最关键的一条主张补一个可核验来源。")
            } else {
                lines.append("- 检测到证据连接词，但仍需确认每个结论都有对应来源，而不是用例子代替论证。")
            }
            lines.append("## 可能反例")
            lines.append("- 如果结论在相反情形下也成立，它可能只是描述而不是判断。请写出一个能让你的结论失败的条件。")
            lines.append("## 可追问")
            lines.append("1. 这篇文章最强的反对意见是什么？")
            lines.append("2. 哪一段依赖了未写出的前提？")
        case .comprehension:
            lines.append("## 核心主张")
            lines.append("- 用一句话重述作者想让你相信什么，并标注它在原文的位置。")
            lines.append("## 证据与前提")
            lines.append("- 哪些是事实，哪些是解释？把两者分开列出。")
            lines.append("## 一个反例")
            lines.append("- 构造一个作者框架无法解释的案例，检查它的边界。")
            lines.append("## 可实践的问题")
            lines.append("- 本周能用书中哪一个概念解释一次真实经历？")
        case .logic:
            lines.append("## 最多三条关键问题")
            lines.append("1. 这里的因果方向是否可能相反？")
            lines.append("2. 有没有未被控制的混淆变量？")
            lines.append("3. 如果结论为假，我们会观察到什么不同？")
        case .daily:
            lines.append("## 事实摘要")
            lines.append("- 已选中文本约 \(sentences.count) 句；请确认这些是当天实际发生的事实，而不是计划。")
            lines.append("## 两个问题")
            lines.append("1. 今天哪一件事产生了可复用的经验？")
            lines.append("2. 明天最小的一步调整是什么？")
        case .weekly:
            lines.append("## 一致性检查")
            lines.append(hasEvidenceMarker ? "- 文本包含证据或例子，请核对每个成果是否都能指回具体对象 ID。" : "- 尚未看到可核验的证据描述。周复盘至少关联一个行动、作品或决策。")
            lines.append("## 重复阻碍")
            lines.append("- 对照上周复盘，找出重复出现的同一类阻碍。")
            lines.append("## 下周小实验")
            lines.append("- 只选一个可在一周内验证结果的改变。")
        case .readingReview, .discovery, .podcast, .knowledge, .growthAnalysis:
            lines.append("## 说明")
            lines.append("- 该任务需要外部来源与检索能力；当前版本未联网。请在 Library 中手动添加来源与候选，并保留原始出处。")
        }
        lines.append("")
        lines.append("_建议不会自动写入任何记录；请逐项确认后再采纳。_")
        return lines.joined(separator: "\n")
    }
}
