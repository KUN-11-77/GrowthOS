import Foundation

/// 把能力定义、用户证据与目标整理成只读分析请求。
/// 不发送笔记正文、日记或健康记录；只发送证据解释与对象标题。
public enum GrowthAnalysisPrompt {
    public static let version = "deepseek-growth-analysis-v1"

    public static func system() -> String {
        """
        你是 GrowthOS 的能力证据审阅者。你会收到能力定义、用户写下的证据解释、证据指向的对象标题与长期目标。

        任务：
        1. 仅基于输入判断证据强度；不得虚构未提供的成果、阅读量或训练数据。
        2. 区分「行动发生」与「能力提升」：完成任务、读书时长本身不构成能力证据。
        3. 对每项能力指出证据缺口、可能的替代解释或反例，以及一个未来 4 周可验证的小实验。
        4. 不给 0–100 分数，不做人格评价，不写鼓励式套话。
        5. 引用能力名称与证据原文片段；没有证据时写「无证据」。

        输出 Markdown，结构固定：
        ## 结论摘要
        ## 证据较充分
        ## 证据薄弱或缺失
        ## 需要警惕的解释
        ## 未来 4 周可验证的实验
        """
    }

    public static func user(capabilities: [Capability], evidence: [EvidenceLink], goals: [GrowthGoal]) -> String {
        var lines: [String] = []
        if !goals.isEmpty {
            lines.append("## 目标")
            for goal in goals {
                lines.append("- \(goal.title)：\(goal.outcome)")
            }
            lines.append("")
        }
        lines.append("## 能力与证据")
        for capability in capabilities {
            lines.append("### \(capability.name)")
            lines.append("定义：\(capability.definition)")
            if !capability.evidencePolicy.isEmpty {
                lines.append("证据政策：\(capability.evidencePolicy)")
            }
            let items = evidence.filter { $0.capabilityID == capability.id }
            if items.isEmpty {
                lines.append("证据：无")
            } else {
                lines.append("证据：")
                for link in items.prefix(12) {
                    lines.append("- [\(link.objectType)] \(link.objectTitle)：\(link.userExplanation)（不确定：\(link.confidenceText.isEmpty ? "未写" : link.confidenceText)）")
                }
            }
            lines.append("")
        }
        var text = lines.joined(separator: "\n")
        if text.count > 14000 { text = String(text.prefix(14000)) + "\n…（已截断）" }
        return text
    }
}
