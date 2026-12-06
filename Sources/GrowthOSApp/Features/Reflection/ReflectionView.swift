import SwiftUI
import GrowthOSCore

enum ReflectionSection: String, CaseIterable {
    case notes = "记录"
    case decisions = "决策"
    case principles = "原则"
}

struct ReflectionView: View {
    @EnvironmentObject var store: AppStore
    @State private var section: ReflectionSection = .notes

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("", selection: $section) {
                    ForEach(ReflectionSection.allCases, id: \.self) { section in
                        Text(section.rawValue).tag(section)
                    }
                }
                .pickerStyle(.segmented)
                .tint(Theme.accent)
                .frame(width: 280)
                Spacer()
                Text("Write to think. Keep evidence.")
                    .font(Theme.tiny)
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, 9)
            .background(Theme.surface)
            DividerLine()
            switch section {
            case .notes: NotesWorkspace()
            case .decisions: DecisionSection()
            case .principles: PrincipleSection()
            }
        }
        .navigationTitle("Reflection")
    }
}

// MARK: - Notes workspace

enum NoteFilter: String, CaseIterable {
    case all = "全部"
    case journal = "日志"
    case reviews = "复盘"
    case thinking = "思考"
    case reading = "阅读"
    case articles = "文章"

    func matches(_ kind: NoteKind) -> Bool {
        switch self {
        case .all: return true
        case .journal: return kind == .dailyJournal || kind == .dailyReflection
        case .reviews: return kind.isReview
        case .thinking: return kind == .thinkingNote || kind == .freeform
        case .reading: return kind == .readingNote
        case .articles: return kind == .article
        }
    }
}

enum SaveState: Equatable {
    case idle
    case dirty
    case saving
    case saved(Date)
    case failed(String)
    case conflict

    var label: String {
        switch self {
        case .idle: return "已保存"
        case .dirty: return "未保存"
        case .saving: return "保存中…"
        case .saved(let date): return "已保存 \(DateUtils.format(date, format: "HH:mm:ss"))"
        case .failed: return "保存失败，草稿保留在内存"
        case .conflict: return "版本冲突"
        }
    }

    var color: Color {
        switch self {
        case .idle, .saved: return Theme.success
        case .dirty, .saving: return Theme.secondaryText
        case .failed, .conflict: return Theme.error
        }
    }
}

struct NotesWorkspace: View {
    @EnvironmentObject var store: AppStore
    @State private var filter: NoteFilter = .all
    @State private var query = ""
    @State private var selectedID: String?
    @State private var draft = ""
    @State private var titleDraft = ""
    @State private var loadedBody = ""
    @State private var loadedTitle = ""
    @State private var version = 1
    @State private var saveState: SaveState = .idle
    @State private var pendingSave: Task<Void, Never>?
    @State private var showVersions = false
    @State private var preview = false
    @State private var showAI = false
    @State private var immersive = false
    @State private var versions: [NoteVersion] = []
    @State private var aiSuggestion: AISuggestionRecord?
    @State private var aiError: String?
    @State private var aiBusy = false
    @State private var showOrganize = false

    private var filteredNotes: [Note] {
        store.notes.filter { filter.matches($0.kind) }.filter {
            query.isEmpty || $0.displayTitle.localizedCaseInsensitiveContains(query) || $0.bodyMD.localizedCaseInsensitiveContains(query)
        }
    }

    private var currentNote: Note? { selectedID.flatMap { store.note(id: $0) } }
    private var linkedBook: Book? { currentNote.flatMap { store.linkedBook(for: $0) } }

