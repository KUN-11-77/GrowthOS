import SwiftUI
import GrowthOSCore

/// 把随手写的阅读/思考记录交给 DeepSeek 整理为 Markdown。
/// 请求前展示发送范围并需显式确认；结果先作为建议预览，应用时才写入笔记。
struct OrganizeNoteSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let noteID: String
    let noteTitle: String
    let text: String
    let bookTitle: String?
    let author: String?
    var onApply: (String) -> Void

    @State private var consented = false
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var result: String?
    @State private var suggestionID: String?

    private var config: DeepSeekConfig? { store.deepSeekConfig() }
    private var aiReady: Bool {
        (store.services?.ai.isEnabled ?? false) && config != nil && store.aiProvider == "deepseek"
    }
    private var estimatedTokens: Int {
        max(1, Int(Double(text.count) / 1.6) + 400)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "整理为 Markdown",
                        subtitle: "把你写下的内容整理成结构，不添加原文没有的事实。")

            if result == nil {
                scopeCard
                if !aiReady { setupHint }
                if let errorMessage {
                    Text(errorMessage)
                        .font(Theme.small)
                        .foregroundStyle(Theme.error)
                        .lineSpacing(2)
                }
                Spacer()
                HStack {
                    Spacer()
                    Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button(busy ? "整理中…" : "开始整理") { organize() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(busy || !consented || !aiReady || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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
            if let bookTitle {
                PropertyRow(label: "书目", value: bookTitle + (author.map { " · \($0)" } ?? ""))
            }
            PropertyRow(label: "笔记", value: "\(noteTitle.isEmpty ? "未命名" : noteTitle) · \(text.count) 字")
            PropertyRow(label: "供应商", value: "DeepSeek · \(config?.model ?? "deepseek-chat")")
            PropertyRow(label: "预计输入", value: "约 \(estimatedTokens) tokens（输出上限 2200）")
            Text("只发送这条笔记的正文与书目信息；不发送日记、健康记录或其他笔记。费用按 DeepSeek 实际计费。")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.tertiaryText)
            Toggle("我确认发送以上字段，并理解输出需要我确认后才写入", isOn: $consented)
                .font(Theme.small)
                .padding(.top, 2)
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
        if store.aiProvider != "deepseek" { return "在设置中选择 DeepSeek 并保存 API Key；本地规则不会联网，也不具备结构化整理能力。" }
        if config == nil { return "在设置中保存 DeepSeek API Key 后再试；Key 只存钥匙串。" }
        return "在设置中启用 AI，并确认发送范围。"
    }

    private var resultView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Kicker(text: "整理结果 · 尚未写入")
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
            Text("应用前会自动保存当前版本快照；你可以先在 Obsidian 中继续修改。")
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
                Button("应用到笔记") { apply() }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private func organize() {
        guard let config else {
            errorMessage = "没有可用的 DeepSeek API Key。"
            return
        }
        busy = true
        errorMessage = nil
        Task {
            do {
                if let services = store.services {
                    try services.settings.setBool("ai_enabled", true)
                    if !services.ai.hasConsent {
                        try services.ai.grantConsent(purpose: "DeepSeek 笔记整理", scope: ["note": [noteID]])
                    }
                }
                let client = DeepSeekClient(config: config)
                let content = try await client.complete(
                    system: ReadingNotePrompt.system(),
                    user: ReadingNotePrompt.user(text: text, bookTitle: bookTitle, author: author),
                    temperature: 0.2,
                    maxTokens: 2200
                )
                if let services = store.services {
                    let suggestion = try services.ai.recordSuggestion(
                        kind: .writingReview,
                        model: config.model,
                        promptVersion: ReadingNotePrompt.version,
                        input: text,
                        content: content,
                        objectRefs: ["note": [noteID]]
                    )
                    suggestionID = suggestion.id
                }
                result = content
                busy = false
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "\(error)"
                busy = false
            }
        }
    }

    private func apply() {
        guard let result else { return }
        if let suggestionID {
            store.perform { app in try app.ai.accept(suggestionID) }
        }
        onApply(result)
        dismiss()
    }
}
