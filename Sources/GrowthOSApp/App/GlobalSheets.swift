import SwiftUI
import GrowthOSCore

struct GlobalSheetView: View {
    let sheet: GlobalSheet

    var body: some View {
        switch sheet {
        case .quickCapture:
            QuickCaptureSheet()
        case .search:
            SearchSheet()
        case .commandPalette:
            CommandPaletteSheet()
        case .newTask(let prefill):
            NewTaskSheet(prefill: prefill)
        case .scheduleTask(let taskID):
            ScheduleTaskSheet(taskID: taskID)
        case .newEvent(let start):
            NewEventSheet(initialStart: start)
        case .newNote(let kind):
            NewNoteSheet(kind: kind)
        case .newBook:
            NewBookSheet()
        case .onboarding:
            EmptyView()
        }
    }
}

struct SheetHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(Theme.section)
            if let subtitle {
                Text(subtitle).font(Theme.small).foregroundStyle(Theme.secondaryText)
            }
        }
    }
}

struct QuickCaptureSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var kind = "auto"
    @FocusState private var focused: Bool

    private let kinds: [(String, String)] = [
        ("auto", "自动"), ("text", "想法"), ("task", "任务"), ("url", "链接"), ("book", "书"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "快速收集", subtitle: "保存到 Inbox，稍后整理。")

            ZStack(alignment: .topLeading) {
                TextEditor(text: $text)
                    .font(Theme.body)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .focused($focused)
                    .frame(height: 170)
                if text.isEmpty {
                    Text("一个想法、一个链接、一本想读的书…")
                        .font(Theme.body)
                        .foregroundStyle(Theme.tertiaryText)
                        .padding(.horizontal, 13)
                        .padding(.top, 16)
                        .allowsHitTesting(false)
                }
            }
            .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: Theme.Radius.small))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.small).stroke(Theme.separator, lineWidth: 1))

            HStack(spacing: 6) {
                ForEach(kinds, id: \.0) { item in
                    Button {
                        kind = item.0
                    } label: {
                        Text(item.1)
                            .font(Theme.small)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(kind == item.0 ? Theme.accent.opacity(0.16) : Theme.surfaceAlt, in: Capsule())
                            .foregroundStyle(kind == item.0 ? Theme.accent : Theme.secondaryText)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("⌘↩ 保存")
                    .font(Theme.tiny)
                    .foregroundStyle(Theme.tertiaryText)
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("保存到 Inbox") { save() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 540, height: 380)
        .onAppear { focused = true }
    }

    private func save() {
        let resolved = kind == "auto" ? nil : kind
        store.perform({ app in
            _ = try app.inbox.capture(text, kind: resolved)
        }, toast: "已保存到 Inbox，可随时整理")
        store.route = .inbox
        store.sheet = nil
        dismiss()
    }
}

struct SearchSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var scope: SearchScope = .all
    @State private var results: [SearchHit] = []
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            SheetHeader(title: "搜索", subtitle: "本地全文检索：书籍、笔记、来源与任务。离线可用。")
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondaryText)
                TextField("搜索标题、正文、ISBN…", text: $query)
                    .textFieldStyle(.plain)
                    .font(Theme.body)
                    .focused($focused)
                    .onChange(of: query) { _, _ in runSearch() }
                Picker("", selection: $scope) {
                    Text("全部").tag(SearchScope.all)
                    Text("书籍").tag(SearchScope.books)
                    Text("笔记").tag(SearchScope.notes)
                    Text("来源").tag(SearchScope.sources)
                }
                .pickerStyle(.segmented)
                .tint(Theme.accent)
                .frame(width: 240)
                .onChange(of: scope) { _, _ in runSearch() }
            }
            .padding(10)
            .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: Theme.Radius.small))

            if results.isEmpty {
                VStack(spacing: 8) {
                    Text(query.isEmpty ? "输入关键词开始搜索" : "没有找到结果")
                        .foregroundStyle(Theme.secondaryText)
                        .font(Theme.small)
                    if !query.isEmpty {
                        Button("清除筛选") { query = ""; results = [] }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(results) { hit in
                            Button { open(hit) } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Text(hit.kind.label)
                                        .font(Theme.tiny)
                                        .foregroundStyle(Theme.accent)
                                        .frame(width: 48, alignment: .leading)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(hit.title).font(Theme.body).foregroundStyle(Theme.primaryText)
                                        if !hit.snippet.isEmpty {
                                            Text(hit.snippet)
                                                .font(Theme.tiny)
                                                .foregroundStyle(Theme.secondaryText)
                                                .lineLimit(2)
                                        }
                                    }
                                    Spacer()
                                    if let date = hit.updatedAt {
                                        Text(DateUtils.format(date, format: "MM-dd"))
                                            .font(Theme.tiny)
                                            .foregroundStyle(Theme.tertiaryText)
                                    }
                                }
                                .padding(.vertical, 7)
                                .padding(.horizontal, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .background(Theme.surfaceAlt.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 640, height: 480)
        .onAppear { focused = true }
    }

    private func runSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { results = []; return }
        results = store.services?.search.search(trimmed, scope: scope, limit: 40) ?? []
    }

    private func open(_ hit: SearchHit) {
        switch hit.kind {
        case .book:
            store.route = .library
            store.selectedBookID = hit.id
        case .note:
            store.route = .reflection
            store.selectedNoteID = hit.id
        case .task:
            store.route = .today
            store.selectedTaskID = hit.id
        case .event:
            store.route = .calendar
        case .sourceItem:
            store.route = .library
        }
        store.sheet = nil
        dismiss()
    }
}