    var body: some View {
        HStack(spacing: 0) {
            if !immersive {
                listPane.frame(width: 240)
                DividerLine().frame(width: 1)
            }
            editorPane.frame(maxWidth: .infinity, maxHeight: .infinity)
            if showAI && !immersive {
                DividerLine().frame(width: 1)
                aiPanel.frame(width: 300)
            }
        }
        .onAppear {
            if selectedID == nil {
                if let requested = store.selectedNoteID, store.note(id: requested) != nil {
                    load(requested)
                } else if let first = store.notes.first {
                    load(first.id)
                }
            }
        }
        .onChange(of: store.selectedNoteID) { _, newValue in
            if let newValue, newValue != selectedID { load(newValue) }
        }
        .onChange(of: store.revision) { _, _ in
            guard let note = currentNote else { return }
            if note.version != version && saveState != .saving && draft == loadedBody {
                load(note.id)
            }
        }
        .onDisappear { saveNow() }
        .sheet(isPresented: $showOrganize) {
            if let note = currentNote {
                OrganizeNoteSheet(noteID: note.id, noteTitle: titleDraft, text: draft,
                                  bookTitle: linkedBook?.title, author: linkedBook?.authorLine) { newBody in
                    applyOrganized(newBody)
                }
                .environmentObject(store)
            }
        }
        .sheet(isPresented: $showVersions) {
            VersionsSheet(noteID: selectedID ?? "", versions: versions) { versionID in
                store.perform({ app in try app.reflection.restoreVersion(noteID: selectedID ?? "", versionID: versionID) }, toast: "已恢复为新版本")
                if let id = selectedID { load(id) }
            }
            .environmentObject(store)
        }
    }

    // MARK: List

