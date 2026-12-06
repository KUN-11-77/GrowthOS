import SwiftUI
import AppKit
import UserNotifications
import GrowthOSCore

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var backups: [URL] = []
    @State private var lastBackupAt: Date?
    @State private var schemaVersion = 0
    @State private var confirmRestore: URL?
    @State private var aiEnabled = false
    @State private var aiConsent = false
    @State private var retention = 14
    @State private var orphanLinks = 0
    @State private var trashItems: [TrashItem] = []
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var provider = "local"
    @State private var deepSeekKey = ""
    @State private var deepSeekModel = "deepseek-chat"
    @State private var deepSeekBase = "https://api.deepseek.com"
    @State private var connectionState: String?
    @State private var testing = false
    @State private var obsidianVault = ""
    @State private var obsidianEnabled = false
    @State private var obsidianFolder = "GrowthOS"
    @State private var dailyQuoteEnabled = true
    @State private var dailyReviewEnabled = true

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
            Text("会先校验快照；当前资料库备份到 backups/pre-restore。此操作不可撤销。")
        }
    }

    private func refresh() {
        guard let services = store.services else { return }
        backups = services.backup.snapshots()
        lastBackupAt = backups.first.flatMap { url in
            (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
        }
        schemaVersion = (try? services.pool.read { db in try db.schemaVersion() }) ?? 0
        aiEnabled = services.ai.isEnabled
        aiConsent = services.ai.hasConsent
        retention = services.settings.int("backup_retention") ?? 14
        orphanLinks = services.links.orphanCount()
        trashItems = services.trash.items()
        provider = services.settings.string("ai_provider") ?? "local"
        deepSeekKey = KeychainStore.get("deepseek-api-key") ?? ""
        deepSeekModel = services.settings.string("ai_model") ?? "deepseek-chat"
        deepSeekBase = services.settings.string("ai_base_url") ?? "https://api.deepseek.com"
        obsidianVault = UserDefaults.standard.string(forKey: "obsidian_vault_path") ?? ""
        obsidianEnabled = UserDefaults.standard.bool(forKey: "obsidian_enabled")
        obsidianFolder = UserDefaults.standard.string(forKey: "obsidian_folder") ?? "GrowthOS"
        dailyQuoteEnabled = UserDefaults.standard.object(forKey: "daily_quote_enabled") as? Bool ?? true
        dailyReviewEnabled = UserDefaults.standard.object(forKey: "daily_review_enabled") as? Bool ?? true
    }

    private var dataCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("本地资料库").font(Theme.section)
                    InfoTip(text: "数据库、附件与导出都在此目录。")
                    Spacer()
                }
                PropertyRow(label: "位置", value: store.services?.env.root.path ?? "—")
                PropertyRow(label: "数据库", value: "growthos.sqlite · schema v\(schemaVersion)")
                PropertyRow(label: "应用版本", value: AppEnvironment.appVersion)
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

    private func backupStatus(_ date: Date) -> String {
        let hours = Date().timeIntervalSince(date) / 3600
        if hours < 1 { return "最近备份：刚刚" }
        if hours < 24 { return "最近备份：\(Int(hours)) 小时前" }
        return "最近备份：\(Int(hours / 24)) 天前"
    }

    private var backupCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("备份与恢复").font(Theme.section)
                    InfoTip(text: "快照含 schema、文件哈希与时间；恢复前会校验。")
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
                if let lastBackupAt {
                    Text(backupStatus(lastBackupAt))
                        .font(Theme.caption)
                        .foregroundStyle(Date().timeIntervalSince(lastBackupAt) > 48 * 3600 ? Theme.warning : Theme.secondaryText)
                } else {
                    Text("还没有备份")
                        .font(Theme.small).foregroundStyle(Theme.secondaryText)
                }
                if !backups.isEmpty {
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
            }
        }
    }

    private var trashCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("回收站").font(Theme.section)
                    InfoTip(text: "删除的内容可恢复；彻底删除不可撤销。")
                    Spacer()
                    Text("\(trashItems.count) 项").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                }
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
                    InfoTip(text: "只提醒设置过提醒的日程；拒绝权限不影响保存。")
                    Spacer()
                    TagChip(text: notificationLabel, color: notificationStatus == .authorized ? Theme.success : Theme.secondaryText)
                }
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
                }
                DividerLine()
                Toggle("每日一句 · 10:00", isOn: Binding(
                    get: { dailyQuoteEnabled },
                    set: { value in
                        dailyQuoteEnabled = value
                        UserDefaults.standard.set(value, forKey: "daily_quote_enabled")
                        ReminderScheduler.shared.scheduleDailyQuote()
                    }
                ))
                .toggleStyle(.switch)
                .tint(Theme.accent)
                Toggle("每日复盘 · 23:00", isOn: Binding(
                    get: { dailyReviewEnabled },
                    set: { value in
                        dailyReviewEnabled = value
                        UserDefaults.standard.set(value, forKey: "daily_review_enabled")
                        ReminderScheduler.shared.scheduleDailyReview()
                    }
                ))
                .toggleStyle(.switch)
                .tint(Theme.accent)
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
                    Text("AI").font(Theme.section)
                    InfoTip(text: "只发送你确认的笔记与书目；结果确认后才写入。")
                    Spacer()
                    TagChip(text: aiEnabled ? (aiConsent ? "已启用 · 已授权" : "已启用 · 未授权") : "关闭",
                            color: aiEnabled ? Theme.accent : Theme.secondaryText)
                }

                Picker("Provider", selection: $provider) {
                    Text("本地规则").tag("local")
                    Text("DeepSeek").tag("deepseek")
                }
                .pickerStyle(.segmented)
                .tint(Theme.accent)
                .labelsHidden()
                .frame(width: 240)
                .onChange(of: provider) { _, _ in
                    store.perform { app in try app.settings.set("ai_provider", provider) }
                }

                if provider == "deepseek" {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            SecureField("DeepSeek API Key（保存在钥匙串）", text: $deepSeekKey)
                                .textFieldStyle(.roundedBorder)
                            Button("保存") {
                                KeychainStore.set(deepSeekKey, for: "deepseek-api-key")
                                store.perform { app in
                                    try app.settings.set("ai_model", deepSeekModel)
                                    try app.settings.set("ai_base_url", deepSeekBase)
                                }
                                connectionState = "已保存到钥匙串"
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }
                        HStack(spacing: 8) {
                            TextField("模型", text: $deepSeekModel).textFieldStyle(.roundedBorder).frame(width: 160)
                            TextField("Base URL", text: $deepSeekBase).textFieldStyle(.roundedBorder)
                        }
                        HStack(spacing: 10) {
                            Button(testing ? "测试中…" : "测试连接") {
                                testing = true
                                connectionState = nil
                                Task {
                                    do {
                                        _ = try await DeepSeekClient(config: DeepSeekConfig(
                                            apiKey: deepSeekKey, model: deepSeekModel,
                                            baseURL: URL(string: deepSeekBase) ?? URL(string: "https://api.deepseek.com")!)
                                        ).ping()
                                        connectionState = "连接成功"
                                    } catch {
                                        connectionState = (error as? LocalizedError)?.errorDescription ?? "\(error)"
                                    }
                                    testing = false
                                }
                            }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(testing || deepSeekKey.isEmpty)
                            if let connectionState {
                                Text(connectionState)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(connectionState == "连接成功" ? Theme.success : Theme.warning)
                                    .lineLimit(2)
                            }
                        }
                    }
                }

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
                        Button("启用 AI") {
                            store.perform { app in
                                try app.settings.setBool("ai_enabled", true)
                                try app.ai.grantConsent(purpose: "笔记整理/写作审阅", scope: ["note": ["selected"]])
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
            }
        }
    }

    private var obsidianCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Obsidian 同步").font(Theme.section)
                    InfoTip(text: "单向导出 Markdown；Obsidian 中的修改不会回写。")
                    Spacer()
                    TagChip(text: obsidianEnabled ? "单向导出" : "未启用", color: obsidianEnabled ? Theme.accent : Theme.secondaryText)
                }
                HStack(spacing: 8) {
                    Text(obsidianVault.isEmpty ? "尚未选择 Vault" : obsidianVault)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                    Spacer()
                    Button("选择 Vault…") { chooseVault() }
                        .buttonStyle(SecondaryButtonStyle())
                    if !obsidianVault.isEmpty {
                        Button("清除") {
                            UserDefaults.standard.removeObject(forKey: "obsidian_vault_path")
                            obsidianVault = ""
                            obsidianEnabled = false
                            UserDefaults.standard.set(false, forKey: "obsidian_enabled")
                        }
                        .buttonStyle(.plain)
                        .font(Theme.tiny)
                        .foregroundStyle(Theme.tertiaryText)
                    }
                }
                HStack(spacing: 10) {
                    TextField("子目录", text: $obsidianFolder)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 160)
                        .onSubmit(saveObsidian)
                    Toggle("保存后自动导出", isOn: $obsidianEnabled)
                        .onChange(of: obsidianEnabled) { _, _ in saveObsidian() }
                    Button("保存设置", action: saveObsidian)
                        .buttonStyle(SecondaryButtonStyle())
                    Button("同步全部笔记") {
                        saveObsidian()
                        store.syncAllToObsidian()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    private func saveObsidian() {
        UserDefaults.standard.set(obsidianVault, forKey: "obsidian_vault_path")
        UserDefaults.standard.set(obsidianEnabled, forKey: "obsidian_enabled")
        UserDefaults.standard.set(obsidianFolder, forKey: "obsidian_folder")
    }

    private func chooseVault() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "选择 Obsidian Vault"
        if panel.runModal() == .OK, let url = panel.url {
            obsidianVault = url.path
            obsidianEnabled = true
            saveObsidian()
        }
    }

    private var maintenanceCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("维护与完整性").font(Theme.section)
                    InfoTip(text: "检查数据库完整性，清理未被引用的附件。")
                    Spacer()
                }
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
                Text("本地优先，数据归你。Today 与 Insights 只读。")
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
