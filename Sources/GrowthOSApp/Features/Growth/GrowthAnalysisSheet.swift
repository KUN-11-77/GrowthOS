import SwiftUI
import GrowthOSCore

/// 用 DeepSeek 对能力证据做只读分析：不修改能力、证据或目标。
struct GrowthAnalysisSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var consented = false
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var result: String?
    @State private var suggestionID: String?

    private var capabilities: [Capability] { store.capabilities.filter(\.isActive) }
    private var evidence: [EvidenceLink] {
        capabilities.flatMap { store.services?.growth.evidence(capabilityID: $0.id) ?? [] }
    }
    private var config: DeepSeekConfig? { store.deepSeekConfig() }
    private var aiReady: Bool {
        (store.services?.ai.isEnabled ?? false) && config != nil && store.aiProvider == "deepseek"
    }
    private var estimatedTokens: Int {
        max(1, (capabilities.count * 120) + (evidence.count * 70) + 500)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "能力证据分析",
                        subtitle: "只读取能力定义、你写的证据解释与目标；不读日记、健康记录或笔记正文。")

            if result == nil {
                scopeCard
                if !aiReady { setupHint }
                if let errorMessage {
                    Text(errorMessage).font(Theme.small).foregroundStyle(Theme.error)
                }
                Spacer()
                HStack {
                    Spacer()
                    Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button(busy ? "分析中…" : "开始分析") { analyze() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(busy || !consented || !aiReady || capabilities.isEmpty)
                }
            } else {
                resultView
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 720, height: 640)
    }

    private var scopeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Kicker(text: "发送范围")
            PropertyRow(label: "能力", value: "\(capabilities.count) 项（\(capabilities.map(\.name).joined(separator: "、")))")
            PropertyRow(label: "证据", value: "\(evidence.count) 条解释与对象标题，不含对象正文")
            PropertyRow(label: "目标", value: "\(store.goals.filter { $0.status == .active }.count) 个进行中目标")
            PropertyRow(label: "供应商", value: "DeepSeek · \(config?.model ?? "deepseek-chat")")
            PropertyRow(label: "预计输入", value: "约 \(estimatedTokens) tokens")
            Text("分析只产出建议，不会自动修改能力、证据或目标。保存时会新建一篇思考笔记。")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.tertiaryText)
            Toggle("我确认发送以上范围，并理解输出需要我确认后才保存", isOn: $consented)
                .font(Theme.small)
        }
        .padding(Theme.Spacing.md)
        .overlay(Rectangle().stroke(Theme.separator, lineWidth: 1))
    }

    private var setupHint: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(setupTitle)
                .font(Theme.small)
                .foregroundStyle(Theme.warning)
            Text(setupDetail)
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
            Button("去设置") {
                dismiss()
                store.route = .settings
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }

    private var setupTitle: String {
        if store.aiProvider != "deepseek" { return "当前 AI Provider 是本地规则。" }
        if config == nil { return "还没有可用的 DeepSeek API Key。" }
        return "AI 尚未启用。"
    }

    private var setupDetail: String {
        if store.aiProvider != "deepseek" { return "在设置中选择 DeepSeek 并保存 API Key；本地规则不联网，也不具备跨证据分析能力。" }
        if config == nil { return "在设置中保存 DeepSeek API Key 后再试；Key 只存钥匙串。" }
        return "在设置中启用 AI，并确认发送范围。"
    }

    private var resultView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Kicker(text: "分析结果 · 尚未保存")
                Spacer()
                Text("模型 \(config?.model ?? "deepseek-chat")")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
            }
            ScrollView {
                MarkdownPreview(markdown: result ?? "")
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 3))
            }
            Text("保存后会新建一篇思考笔记并关联所选能力；不会改动任何证据或目标。")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.tertiaryText)
            HStack {
                Button("返回修改") {
                    result = nil
                    errorMessage = nil
                }
                .buttonStyle(SecondaryButtonStyle())
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存为思考笔记") { saveAsNote() }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private func analyze() {
        guard let config else {
            errorMessage = "没有可用的 DeepSeek API Key。"
            return
        }
        guard let services = store.services else { return }
        busy = true
        errorMessage = nil
        let capabilityList = capabilities
        let evidenceList = evidence
        let goalList = store.goals.filter { $0.status == .active }
        let promptUser = GrowthAnalysisPrompt.user(capabilities: capabilityList, evidence: evidenceList, goals: goalList)

        Task {
            do {
                try services.settings.setBool("ai_enabled", true)
                if !services.ai.hasConsent {
                    try services.ai.grantConsent(purpose: "能力证据分析", scope: ["capability": capabilityList.map(\.id)])
                }
                let content = try await DeepSeekClient(config: config).complete(
                    system: GrowthAnalysisPrompt.system(),
                    user: promptUser,
                    temperature: 0.2,
                    maxTokens: 2200
                )
                let suggestion = try services.ai.recordSuggestion(
                    kind: .growthAnalysis, model: config.model,
                    promptVersion: GrowthAnalysisPrompt.version,
                    input: promptUser, content: content,
                    objectRefs: ["capability": capabilityList.map(\.id)]
                )
                suggestionID = suggestion.id
                result = content
                busy = false
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "\(error)"
                busy = false
            }
        }
    }

    private func saveAsNote() {
        guard let result, let services = store.services else { return }
        let note = store.performValue { app -> Note in
            let note = try app.reflection.createNote(
                kind: .thinkingNote,
                title: "能力分析 · \(DateUtils.format(Date(), format: "M月d日"))",
                body: result
            )
            for capability in capabilities {
                try app.links.link(fromType: .capability, fromID: capability.id,
                                   toType: .note, toID: note.id, relation: "analysis")
            }
            return note
        }
        if let suggestionID {
            try? services.ai.accept(suggestionID)
        }
        if let note {
            store.route = .reflection
            store.selectedNoteID = note.id
            store.showToast("已保存为思考笔记")
        }
        dismiss()
    }
}
