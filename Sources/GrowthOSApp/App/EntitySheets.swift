import SwiftUI
import AppKit
import UniformTypeIdentifiers
import GrowthOSCore

struct NewTaskSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var prefill: String = ""
    var initialGoalID: String? = nil

    @State private var title: String
    @State private var hasDue = false
    @State private var due = Date()
    @State private var priority = 0
    @State private var estimate = 0
    @State private var goalID: String?

    init(prefill: String = "", initialGoalID: String? = nil) {
        self.prefill = prefill
        self.initialGoalID = initialGoalID
        _title = State(initialValue: prefill)
        _goalID = State(initialValue: initialGoalID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "新建任务", subtitle: "任务待完成后可安排到日历。")

            TextField("任务标题", text: $title)
                .font(.system(size: 15))
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)

            HStack(spacing: Theme.Spacing.md) {
                Toggle("设置到期日", isOn: $hasDue)
                if hasDue {
                    DatePicker("", selection: $due, displayedComponents: .date)
                        .labelsHidden()
                }
            }

            HStack(spacing: Theme.Spacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "优先级")
                    Picker("", selection: $priority) {
                        Text("普通").tag(0)
                        Text("重要").tag(1)
                        Text("最高").tag(2)
                    }
                    .labelsHidden()
                    .frame(width: 110)
                }
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "预计时长")
                    HStack {
                        Stepper("\(estimate == 0 ? "未设置" : "\(estimate) 分钟")", value: $estimate, in: 0...480, step: 15)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                FieldLabel(text: "关联目标")
                Picker("", selection: $goalID) {
                    Text("无").tag(String?.none)
                    ForEach(store.goals) { goal in
                        Text(goal.title).tag(String?.some(goal.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 320)
            }

            Spacer()

            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("创建任务", action: save)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 540, height: 440)
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let dueString = hasDue ? LocalDate(date: due, zone: .current).value : nil
        let estimateValue = estimate > 0 ? estimate : nil
        store.perform({ app in
            _ = try app.tasks.create(title: trimmed, dueLocalDate: dueString, priority: priority,
                                     estimateMinutes: estimateValue, goalID: goalID)
        }, toast: "任务已创建")
        store.sheet = nil
        dismiss()
    }
}

