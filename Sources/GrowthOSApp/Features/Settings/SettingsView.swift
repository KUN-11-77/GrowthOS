import SwiftUI
import AppKit
import UserNotifications
import GrowthOSCore

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var backups: [URL] = []
    @State private var schemaVersion = 0
    @State private var confirmRestore: URL?
    @State private var aiEnabled = false
    @State private var aiConsent = false
    @State private var retention = 7
    @State private var orphanLinks = 0
    @State private var trashItems: [TrashItem] = []
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                dataCard
                backupCard
                trashCard
                remindersCard
                aiCard
                maintenanceCard
                aboutCard
            }
            .padding(Theme.Spacing.lg)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("设置")
        .onAppear(perform: refresh)
        .onChange(of: store.revision) { _, _ in refresh() }
        .alert("恢复这个备份？", isPresented: Binding(
            get: { confirmRestore != nil },
            set: { if !$0 { confirmRestore = nil } }
        )) {
            Button("取消", role: .cancel) { confirmRestore = nil }
            Button("恢复并覆盖当前资料库", role: .destructive) {
                if let url = confirmRestore {
                    store.perform({ app in try app.backup.restore(snapshot: url) }, toast: "已恢复备份")
                }
                confirmRestore = nil
                refresh()
            }
        } message: {
            Text("恢复前会先校验哈希、完整性与外键；当前资料库会保留在 backups/pre-restore。此操作不可通过撤销恢复。")
        }
    }

    private func refresh() {
        guard let services = store.services else { return }
        backups = services.backup.snapshots()
        schemaVersion = (try? services.pool.read { db in try db.schemaVersion() }) ?? 0
        aiEnabled = services.ai.isEnabled
        aiConsent = services.ai.hasConsent
        retention = services.settings.int("backup_retention") ?? 7
        orphanLinks = services.links.orphanCount()
        trashItems = services.trash.items()
    }

    private var dataCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("本地资料库").font(Theme.section)
                PropertyRow(label: "位置", value: store.services?.env.root.path ?? "—")
                PropertyRow(label: "数据库", value: "growthos.sqlite · schema v\(schemaVersion)")
                PropertyRow(label: "应用版本", value: AppEnvironment.appVersion)
                Text("所有核心功能离线可用。数据库、附件与导出都保存在这个目录；停止使用 GrowthOS 也可以完整带走。")
                    .font(Theme.tiny)
                    .foregroundStyle(Theme.tertiaryText)
                HStack(spacing: 8) {
                    Button("在 Finder 中显示") { store.revealDataFolder() }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("打开导出目录") {
                        if let url = store.services?.env.exportsURL { NSWorkspace.shared.open(url) }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    private var backupCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("备份与恢复").font(Theme.section)
                    Spacer()
                    Text("保留最近 \(retention) 份").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                }
                HStack(spacing: 8) {
                    Button("立即备份") { _ = store.backupNow(); refresh() }
                        .buttonStyle(PrimaryButtonStyle())
                    Button("验证最近备份") { store.verifyLatestBackup() }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("完整导出") { store.exportAll() }
                        .buttonStyle(SecondaryButtonStyle())
                }
                if backups.isEmpty {
                    Text("还没有备份。首次使用后请立即创建一份，并定期验证。")
                        .font(Theme.small).foregroundStyle(Theme.secondaryText)
                } else {
                    VStack(spacing: 2) {
                        ForEach(backups, id: \.self) { url in
                            HStack {
                                Image(systemName: "externaldrive.badge.timemachine").foregroundStyle(Theme.secondaryText)
                                Text(url.lastPathComponent).font(Theme.small)
                                Spacer()
                                Button("验证") {
                                    store.perform { app in _ = try app.backup.verify(snapshot: url) }
                                    store.showToast("备份校验通过")
                                }
                                .buttonStyle(.plain).font(Theme.tiny).foregroundStyle(Theme.accent)
                                Button("恢复") { confirmRestore = url }
                                    .buttonStyle(.plain).font(Theme.tiny).foregroundStyle(Theme.warning)
                            }
                            .padding(.vertical, 5)
                            DividerLine()
                        }
                    }
                }
                Text("快照包含 schema 版本、文件 SHA-256 与创建时间；恢复前先在临时目录完成完整性与外键检查。")
                    .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
            }
        }
    }

    private var trashCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("回收站").font(Theme.section)
                    Spacer()
                    Text("\(trashItems.count) 项").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                }
                Text("删除的书籍、笔记、任务与日程先进入这里。恢复会保留原 ID 与关系；彻底删除不可撤销。")
                    .font(Theme.tiny)
                    .foregroundStyle(Theme.tertiaryText)
                if trashItems.isEmpty {
                    Text("没有待恢复的对象")
                        .font(Theme.small)
                        .foregroundStyle(Theme.secondaryText)
                } else {
                    ForEach(trashItems.prefix(12)) { item in
                        HStack(spacing: 8) {
                            Text(item.kind.label)
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 36, alignment: .leading)
                            Text(item.title)
                                .font(Theme.small)
                                .lineLimit(1)
                            Spacer()
                            Text(DateUtils.format(item.deletedAt, format: "M月d日"))
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.tertiaryText)
                            Button("恢复") {
                                store.perform({ app in try app.trash.restore(item) }, toast: "已恢复")
                                refresh()
                            }
                            .buttonStyle(.plain)
                            .font(Theme.small)
                            .foregroundStyle(Theme.accent)
                            Button("彻底删除") {
                                store.perform({ app in try app.trash.purge(item) }, toast: "已彻底删除")
                                refresh()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.error)
                        }
                        .padding(.vertical, 4)
                        DividerLine()
                    }
                }
            }
        }
    }

    private var remindersCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("日程提醒").font(Theme.section)
                    Spacer()
                    TagChip(text: notificationLabel, color: notificationStatus == .authorized ? Theme.success : Theme.secondaryText)
                }
                Text("提醒只对具体 occurrence 排程；拒绝通知权限时事件仍然可以保存。修改重复规则会重建未来通知窗口。")
                    .font(Theme.tiny)
                    .foregroundStyle(Theme.tertiaryText)
                HStack(spacing: 8) {
                    if notificationStatus == .notDetermined || notificationStatus == .denied {
                        Button("请求通知权限") {
                            Task {
                                await store.requestNotificationPermission()
                                await ReminderScheduler.shared.refreshStatus()
                                notificationStatus = ReminderScheduler.shared.status
                            }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    } else {
                        Button("重新调度未来 14 天提醒") {
                            store.perform { _ in }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    Text("通知权限在系统设置中可随时关闭")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
        }
        .task {
            await ReminderScheduler.shared.refreshStatus()
            notificationStatus = ReminderScheduler.shared.status
        }
    }

    private var notificationLabel: String {
        switch notificationStatus {
        case .authorized, .provisional: return "已允许"
        case .denied: return "已拒绝"
        case .notDetermined: return "未请求"
        case .ephemeral: return "临时"
        @unknown default: return "未知"
        }
    }

    private var aiCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("AI（可选，默认关闭）").font(Theme.section)
                    Spacer()
                    TagChip(text: aiEnabled ? (aiConsent ? "已启用 · 已授权" : "已启用 · 未授权") : "关闭",
                            color: aiEnabled ? Theme.accent : Theme.secondaryText)
                }
                Text("当前实现使用本地规则审阅，不联网、不发送数据。启用外部模型前必须先展示发送字段、供应商与费用估计。")
                    .font(Theme.small).foregroundStyle(Theme.secondaryText)
                HStack(spacing: 8) {
                    if aiEnabled {
                        Button("关闭 AI") {
                            store.perform { app in
                                try app.settings.setBool("ai_enabled", false)
                                try app.ai.revokeConsent()
                            }
                            refresh()
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        if aiConsent {
                            Button("撤销授权") {
                                store.perform { app in try app.ai.revokeConsent() }
                                refresh()
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }
                    } else {
                        Button("启用本地规则审阅") {
                            store.perform { app in
                                try app.settings.setBool("ai_enabled", true)
                                try app.ai.grantConsent(purpose: "写作/复盘审阅", scope: ["note": ["selected"]])
                            }
                            refresh()
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    let suggestions = store.services?.ai.suggestions() ?? []
                    if !suggestions.isEmpty {
                        Text("\(suggestions.count) 条建议记录").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                    }
                }
                Text("关闭 AI 后核心功能仍完整可用；AI 输出永远是 Suggestion，只有 Accept 才进入业务记录，且不修改原文。")
                    .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
            }
        }
    }

    private var maintenanceCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("维护与完整性").font(Theme.section)
                PropertyRow(label: "孤儿链接", value: "\(orphanLinks) 条")
                PropertyRow(label: "附件去重", value: "按 SHA-256 内容哈希")
                HStack(spacing: 8) {
                    Button("扫描整合性") {
                        store.perform { app in
                            let integrity = try app.pool.read { db in try db.integrityCheck() }
                            if integrity != "ok" { throw DomainError.storage("完整性检查失败：\(integrity)") }
                        }
                        store.showToast("数据库完整性检查通过")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button("清理孤儿附件") {
                        store.perform { app in
                            let removed = try app.attachments.cleanupOrphans()
                            store.showToast("已清理 \(removed) 个孤儿文件")
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    private var aboutCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("关于 GrowthOS").font(Theme.section)
                Text("Understand the World. Understand Yourself. Build What Matters.")
                    .font(.system(size: 14, design: .serif))
                    .foregroundStyle(Theme.secondaryText)
                Text("macOS 原生 · 本地优先 · 单用户 · 模块化单体。Today 与 Insights 只读派生视图，事实写入各模块自己的服务。")
                    .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                HStack(spacing: 8) {
                    Button("重新查看入门") { store.showOnboarding = true }
                        .buttonStyle(SecondaryButtonStyle())
                    Text("v\(AppEnvironment.appVersion) · 蓝图 v0.2")
                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                }
            }
        }
    }
}
