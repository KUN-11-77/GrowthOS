import SwiftUI
import GrowthOSCore

enum InboxFilter: String, CaseIterable {
    case new = "待整理"
    case converted = "已转换"
    case archived = "已归档"
    case all = "全部"
}

struct InboxView: View {
    @EnvironmentObject var store: AppStore
    @State private var filter: InboxFilter = .new
    @State private var selectedID: String?
    @State private var checked: Set<String> = []
    @State private var captureText = ""
    @State private var captureKind = "auto"
    @State private var target = ConversionKind.task
    @State private var title = ""
    @State private var dueDate = Date()
    @State private var hasDue = false
    @State private var eventStart = Date().addingTimeInterval(3600)
    @State private var eventEnd = Date().addingTimeInterval(7200)
    @State private var bookAuthor = ""
    @State private var bookPages = ""
    @State private var noteKind: NoteKind = .freeform
    @State private var undoItemID: String?
    @FocusState private var captureFocused: Bool

    enum ConversionKind: String, CaseIterable {
        case task = "任务"
        case event = "日程"
        case book = "书籍"
        case note = "笔记"
    }

    private var items: [InboxItem] {
        switch filter {
        case .new: return store.inboxItems.filter { $0.status == .new }
        case .converted: return store.inboxItems.filter { $0.status == .converted }
        case .archived: return store.inboxItems.filter { $0.status == .archived }
        case .all: return store.inboxItems
        }
    }

    private var selectedItem: InboxItem? { items.first { $0.id == selectedID } ?? store.inboxItems.first { $0.id == selectedID } }

    var body: some View {
        VStack(spacing: 0) {
            captureBar
            DividerLine()
            HStack(spacing: 0) {
                listPane.frame(width: 330)
                DividerLine().frame(width: 1)
                detailPane.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Inbox")
        .onAppear {
            if selectedID == nil { selectedID = items.first?.id }
        }
        .onChange(of: filter) { _, _ in
            selectedID = items.first?.id
            checked.removeAll()
        }
        .onChange(of: selectedID) { _, _ in prefill() }
        .onChange(of: store.revision) { _, _ in
            if let id = selectedID, !store.inboxItems.contains(where: { $0.id == id }) { selectedID = items.first?.id }
        }
    }

    // MARK: Capture

    private var captureBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "tray.and.arrow.down")
                .foregroundStyle(Theme.accent)
            TextField("记下一个想法、链接或任务…（回车保存到 Inbox）", text: $captureText)
                .textFieldStyle(.plain)
                .font(Theme.body)
                .focused($captureFocused)
                .onSubmit(capture)
            Picker("", selection: $captureKind) {
                Text("自动").tag("auto")
                Text("想法").tag("text")
                Text("任务").tag("task")
                Text("链接").tag("url")
                Text("书").tag("book")
            }
            .labelsHidden()
            .frame(width: 90)
            Button("保存", action: capture)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(captureText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, 10)
        .background(Theme.surface)
    }

    private func capture() {
        let text = captureText
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let kind = captureKind == "auto" ? nil : captureKind
        store.perform({ app in
            _ = try app.inbox.capture(text, kind: kind)
        }, toast: "已保存到 Inbox")
        captureText = ""
        filter = .new
        captureFocused = true
    }

    // MARK: List

    private var listPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Picker("", selection: $filter) {
                    ForEach(InboxFilter.allCases, id: \.self) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .tint(Theme.accent)
                .labelsHidden()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            if !checked.isEmpty {
                HStack(spacing: 8) {
                    Text("已选 \(checked.count) 项").font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                    Button("批量转任务") { batchConvert(to: .task) }
                        .font(Theme.tiny)
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.accent)
                    Button("批量转笔记") { batchConvert(to: .note) }
                        .font(Theme.tiny)
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.accent)
                    Spacer()
                    Button("清除") { checked.removeAll() }
                        .font(Theme.tiny).buttonStyle(.plain).foregroundStyle(Theme.tertiaryText)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
            }