struct NewEventSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var initialStart: Date?

    @State private var title = ""
    @State private var allDay = false
    @State private var start: Date
    @State private var end: Date
    @State private var recurrence = "none"
    @State private var endMode = "never"
    @State private var count = 10
    @State private var until = Date().addingTimeInterval(90 * 86400)
    @State private var reminder = 0
    @State private var category: EventCategory = .other
    @State private var categoryEdited = false
    @State private var showAIConsent = false
    @State private var aiBusy = false

    init(initialStart: Date? = nil) {
        self.initialStart = initialStart
        let base = initialStart ?? Date().addingTimeInterval(3600)
        let rounded = Calendar.current.date(bySetting: .minute, value: 0, of: base) ?? base
        _start = State(initialValue: rounded)
        _end = State(initialValue: rounded.addingTimeInterval(3600))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "新建日程", subtitle: "事件占用时间，与实际行为分开。")

            TextField("日程标题", text: $title)
                .font(.system(size: 15))
                .textFieldStyle(.roundedBorder)
                .onChange(of: title) { _, newValue in
                    if !categoryEdited { category = EventCategory.infer(newValue) }
                }

            HStack(spacing: 10) {
                FieldLabel(text: "分类")
                Circle().fill(category.color).frame(width: 7, height: 7)
                Picker("", selection: Binding(
                    get: { category },
                    set: { category = $0; categoryEdited = true }
                )) {
                    ForEach(EventCategory.allCases, id: \.self) { item in
                        Text(item.label).tag(item)
                    }
                }
                .labelsHidden()
                .frame(width: 100)
                if !categoryEdited {
                    Text("自动")
                        .font(Theme.caption)
                        .foregroundStyle(Theme.tertiaryText)
                }
                Button("智能识别") {
                    category = EventCategory.infer(title)
                    categoryEdited = false
                }
                .font(Theme.caption)
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
                if store.aiProvider == "deepseek", store.deepSeekConfig() != nil {
                    Button(aiBusy ? "识别中…" : "AI 分类") {
                        showAIConsent = true
                    }
                    .font(Theme.caption)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
                    .disabled(aiBusy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Spacer()
            }

            Toggle("全天事件", isOn: $allDay)

            if allDay {
                DatePicker("开始日期", selection: $start, displayedComponents: .date)
                DatePicker("结束日期（含）", selection: $end, displayedComponents: .date)
            } else {
                HStack(spacing: 12) {
                    DatePicker("开始日期", selection: $start, displayedComponents: .date)
                    TimeStepper(date: $start)
                }
                HStack(spacing: 12) {
                    DatePicker("结束日期", selection: $end, displayedComponents: .date)
                    TimeStepper(date: $end)
                }
                if end <= start {
                    Text("结束时间必须晚于开始时间").font(Theme.tiny).foregroundStyle(Theme.error)
                }
            }

            HStack(spacing: Theme.Spacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "重复")
                    Picker("", selection: $recurrence) {
                        Text("不重复").tag("none")
                        Text("每天").tag("daily")
                        Text("每周").tag("weekly")
                        Text("每月").tag("monthly")
                        Text("每年").tag("yearly")
                    }
                    .labelsHidden()
                    .frame(width: 120)
                }
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "提醒")
                    Picker("", selection: $reminder) {
                        Text("无").tag(0)
                        Text("提前 5 分钟").tag(5)
                        Text("提前 15 分钟").tag(15)
                        Text("提前 30 分钟").tag(30)
                        Text("提前 1 小时").tag(60)
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }
            }

            if recurrence != "none" {
                HStack(spacing: Theme.Spacing.md) {
                    Picker("", selection: $endMode) {
                        Text("永不结束").tag("never")
                        Text("重复 N 次").tag("count")
                        Text("截止日期").tag("until")
                    }
                    .labelsHidden()
                    .frame(width: 140)
                    if endMode == "count" {
                        Stepper("\(count) 次", value: $count, in: 1...365)
                    }
                    if endMode == "until" {
                        DatePicker("", selection: $until, displayedComponents: .date)
                            .labelsHidden()
                    }
                }
            }

            Text(allDay ? "全天事件按当地日期区间保存，不使用 UTC 24 小时。" : "重复事件按墙钟时间展开；跨 DST 不漂移。")
                .font(Theme.tiny)
                .foregroundStyle(Theme.tertiaryText)

            Spacer()

            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("创建日程", action: save)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (!allDay && end <= start))
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 580, height: 590)
        .confirmationDialog("发送日程标题到 DeepSeek 进行分类？", isPresented: $showAIConsent) {
            Button("发送并识别") { classifyWithAI() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只发送标题，不发送备注。")
        }
    }

    private func classifyWithAI() {
        guard let config = store.deepSeekConfig() else { return }
        let titleToClassify = title
        aiBusy = true
        Task { @MainActor in
            defer { aiBusy = false }
            do {
                let raw = try await DeepSeekClient(config: config).complete(
                    system: "你是日程分类器。只输出一个 JSON 对象，例如 {\"category\":\"work\"}。category 只能是 work, study, health, personal, social, errand, other。",
                    user: "标题：\(titleToClassify)",
                    temperature: 0,
                    maxTokens: 40
                )
                guard let start = raw.firstIndex(of: "{"), let end = raw.lastIndex(of: "}") else {
                    throw DomainError.validation("AI 返回格式无法识别")
                }
                let json = String(raw[start...end])
                guard let data = json.data(using: .utf8),
                      let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let value = obj["category"] as? String,
                      let parsed = EventCategory(rawValue: value) else {
                    throw DomainError.validation("AI 返回的分类无效")
                }
                category = parsed
                categoryEdited = true
                store.showToast("已识别为「\(parsed.label)」")
            } catch {
                store.report(error)
            }
        }
    }

    private func rule() -> String? {
        guard recurrence != "none" else { return nil }
        _ = TimeZone.current
        let weekday = Calendar.current.component(.weekday, from: start)
        let symbols = [1: "SU", 2: "MO", 3: "TU", 4: "WE", 5: "TH", 6: "FR", 7: "SA"]
        var parts = ["FREQ=\(recurrence.uppercased())"]
        if recurrence == "weekly", let symbol = symbols[weekday] {
            parts.append("BYDAY=\(symbol)")
        }
        if recurrence == "monthly" {
            parts.append("BYMONTHDAY=\(Calendar.current.component(.day, from: start))")
        }
        if endMode == "count" {
            parts.append("COUNT=\(count)")
        }
        if endMode == "until" {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = DateUtils.utc
            f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            let endOfDay = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: until) ?? until
            parts.append("UNTIL=\(f.string(from: endOfDay))")
        }
        return parts.joined(separator: ";")
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var startAt = start
        var endAt = end
        if allDay {
            startAt = Calendar.current.startOfDay(for: start)
            endAt = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: end)) ?? end
        }
        let rule = rule()
        let resolvedCategory = categoryEdited ? category : EventCategory.infer(trimmed)
        store.perform({ app in
            _ = try app.calendar.createEvent(title: trimmed, start: startAt, end: endAt, allDay: allDay,
                                             zoneID: TimeZone.current.identifier, recurrenceRule: rule,
                                             reminderMinutes: reminder == 0 ? nil : reminder,
                                             category: resolvedCategory.rawValue)
        }, toast: "日程已创建")
        store.sheet = nil
        dismiss()
    }
}