    private var listPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
                TextField("搜索记录", text: $query).textFieldStyle(.plain).font(Theme.small)
                Menu {
                    ForEach(NoteFilter.allCases, id: \.self) { filter in
                        Button(filter.rawValue) { self.filter = filter }
                    }
                } label: {
                    Text(filter.rawValue).font(Theme.tiny)
                }
                .menuStyle(.borderlessButton)
                .frame(width: 52)
            }
            .padding(8)

            HStack(spacing: 6) {
                Button { create(.freeform) } label: {
                    Label("新记录", systemImage: "plus")
                        .font(Theme.tiny)
                }
                .buttonStyle(SecondaryButtonStyle())
                Menu {
                    Button("今日复盘") { createJournal(.dailyReflection) }
                    Button("本周复盘") { createJournal(.weeklyReview) }
                    Button("本月复盘") { createJournal(.monthlyReview) }
                    Button("本季复盘") { createJournal(.quarterlyReview) }
                    Button("年度复盘") { createJournal(.annualReview) }
                } label: {
                    Label("复盘", systemImage: "calendar.badge.clock").font(Theme.tiny)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 6)

            DividerLine()
            if filteredNotes.isEmpty {
                Text("没有记录")
                    .font(Theme.small)
                    .foregroundStyle(Theme.tertiaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(filteredNotes) { note in
                            noteRow(note)
                        }
                    }
                    .padding(6)
                }
            }
        }
        .background(Theme.canvas)
    }

    private func noteRow(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(note.kind.label).font(.system(size: 10)).foregroundStyle(Theme.accent)
                Spacer()
                Text(DateUtils.format(note.updatedAt, format: "M-d")).font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
            }
            Text(note.displayTitle)
                .font(Theme.small)
                .lineLimit(2)
                .foregroundStyle(Theme.primaryText)
            if !note.bodyMD.isEmpty {
                Text(note.bodyMD.replacingOccurrences(of: "\n", with: " "))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
            }
        }
        .padding(7)
        .background(selectedID == note.id ? Theme.selection : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture { load(note.id) }
    }

    // MARK: Editor

    private var editorPane: some View {
        Group {
            if currentNote == nil {
                EmptyStateView(title: "选择或创建一条记录",
                               message: "日记、复盘、阅读笔记与文章都在这里，模板可留空。",
                               actionTitle: "新建记录") { create(.freeform) }
            } else {
                VStack(spacing: 0) {
                    editorToolbar
                    DividerLine()
                    if let state = conflictBanner {
                        state
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                            TextField("标题", text: $titleDraft)
                                .textFieldStyle(.plain)
                                .font(.system(size: 32, weight: .regular, design: .serif))
                                .onChange(of: titleDraft) { _, _ in scheduleSave() }
                            HStack(spacing: 10) {
                                Text(currentNote?.kind.label ?? "")
                                Text("v\(version)")
                                Text("\(wordCount) 字")
                                Text(saveState.label).foregroundStyle(saveState.color)
                                Spacer()
                            }
                            .font(Theme.caption)
                            .foregroundStyle(Theme.tertiaryText)
                            DividerLine()
                            if preview {
                                MarkdownPreview(markdown: draft)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                TextEditor(text: $draft)
                                    .font(.system(size: 17.5))
                                    .lineSpacing(9)
                                    .scrollContentBackground(.hidden)
                                    .frame(minHeight: 460)
                                    .onChange(of: draft) { _, _ in scheduleSave() }
                            }
                        }
                        .padding(.horizontal, 40)
                        .padding(.vertical, 28)
                        .frame(maxWidth: 780)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .background(Theme.canvas)
    }

    private var editorToolbar: some View {
        HStack(spacing: 8) {
            if let note = currentNote {
                Text(note.kind.label).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            Button {
                immersive.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: immersive ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    Text("专注")
                }
                .font(Theme.caption)
            }
            .buttonStyle(.plain)
            .help("沉浸写作")

            Button {
                preview.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: preview ? "pencil" : "eye")
                    Text(preview ? "编辑" : "预览")
                }
                .font(Theme.caption)
            }
            .buttonStyle(.plain)
            .help(preview ? "编辑 Markdown" : "预览")

            Button {
                showOrganize = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "wand.and.stars")
                    Text("整理")
                }
                .font(Theme.caption)
            }
            .buttonStyle(.plain)
            .help("AI 整理为 Markdown（DeepSeek）")

            Button {
                saveNow()
                versions = store.services?.reflection.versions(noteID: selectedID ?? "") ?? []
                showVersions = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "clock.arrow.circlepath")
                    Text("版本")
                }
                .font(Theme.caption)
            }
            .buttonStyle(.plain)
            .help("历史版本")

            Button {
                saveNow()
                if let id = selectedID {
                    store.perform({ app in _ = try app.reflection.snapshot(noteID: id, reason: "manual") }, toast: "已保存版本快照")
                }
            } label: {
                Image(systemName: "camera")
            }
            .buttonStyle(.plain)
            .help("保存版本快照")

            Button {
                showAI.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                    Text("审阅")
                }
                .font(Theme.caption)
                .foregroundStyle(showAI ? Theme.accent : Theme.secondaryText)
            }
            .buttonStyle(.plain)
            .help("AI 审阅（可选）")

            Menu {
                Button("发布为文章") { publish(true) }
                Button("设为草稿") { publish(false) }
                Divider()
                Button("保存快照") { store.perform { app in if let id = selectedID { _ = try app.reflection.snapshot(noteID: id, reason: "manual") } } }
                Button("同步到 Obsidian") {
                    guard let id = selectedID else { return }
                    store.syncNoteToObsidian(id, silent: false)
                    store.showToast(store.obsidianEnabled ? "已同步到 Obsidian" : "请先在设置中选择 Obsidian Vault")
                }
                Button("删除（可恢复）") {
                    if let id = selectedID {
                        store.perform({ app in try app.reflection.softDelete(id) }, toast: "已删除，可恢复")
                        selectedID = nil
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, 7)
        .background(Theme.surface)
    }

    private var conflictBanner: AnyView? {
        guard saveState == .conflict else { return nil }
        return AnyView(
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.error)
                Text("这条记录在别处被修改了。你的内存草稿仍然保留。")
                    .font(Theme.small)
                Spacer()
                Button("重新载入") {
                    if let id = selectedID { load(id) }
                }
                .buttonStyle(SecondaryButtonStyle())
                Button("另存为新记录") {
                    let created = store.performValue { app in
                        try app.reflection.createNote(kind: currentNote?.kind ?? .freeform, title: titleDraft, body: draft)
                    }
                    if let created {
                        load(created.id)
                    }
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .padding(10)
            .background(Theme.error.opacity(0.08))
        )
    }

    private var wordCount: Int {
        draft.filter { !$0.isWhitespace && !$0.isNewline }.count
    }

    // MARK: Loading & saving

    private func load(_ id: String) {
        saveNow()
        guard let note = store.note(id: id) else { return }
        selectedID = id
        draft = note.bodyMD
        titleDraft = note.title
        loadedBody = note.bodyMD
        loadedTitle = note.title
        version = note.version
        saveState = .idle
        store.selectedNoteID = id
        aiSuggestion = nil
        aiError = nil
    }

    private func scheduleSave() {
        guard currentNote != nil else { return }
        if draft == loadedBody && titleDraft == loadedTitle {
            saveState = .idle
            return
        }
        saveState = .dirty
        pendingSave?.cancel()
        pendingSave = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    private func saveNow() {
        pendingSave?.cancel()
        guard let id = selectedID, currentNote != nil else { return }
        guard draft != loadedBody || titleDraft != loadedTitle else {
            if saveState == .dirty { saveState = .idle }
            return
        }
        let body = draft
        let newTitle = titleDraft
        saveState = .saving
        do {
            let newVersion = try store.s.reflection.saveDraft(noteID: id, expectedVersion: version, body: body, title: newTitle)
            version = newVersion
            loadedBody = body
            loadedTitle = newTitle
            saveState = .saved(Date())
            store.refresh()
            store.syncNoteToObsidian(id, silent: true)
        } catch DomainError.conflict {
            saveState = .conflict
        } catch {
            saveState = .failed((error as? LocalizedError)?.errorDescription ?? "\(error)")
        }
    }

    private func applyOrganized(_ newBody: String) {
        guard let id = selectedID else { return }
        do {
            _ = try store.s.reflection.snapshot(noteID: id, reason: "beforeAIOrganize")
            let newVersion = try store.s.reflection.saveDraft(noteID: id, expectedVersion: version, body: newBody, title: titleDraft)
            version = newVersion
            draft = newBody
            loadedBody = newBody
            saveState = .saved(Date())
            store.refresh()
            store.syncNoteToObsidian(id, silent: false)
            store.showToast("已应用整理稿，原版本已快照")
        } catch {
            store.report(error)
        }
    }

    private func publish(_ published: Bool) {
        saveNow()
        guard let id = selectedID else { return }
        store.perform({ app in try app.reflection.setPublished(id, published: published) },
                      toast: published ? "已标记为发布作品" : "已设为草稿")
    }

    // MARK: Create

    private func create(_ kind: NoteKind) {
        saveNow()
        let created = store.performValue { app in
            try app.reflection.createNote(kind: kind, body: ReflectionTemplate.prompt(for: kind))
        }
        if let created {
            load(created.id)
        }
    }

    private func createJournal(_ kind: NoteKind) {
        saveNow()
        let cal = Calendar.current
        let dateString: String
        switch kind {
        case .weeklyReview:
            dateString = DateUtils.localDateString(DateUtils.weekInterval(containing: Date(), zone: .current).start, zone: .current)
        case .monthlyReview:
            dateString = DateUtils.localDateString(DateUtils.monthInterval(containing: Date(), zone: .current).start, zone: .current)
        case .quarterlyReview:
            dateString = DateUtils.localDateString(DateUtils.quarterInterval(containing: Date(), zone: .current).start, zone: .current)
        case .annualReview:
            dateString = "\(cal.component(.year, from: Date()))-01-01"
        default:
            dateString = DateUtils.localDateString(Date(), zone: .current)
        }
        let note = store.performValue { app in
            try app.reflection.journalEntry(kind: kind, localDate: dateString)
        }
        if let note { load(note.id) }
    }

    // MARK: AI panel

    private var aiPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("AI 审阅").font(Theme.section)
                Spacer()
                Button {
                    showAI = false
                } label: {
                    Image(systemName: "xmark").font(.system(size: 10))
                }
                .buttonStyle(.plain)
            }

            if !(store.services?.ai.isEnabled ?? false) {
                VStack(alignment: .leading, spacing: 8) {
                    Button("启用本地规则审阅") {
                        store.perform { app in
                            try app.settings.setBool("ai_enabled", true)
                            try app.ai.grantConsent(purpose: "写作审阅", scope: ["note": [selectedID ?? ""]])
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            } else if !(store.services?.ai.hasConsent ?? false) {
                Button("确认授权范围并审阅") {
                    store.perform { app in
                        try app.ai.grantConsent(purpose: "写作审阅", scope: ["note": [selectedID ?? ""]])
                    }
                }
                .buttonStyle(SecondaryButtonStyle())
            } else {
                Button {
                    runAI()
                } label: {
                    Label(aiBusy ? "审阅中…" : "审阅当前记录", systemImage: "text.magnifyingglass")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(aiBusy || draft.isEmpty)
            }

            if let aiError {
                Text(aiError).font(Theme.tiny).foregroundStyle(Theme.error)
            }

            if let suggestion = aiSuggestion {
                ScrollView {
                    MarkdownPreview(markdown: suggestion.content)
                        .padding(10)
                        .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 8))
                }
                HStack {
                    Button("采纳建议") {
                        saveNow()
                        if let id = selectedID {
                            _ = store.performValue { app in try app.reflection.snapshot(noteID: id, reason: "beforeAI") }
                        }
                        store.perform { app in try app.ai.accept(suggestion.id) }
                        store.showToast("建议已采纳为参考（未修改正文）")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button("忽略") {
                        store.perform { app in try app.ai.reject(suggestion.id) }
                        aiSuggestion = nil
                    }
                    .buttonStyle(.plain)
                    .font(Theme.tiny)
                    .foregroundStyle(Theme.secondaryText)
                    Spacer()
                }
                Text("供应商：本地规则 · 未联网 · 引用原始对象 ID")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.tertiaryText)
            }

            Spacer()
        }
        .padding(Theme.Spacing.md)
        .background(Theme.surface)
    }

    private func runAI() {
        guard let services = store.services else { return }
        aiBusy = true
        aiError = nil
        do {
            aiSuggestion = try services.ai.preview(task: .writingReview, input: draft,
                                                   objectRefs: ["note": [selectedID ?? ""]])
        } catch {
            aiError = (error as? LocalizedError)?.errorDescription ?? "\(error)"
        }
        aiBusy = false
    }
}

