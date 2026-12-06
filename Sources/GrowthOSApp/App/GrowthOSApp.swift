import SwiftUI
import AppKit
import GrowthOSCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var store: AppStore?
    func applicationWillTerminate(_ notification: Notification) {
        store?.backupBeforeQuit()
    }
}

@main
struct GrowthOSApp: App {
    @StateObject private var store = AppStore()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(Theme.accent)
                .accentColor(Theme.accent)
                .frame(minWidth: 900, idealWidth: 1280, minHeight: 620, idealHeight: 860)
                .preferredColorScheme(nil)
                .onAppear { appDelegate.store = store }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1280, height: 860)
        .commands {
            AppCommands(store: store)
        }
    }
}

struct AppCommands: Commands {
    @ObservedObject var store: AppStore

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("新建任务") { store.sheet = .newTask() }
                .keyboardShortcut("n", modifiers: .command)
            Button("新建日程") { store.sheet = .newEvent() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("新建笔记") { store.sheet = .newNote(kind: .thinkingNote) }
                .keyboardShortcut("n", modifiers: [.command, .option])
            Divider()
            Button("快速收集…") { store.sheet = .quickCapture }
                .keyboardShortcut("k", modifiers: [.command, .shift])
        }

        CommandGroup(replacing: .appSettings) {
            Button("设置…") { store.route = .settings }
                .keyboardShortcut(",", modifiers: .command)
        }

        CommandMenu("前往") {
            ForEach(AppRoute.allCases.filter { $0.shortcut != nil }) { route in
                Button(route.title) { store.route = route }
                    .keyboardShortcut(route.shortcut!, modifiers: .command)
            }
            Divider()
            Button("命令面板…") { store.sheet = .commandPalette }
                .keyboardShortcut("k", modifiers: .command)
            Button("搜索…") { store.sheet = .search }
                .keyboardShortcut("f", modifiers: .command)
        }

        CommandMenu("数据") {
            Button("立即备份") { _ = store.backupNow() }
                .keyboardShortcut("b", modifiers: [.command, .shift])
            Button("验证最近备份") { store.verifyLatestBackup() }
            Button("完整导出…") { store.exportAll() }
            Divider()
            Button("在 Finder 中显示资料库") { store.revealDataFolder() }
        }
    }
}
