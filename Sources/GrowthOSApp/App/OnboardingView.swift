import SwiftUI
import AppKit
import GrowthOSCore

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @State private var step = 0
    @State private var goalTitle = ""
    @State private var taskTitle = ""
    @State private var customRoot: String?

    private let steps = ["资料库", "方向", "导入", "第一件事"]

    private var rootPath: String {
        customRoot ?? store.services?.env.root.path ?? "~/Library/Application Support/GrowthOS"
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 300)
            Rectangle().fill(Theme.separator).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    content
                }
                .id(step)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 8)),
                                        removal: .opacity.combined(with: .offset(x: -8))))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 56)
                    .padding(.top, 52)
                footer
                    .padding(.horizontal, 56)
                    .padding(.vertical, 24)
                    .overlay(alignment: .top) { Hairline() }
            }
        }
        .background(Theme.canvas)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.18), value: step)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text("GrowthOS").font(.system(size: 17, weight: .medium, design: .serif))
                    Text("SETUP").font(.system(size: 9, weight: .medium)).tracking(1.4).foregroundStyle(Theme.tertiaryText)
                }
            }
            .padding(.bottom, 54)

            ForEach(Array(steps.enumerated()), id: \.offset) { index, name in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(String(format: "%02d", index + 1))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(index == step ? Theme.accent : Theme.tertiaryText)
                    Text(name)
                        .font(.system(size: 14, weight: index == step ? .medium : .regular))
                        .foregroundStyle(index == step ? Theme.primaryText : Theme.secondaryText)
                    Spacer()
                }
                .padding(.vertical, 11)
                .overlay(alignment: .bottom) { Hairline(color: Theme.separator.opacity(0.5)) }
                .contentShape(Rectangle())
                .onTapGesture { step = index }
            }

            Spacer()
            VStack(alignment: .leading, spacing: 4) {
                Text("Offline core")
                    .font(.system(size: 10, weight: .medium))
                    .tracking(1.2)
                    .foregroundStyle(Theme.tertiaryText)
                Text("核心功能不需要网络、AI 或外部账户。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.secondaryText)
                    .lineSpacing(2)
            }
            .padding(.bottom, 28)
        }
        .padding(.horizontal, 32)
        .padding(.top, 40)
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case 0: localLibraryStep
        case 1: goalStep
        case 2: importStep
        default: firstTaskStep
        }
    }

    private func heading(_ title: String, _ kicker: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Kicker(text: kicker)
            Text(title)
                .font(.system(size: 32, weight: .regular, design: .serif))
                .foregroundStyle(Theme.primaryText)
        }
        .padding(.bottom, 14)
    }

    private var localLibraryStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("你的资料库，保存在本地", "01 · LIBRARY")
            Text("GrowthOS 是单用户、本地优先的成长与决策系统。所有核心功能离线可用，不要求连接日历、健康服务或 AI 账户。")
                .font(.system(size: 14.5))
                .foregroundStyle(Theme.secondaryText)
                .lineSpacing(4)
                .frame(maxWidth: 560, alignment: .leading)

            VStack(alignment: .leading, spacing: 12) {
                FieldLabel(text: "资料库位置")
                Text(rootPath)
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                HStack(spacing: 10) {
                    Button("在 Finder 中显示") { store.revealDataFolder() }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("选择其他位置…", action: chooseRoot)
                        .buttonStyle(SecondaryButtonStyle())
                }
                Text("备份是使用者的责任：建议每日滚动备份，并在每次升级前手动导出。")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(16)
            .overlay(Rectangle().stroke(Theme.separator, lineWidth: 1))

            HStack(spacing: 22) {
                Label("SQLite 本地数据库", systemImage: "cylinder")
                Label("Markdown 可导出", systemImage: "doc.plaintext")
                Label("附件按哈希去重", systemImage: "paperclip")
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.secondaryText)
        }
    }

    private var goalStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("先放一个长期方向", "02 · DIRECTION")
            Text("目标描述方向与结果，可以跳过。七项能力已建立空白模板，作为长期积累的起点。")
                .font(.system(size: 14.5))
                .foregroundStyle(Theme.secondaryText)
                .lineSpacing(4)
                .frame(maxWidth: 560, alignment: .leading)
            TextField("例如：在半年内独立完成一次复杂系统建模", text: $goalTitle)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 15))
                .frame(maxWidth: 560)

            VStack(spacing: 0) {
                ForEach(store.capabilities.filter(\.isActive)) { capability in
                    HStack {
                        Text(capability.name).font(.system(size: 13))
                        Spacer()
                        Text("证据待积累").font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
                    }
                    .padding(.vertical, 8)
                    .overlay(alignment: .bottom) { Hairline(color: Theme.separator.opacity(0.5)) }
                }
            }
            .frame(maxWidth: 560)
        }
    }

    private var importStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("导入已有资料（可稍后）", "03 · IMPORT")
            Text("导入前会先显示预览与冲突数量，不会覆盖已有记录。第一版先支持手动添加与本地书籍；批量导入在后续版本启用。")
                .font(.system(size: 14.5))
                .foregroundStyle(Theme.secondaryText)
                .lineSpacing(4)
                .frame(maxWidth: 560, alignment: .leading)
            VStack(alignment: .leading, spacing: 10) {
                Label("书籍 CSV：title, authors, isbn, pages", systemImage: "tablecells")
                Label("Markdown 笔记：按文件导入为独立笔记", systemImage: "doc.text")
            }
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondaryText)
            .padding(16)
            .overlay(Rectangle().stroke(Theme.separator, lineWidth: 1))

            Button("稍后导入") { step = 3 }
                .buttonStyle(SecondaryButtonStyle())
        }
    }

    private var firstTaskStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("创建第一件事", "04 · FIRST ACTION")
            Text("Today 会显示今天的安排。创建后可以加入重点，或拖到日历安排时间。")
                .font(.system(size: 14.5))
                .foregroundStyle(Theme.secondaryText)
                .lineSpacing(4)
                .frame(maxWidth: 560, alignment: .leading)
            TextField("例如：安排本周阅读时间", text: $taskTitle)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 15))
                .frame(maxWidth: 560)
            HStack(spacing: 26) {
                Label("任务 ≠ 日程", systemImage: "arrow.triangle.branch")
                Label("聚焦不超过 3 项", systemImage: "3.circle")
                Label("复盘需要证据", systemImage: "checkmark.seal")
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.tertiaryText)
        }
    }

    private var footer: some View {
        HStack {
            if step > 0 {
                Button("上一步") { step -= 1 }
                    .buttonStyle(SecondaryButtonStyle())
            }
            Spacer()
            if step < 3 {
                Button(step == 1 ? "暂时跳过" : "继续") { step += 1 }
                    .buttonStyle(PrimaryButtonStyle())
            } else {
                Button("开始使用 GrowthOS", action: finish)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
    }

    private func chooseRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "选择资料库文件夹"
        if panel.runModal() == .OK, let url = panel.url {
            customRoot = url.path
            UserDefaults.standard.set(url.path, forKey: "GrowthOSDataRoot")
            store.showToast("已记录新位置，重启 GrowthOS 后生效")
        }
    }

    private func finish() {
        store.completeOnboarding(
            firstTaskTitle: taskTitle.isEmpty ? nil : taskTitle,
            goalTitle: goalTitle.isEmpty ? nil : goalTitle
        )
    }
}