            if items.isEmpty {
                EmptyStateView(title: filter == .new ? "Inbox 是空的" : "没有条目",
                               message: filter == .new ? "在上方记录想法或链接，稍后整理。" : "切换筛选查看其他状态。",
                               actionTitle: filter == .new ? "快速收集" : nil,
                               action: filter == .new ? { store.sheet = .quickCapture } : nil)
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(items) { item in
                            itemRow(item)
                        }
                    }
                    .padding(6)
                }
            }
        }
        .background(Theme.canvas)
    }

    private func itemRow(_ item: InboxItem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Toggle("", isOn: Binding(
                get: { checked.contains(item.id) },
                set: { value in
                    if value { checked.insert(item.id) } else { checked.remove(item.id) }
                }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .controlSize(.mini)
            .padding(.top, 2)

            Image(systemName: icon(for: item.kind))
                .font(.system(size: 12))
                .foregroundStyle(item.status == .new ? Theme.accent : Theme.tertiaryText)
                .frame(width: 16)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayText)
                    .font(Theme.small)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Text(DateUtils.format(item.createdAt, format: "M月d日 HH:mm"))
                    if item.status != .new { Text(statusLabel(item.status)) }
                }
                .font(Theme.tiny)
                .foregroundStyle(Theme.tertiaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(selectedID == item.id ? Theme.selection : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture { selectedID = item.id }
    }

    private func icon(for kind: String) -> String {
        switch kind {
        case "url": return "link"
        case "book": return "book"
        case "task": return "checklist"
        case "event": return "calendar"
        case "note": return "note.text"
        default: return "text.alignleft"
        }
    }

    private func statusLabel(_ status: InboxStatus) -> String {
        switch status {
        case .new: return "待整理"
        case .triaged: return "已整理"
        case .converted: return "已转换"
        case .archived: return "已归档"
        }
    }

    // MARK: Detail

    private var detailPane: some View {
        Group {
            if let item = selectedItem {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                        HStack {
                            Text("原始记录").font(Theme.section)
                            Spacer()
                            TagChip(text: statusLabel(item.status), color: item.status == .converted ? Theme.success : Theme.secondaryText)
                        }
                        Text(item.rawText)
                            .font(Theme.body)
                            .foregroundStyle(Theme.primaryText)
                            .textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 8))

                        if let urlString = item.url, let url = URL(string: urlString) {
                            Link(destination: url) {
                                Label(urlString, systemImage: "arrow.up.right.square")
                                    .font(Theme.small)
                                    .lineLimit(1)
                            }
                        }

                        if item.status == .converted {
                            Card {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("已转换").font(Theme.small.weight(.medium))
                                    Text("目标：\(item.convertedType ?? "—")").font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                                    Button("撤销转换") {
                                        store.perform({ app in try app.inbox.undoConversion(itemID: item.id) }, toast: "已撤销，原记录回到 Inbox")
                                    }
                                    .buttonStyle(SecondaryButtonStyle())
                                }
                            }
                        } else if item.status == .new {
                            conversionForm(item)
                        } else {
                            Text("该条目已归档，不再参与整理。")
                                .font(Theme.small).foregroundStyle(Theme.secondaryText)
                        }

                        if let undoItemID {
                            HStack {
                                Image(systemName: "checkmark.circle").foregroundStyle(Theme.success)
                                Text("已转换").font(Theme.small)
                                Button("撤销") {
                                    store.perform({ app in try app.inbox.undoConversion(itemID: undoItemID) }, toast: "已撤销转换")
                                    self.undoItemID = nil
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(Theme.accent)
                                Spacer()
                            }
                            .padding(10)
                            .background(Theme.success.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        }

                        DividerLine()
                        HStack {
                            Button("归档") {
                                store.perform({ app in
                                    _ = try app.inbox.convert(itemID: item.id, to: .archive)
                                }, toast: "已归档")
                                selectedID = nil
                            }
                            .buttonStyle(SecondaryButtonStyle())
                            Spacer()
                            Button("删除") {
                                store.perform({ app in try app.inbox.delete(item.id) }, toast: "已删除该记录")
                                selectedID = nil
                            }
                            .buttonStyle(DestructiveButtonStyle())
                        }
                    }
                    .padding(Theme.Spacing.lg)
                }
            } else {
                EmptyStateView(title: "选择一条记录", message: "选择左侧条目，转换为任务、日程、书籍或笔记。",
                               actionTitle: "快速收集") { store.sheet = .quickCapture }
            }
        }
    }

    private func conversionForm(_ item: InboxItem) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                Text("整理为").font(Theme.small.weight(.medium))
                Picker("", selection: $target) {
                    ForEach(ConversionKind.allCases, id: \.self) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .tint(Theme.accent)
                .labelsHidden()

                TextField("标题", text: $title)
                    .textFieldStyle(.roundedBorder)

                switch target {
                case .task:
                    HStack {
                        Toggle("到期日", isOn: $hasDue)
                        if hasDue {
                            DatePicker("", selection: $dueDate, displayedComponents: .date).labelsHidden()
                        }
                    }
                    .font(Theme.small)
                case .event:
                    DatePicker("开始", selection: $eventStart, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("结束", selection: $eventEnd, displayedComponents: [.date, .hourAndMinute])
                    Text("日程需要填写时间。")
                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                case .book:
                    HStack {
                        TextField("作者（逗号分隔）", text: $bookAuthor).textFieldStyle(.roundedBorder)
                        TextField("页数", text: $bookPages).textFieldStyle(.roundedBorder).frame(width: 70)
                    }
                case .note:
                    Picker("笔记类型", selection: $noteKind) {
                        Text("思考笔记").tag(NoteKind.thinkingNote)
                        Text("阅读笔记").tag(NoteKind.readingNote)
                        Text("独立文章").tag(NoteKind.article)
                        Text("自由笔记").tag(NoteKind.freeform)
                    }
                    .frame(width: 220)
                }

                Button("转换为\(target.rawValue)", action: { convert(item) })
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func prefill() {
        guard let item = selectedItem else { return }
        title = item.displayText
        noteKind = .freeform
        hasDue = false
        bookAuthor = ""
        bookPages = ""
        if target == .event {
            eventStart = Date().addingTimeInterval(3600)
            eventEnd = eventStart.addingTimeInterval(3600)
        }
    }

    private func convert(_ item: InboxItem) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let targetKind = target
        let due = hasDue ? LocalDate(date: dueDate, zone: .current).value : nil
        let start = eventStart
        let end = eventEnd
        let authorLine = bookAuthor
        let pages = Double(bookPages)
        let noteType = noteKind
        let raw = item.rawText
        store.perform({ app in
            switch targetKind {
            case .task:
                _ = try app.inbox.convert(itemID: item.id, to: .task(title: trimmed, due: due))
            case .event:
                _ = try app.inbox.convert(itemID: item.id, to: .event(title: trimmed, start: start, end: end))
            case .book:
                let authors = authorLine.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                _ = try app.inbox.convert(itemID: item.id, to: .book(BookCandidate(title: trimmed, authors: authors, totalUnits: pages)))
            case .note:
                _ = try app.inbox.convert(itemID: item.id, to: .note(kind: noteType, title: trimmed, body: raw))
            }
        }, toast: "已转换为\(targetKind.rawValue)")
        undoItemID = item.id
        selectedID = nil
    }

    private func batchConvert(to kind: ConversionKind) {
        let targets = items.filter { checked.contains($0.id) }
        guard !targets.isEmpty else { return }
        var results: [ConversionResult] = []
        store.perform { app in
            switch kind {
            case .task:
                results = app.inbox.convertBatch(targets.map(\.id), to: .task(title: nil, due: nil))
            case .note:
                results = targets.map { item in
                    do {
                        let id = try app.inbox.convert(itemID: item.id, to: .note(kind: .freeform, title: item.displayText, body: item.rawText))
                        return ConversionResult(itemID: item.id, targetID: id, error: nil)
                    } catch {
                        return ConversionResult(itemID: item.id, targetID: nil, error: (error as? LocalizedError)?.errorDescription ?? "\(error)")
                    }
                }
            default:
                break
            }
        }
        let succeeded = results.filter(\.success).count
        let failed = results.count - succeeded
        store.showToast(failed == 0 ? "已转换 \(succeeded) 条" : "成功 \(succeeded) 条，失败 \(failed) 条（每条已单独报告）")
        checked.removeAll()
    }
}