struct NewNoteSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let kind: NoteKind

    @State private var title = ""
    @State private var selectedKind: NoteKind
    @State private var withTemplate = true

    private static let allowed: [NoteKind] = [.freeform, .thinkingNote, .readingNote, .article, .dailyReflection]

    init(kind: NoteKind) {
        self.kind = kind
        _selectedKind = State(initialValue: Self.allowed.contains(kind) ? kind : .freeform)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "新建笔记", subtitle: "Markdown 正文；打开后自动保存，关闭前立即落盘。")

            TextField("标题（可留空）", text: $title)
                .font(.system(size: 15))
                .textFieldStyle(.roundedBorder)

            Picker("类型", selection: $selectedKind) {
                ForEach(Self.allowed, id: \.self) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .frame(width: 260)
            .onChange(of: selectedKind) { _, _ in
                withTemplate = !ReflectionTemplate.prompt(for: selectedKind).isEmpty
            }

            Toggle("使用模板引导", isOn: $withTemplate)
                .disabled(ReflectionTemplate.prompt(for: selectedKind).isEmpty)

            Spacer()

            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("创建并开始写", action: create)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 540, height: 340)
    }

    private func create() {
        let body = withTemplate ? ReflectionTemplate.prompt(for: selectedKind) : ""
        let created = store.performValue { app in
            try app.reflection.createNote(kind: selectedKind, title: title, body: body)
        }
        if let created {
            store.route = .reflection
            store.selectedNoteID = created.id
            store.sheet = nil
            dismiss()
        }
    }
}