// MARK: - Markdown preview

struct MarkdownPreview: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(markdown.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                lineView(line)
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func lineView(_ line: String) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("### ") {
            Text(trimmed.dropFirst(4)).font(.system(size: 14, weight: .semibold)).padding(.top, 4)
        } else if trimmed.hasPrefix("## ") {
            Text(trimmed.dropFirst(3)).font(.system(size: 17, weight: .semibold, design: .serif)).padding(.top, 8)
        } else if trimmed.hasPrefix("# ") {
            Text(trimmed.dropFirst(2)).font(.system(size: 21, weight: .semibold, design: .serif)).padding(.top, 8)
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .top, spacing: 6) {
                Text("•").foregroundStyle(Theme.accent)
                MarkdownText(markdown: String(trimmed.dropFirst(2)))
            }
        } else if trimmed.hasPrefix("> ") {
            HStack(spacing: 8) {
                Rectangle().fill(Theme.accent.opacity(0.4)).frame(width: 2)
                MarkdownText(markdown: String(trimmed.dropFirst(2))).foregroundStyle(Theme.secondaryText)
            }
        } else if trimmed.isEmpty {
            Color.clear.frame(height: 4)
        } else {
            MarkdownText(markdown: line)
        }
    }
}

// MARK: - Versions

struct VersionsSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let noteID: String
    let versions: [NoteVersion]
    var restore: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            SheetHeader(title: "历史版本", subtitle: "恢复会创建一个新版本，不覆盖已有历史。")
            if versions.isEmpty {
                Text("还没有版本快照。点击相机按钮保存当前版本。")
                    .font(Theme.small).foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(versions, id: \.id) { version in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("v\(version.version) · \(version.reason)")
                                        .font(Theme.small)
                                    Text(DateUtils.format(version.savedAt, format: "yyyy-MM-dd HH:mm:ss"))
                                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                                }
                                Spacer()
                                Button("恢复") {
                                    restore(version.id)
                                    dismiss()
                                }
                                .buttonStyle(SecondaryButtonStyle())
                            }
                            .padding(8)
                            .background(Theme.surfaceAlt.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 560, height: 460)
    }
}