struct CommandPaletteSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    private struct Command: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let symbol: String
        let action: () -> Void
    }

    private var commands: [Command] {
        var list: [Command] = AppRoute.allCases.map { route in
            Command(id: "route-\(route.rawValue)", title: route.title, subtitle: "前往", symbol: route.symbol) {
                store.route = route
            }
        }
        list.append(Command(id: "new-task", title: "新建任务", subtitle: "⌘N", symbol: "checklist") { store.sheet = .newTask() })
        list.append(Command(id: "new-event", title: "新建日程", subtitle: "⇧⌘N", symbol: "calendar.badge.plus") { store.sheet = .newEvent() })
        list.append(Command(id: "new-note", title: "新建笔记", subtitle: "⌥⌘N", symbol: "square.and.pencil") { store.sheet = .newNote(kind: .thinkingNote) })
        list.append(Command(id: "capture", title: "快速收集", subtitle: "⇧⌘K", symbol: "tray.and.arrow.down") { store.sheet = .quickCapture })
        list.append(Command(id: "search", title: "搜索", subtitle: "⌘F", symbol: "magnifyingglass") { store.sheet = .search })
        list.append(Command(id: "backup", title: "立即备份", subtitle: "数据", symbol: "externaldrive.badge.timemachine") { _ = store.backupNow() })
        list.append(Command(id: "export", title: "完整导出", subtitle: "数据", symbol: "square.and.arrow.up") { store.exportAll() })
        list.append(Command(id: "reveal", title: "在 Finder 中显示资料库", subtitle: "数据", symbol: "folder") { store.revealDataFolder() })
        return list
    }

    private var filtered: [Command] {
        guard !query.isEmpty else { return commands }
        return commands.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.subtitle.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "command").foregroundStyle(Theme.secondaryText)
                TextField("搜索命令…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .focused($focused)
                    .onChange(of: query) { _, _ in highlighted = 0 }
            }
            .padding(14)
            DividerLine()
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { index, command in
                        Button {
                            command.action()
                            if store.sheet != nil, !isSelfClosing(command) { }
                            dismiss()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: command.symbol)
                                    .frame(width: 20)
                                    .foregroundStyle(Theme.accent)
                                Text(command.title).font(Theme.body)
                                Spacer()
                                Text(command.subtitle).font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(index == highlighted ? Theme.selection : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { if $0 { highlighted = index } }
                    }
                }
                .padding(6)
            }
            .frame(maxHeight: 320)
        }
        .frame(width: 560, height: 420)
        .onAppear { focused = true }
        .onExitCommand { dismiss() }
    }

    private func isSelfClosing(_ command: Command) -> Bool {
        command.id == "backup" || command.id == "export" || command.id == "reveal"
    }
}