struct NewBookSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var authors = ""
    @State private var isbn = ""
    @State private var pages = ""
    @State private var status: BookStatus = .want
    @State private var reason = ""
    @State private var sourceNote = ""
    @State private var coverData: Data?
    @State private var coverPreview: NSImage?
    @State private var coverMime = "image/jpeg"
    @State private var duplicate: LibraryService.DuplicateMatch?
    @State private var lookupResults: [BookLookupResult] = []
    @State private var lookupBusy = false
    @State private var lookupError: String?

    private var isbnValid: Bool? {
        let trimmed = isbn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return ISBN.isValid(trimmed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "添加书籍", subtitle: "书籍只保存元数据与笔记，不默认存全文。无网络时可手填。")

            Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.md, verticalSpacing: Theme.Spacing.sm) {
                GridRow {
                    FieldLabel(text: "书名")
                    HStack(spacing: 8) {
                        TextField("必填", text: $title).textFieldStyle(.roundedBorder)
                        Button {
                            Task { await lookupBook() }
                        } label: {
                            if lookupBusy {
                                ProgressView().controlSize(.small)
                            } else {
                                Label("智能匹配", systemImage: "sparkle.magnifyingglass")
                            }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(lookupBusy || (title.trimmingCharacters(in: .whitespaces).isEmpty && ISBN.normalize(isbn) == nil))
                    }
                }
                GridRow {
                    FieldLabel(text: "作者")
                    TextField("多人用逗号分隔", text: $authors).textFieldStyle(.roundedBorder)
                }
                GridRow {
                    FieldLabel(text: "ISBN-13")
                    HStack {
                        TextField("可含连字符", text: $isbn).textFieldStyle(.roundedBorder)
                        if let isbnValid {
                            Image(systemName: isbnValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(isbnValid ? Theme.success : Theme.error)
                        }
                    }
                }
                GridRow {
                    FieldLabel(text: "封面")
                    HStack(spacing: 10) {
                        BookCoverView(title: title.isEmpty ? "封面" : title, width: 34, height: 48, image: coverPreview)
                        Button("选择图片…") { chooseCover() }
                            .buttonStyle(SecondaryButtonStyle())
                        if coverData != nil {
                            Button("移除") {
                                coverData = nil
                                coverPreview = nil
                            }
                            .buttonStyle(.plain)
                            .font(Theme.tiny)
                            .foregroundStyle(Theme.secondaryText)
                        }
                        Text("PNG / JPEG，本地保存")
                            .font(Theme.tiny)
                            .foregroundStyle(Theme.tertiaryText)
                    }
                }
                GridRow {
                    FieldLabel(text: "总页数")
                    TextField("可留空；页数未知时只记录时间", text: $pages).textFieldStyle(.roundedBorder)
                }
                GridRow {
                    FieldLabel(text: "状态")
                    Picker("", selection: $status) {
                        ForEach(BookStatus.allCases, id: \.self) { status in
                            Text(status.label).tag(status)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 140)
                }
                GridRow {
                    FieldLabel(text: "为什么读")
                    TextField("阅读目的（选填）", text: $reason).textFieldStyle(.roundedBorder)
                }
                GridRow {
                    FieldLabel(text: "推荐出处")
                    TextField("无来源可写「自己发现」，不要伪填", text: $sourceNote).textFieldStyle(.roundedBorder)
                }
            }

            if let lookupError {
                Text(lookupError)
                    .font(Theme.caption)
                    .foregroundStyle(Theme.warning)
            }
            if !lookupResults.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("匹配结果").font(Theme.caption).foregroundStyle(Theme.secondaryText)
                        Spacer()
                        Text("Open Library · 只发送书名/ISBN").font(Theme.caption).foregroundStyle(Theme.tertiaryText)
                    }
                    ForEach(lookupResults.prefix(3)) { result in
                        Button {
                            apply(result)
                        } label: {
                            HStack(spacing: 10) {
                                AsyncImage(url: result.coverURL) { phase in
                                    if let image = phase.image {
                                        image.resizable().scaledToFill()
                                    } else {
                                        RoundedRectangle(cornerRadius: 2).fill(Theme.surfaceAlt)
                                    }
                                }
                                .frame(width: 30, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.title).font(Theme.body).lineLimit(1)
                                    Text(result.authors.joined(separator: " / ")).font(Theme.caption).foregroundStyle(Theme.secondaryText).lineLimit(1)
                                    Text([result.year.map(String.init), result.publisher].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(Theme.caption).foregroundStyle(Theme.tertiaryText).lineLimit(1)
                                }
                                Spacer()
                                Text("使用").font(Theme.caption).foregroundStyle(Theme.accent)
                            }
                            .padding(6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .background(Theme.surfaceAlt.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
            }

            if let duplicate {
                VStack(alignment: .leading, spacing: 8) {
                    Text("发现重复：\(duplicate.reason) · 《\(duplicate.title)》")
                        .font(Theme.small)
                        .foregroundStyle(Theme.warning)
                    HStack {
                        Button("合并到已有书籍") { add(decision: .merge) }
                            .buttonStyle(PrimaryButtonStyle())
                        if duplicate.reason != "相同 ISBN" {
                            Button("仍然新增") { add(decision: .createAnyway) }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                        Button("返回修改") { self.duplicate = nil }
                            .buttonStyle(.plain)
                            .font(Theme.small)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                .padding(10)
                .background(Theme.warning.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.Radius.small))
            }

            Spacer()

            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("添加书籍") { attemptAdd() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isbnValid == false)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 640, height: 700)
    }

    private func lookupBook() async {
        lookupBusy = true
        lookupError = nil
        defer { lookupBusy = false }
        let service = BookLookupService()
        do {
            var results: [BookLookupResult] = []
            let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedTitle.isEmpty {
                results = try await service.search(title: trimmedTitle)
            }
            if results.isEmpty, let digits = ISBN.normalize(isbn), ISBN.isValid(digits) {
                if let single = try await service.lookup(isbn: digits) { results = [single] }
            }
            lookupResults = results
            if results.isEmpty {
                lookupError = "没有找到匹配；中文书的公开元数据有限，可填写 ISBN 再试，或继续手动填写。"
            }
        } catch {
            lookupError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func apply(_ result: BookLookupResult) {
        title = result.title
        if !result.authors.isEmpty { authors = result.authors.joined(separator: ", ") }
        if let isbn13 = result.isbn13 { isbn = isbn13 }
        if let pages = result.pages { self.pages = String(pages) }
        lookupResults = []
        lookupError = nil
        guard let coverURL = result.coverURL else { return }
        Task { @MainActor in
            if let (data, _) = try? await URLSession.shared.data(from: coverURL) {
                coverData = data
                coverPreview = NSImage(data: data)
                coverMime = "image/jpeg"
            }
        }
    }

    private func candidate() -> BookCandidate {
        let authorList = authors.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return BookCandidate(
            title: title,
            isbn: isbn.trimmingCharacters(in: .whitespaces).isEmpty ? nil : isbn,
            authors: authorList,
            readingReason: reason,
            sourceNote: sourceNote,
            status: status,
            totalUnits: Double(pages.trimmingCharacters(in: .whitespaces)),
            progressUnit: .page
        )
    }

    private func attemptAdd() {
        guard let services = store.services else { return }
        if let match = services.library.findDuplicate(candidate()) {
            duplicate = match
            return
        }
        add(decision: .createAnyway)
    }

    private func chooseCover() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "选择封面"
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        coverData = data
        coverMime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "image/jpeg"
        coverPreview = NSImage(data: data)
    }

    private func add(decision: DuplicateDecision) {
        let book = store.performValue { app -> Book in
            let created = try app.library.add(candidate(), duplicateDecision: decision)
            if let coverData {
                let record = try app.attachments.save(data: coverData, mime: coverMime)
                try app.library.setCover(created.id, attachmentID: record.id)
                store.invalidateCoverCache()
                return try app.library.book(created.id)
            }
            return created
        }
        if let book {
            store.route = .library
            store.selectedBookID = book.id
            store.sheet = nil
            dismiss()
        }
    }
}
