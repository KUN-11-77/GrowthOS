import SwiftUI
import UniformTypeIdentifiers
import GrowthOSCore

struct TodayView: View {
    @EnvironmentObject var store: AppStore
    @State private var readingBook: Book?
    @State private var showCompleted = false
    @State private var hoveredFocus: String?

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    Hairline().padding(.top, 20)
                    if geo.size.width > 980 {
                        HStack(alignment: .top, spacing: 48) {
                            VStack(alignment: .leading, spacing: 44) {
                                focusSection
                                timelineSection
                                completedSection
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            VStack(alignment: .leading, spacing: 34) {
                                quoteSection
                                readingSection
                                healthSection
                                reflectionSection
                            }
                            .frame(width: 288)
                        }
                        .padding(.top, 30)
                    } else {
                        VStack(alignment: .leading, spacing: 40) {
                            focusSection
                            timelineSection
                            completedSection
                            quoteSection
                            readingSection
                            healthSection
                            reflectionSection
                        }
                        .padding(.top, 28)
                    }
                }
                .padding(.horizontal, 34)
                .padding(.vertical, 26)
                .frame(maxWidth: 1160)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .sheet(item: $readingBook) { book in
            ReadingSessionSheet(book: book).environmentObject(store)
        }
        .navigationTitle("Today")
    }

    // MARK: - Header

    private var header: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 7) {
                        Kicker(text: "今天 · \(TimeZone.current.identifier)")
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(DateUtils.format(now, format: "M月d日"))
                                .font(.system(size: 44, weight: .regular, design: .serif))
                                .foregroundStyle(Theme.primaryText)
                            Text(DateUtils.format(now, format: "EEEE"))
                                .font(.system(size: 19, weight: .regular, design: .serif))
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(DateUtils.format(now, format: "HH:mm"))
                            .font(.system(size: 29, weight: .light, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.primaryText)
                        Text(nextItemLine(now: now))
                            .font(Theme.small)
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    private func nextItemLine(now: Date) -> String {
        let candidates = store.todayEvents.map { (start: $0.start, end: $0.end, title: $0.event.title) }
            + store.todayBlocks.map { (start: $0.startAt, end: $0.endAt, title: $0.taskTitle ?? "任务时间块") }
        guard let next = candidates.filter({ $0.end > now }).min(by: { $0.start < $1.start }) else {
            return "今天没有已安排的时间块"
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        if next.start <= now {
            return "正在进行 · \(next.title) 至 \(formatter.string(from: next.end))"
        }
        return "下一项 · \(formatter.string(from: next.start)) \(next.title)"
    }

    // MARK: - Focus

    private var focusSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Kicker(text: "今日重点")
                Spacer()
                Text("\(store.focusItems.count) / 3")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Theme.tertiaryText)
            }

            if store.focusItems.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("选择今天的三件事")
                        .font(.system(size: 23, weight: .regular, design: .serif))
                        .foregroundStyle(Theme.primaryText)
                    Text("最多三件，按重要程度排序。")
                        .font(Theme.small)
                        .foregroundStyle(Theme.secondaryText)
                    focusMenu
                        .padding(.top, 4)
                }
                .padding(.vertical, 4)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(store.focusItems.enumerated()), id: \.element.id) { index, item in
                        if let task = item.task {
                            focusRow(task: task, index: index)
                                .onDrag { NSItemProvider(object: task.id as NSString) }
                                .onDrop(of: [UTType.plainText],
                                        delegate: FocusDropDelegate(targetTaskID: task.id, date: store.today, store: store))
                        }
                    }
                }
                if store.focusItems.count < 3 && !openCandidates.isEmpty {
                    focusMenu.padding(.top, 8)
                }
            }
        }
    }

    private var openCandidates: [TaskItem] {
        let focusIDs = Set(store.focusItems.map(\.taskID))
        return store.openTasks.filter { !focusIDs.contains($0.id) }.prefix(24).map { $0 }
    }

    private var focusMenu: some View {
        Menu {
            if openCandidates.isEmpty {
                Text("没有可选任务")
            } else {
                ForEach(openCandidates) { task in
                    Button(task.title) {
                        store.perform { app in
                            _ = try app.tasks.addFocus(taskID: task.id, on: store.today)
                        }
                    }
                }
            }
            Divider()
            Button("新建任务…") { store.sheet = .newTask() }
        } label: {
            HStack(spacing: 5) {
                Text("添加重点")
                Image(systemName: "plus").font(.system(size: 9))
            }
            .font(Theme.small)
            .foregroundStyle(Theme.accent)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(store.focusItems.count >= 3)
    }

    private func focusRow(task: TaskItem, index: Int) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Text(String(format: "%02d", index + 1))
                .font(.system(size: 21, weight: .regular, design: .serif))
                .foregroundStyle(Theme.warning.opacity(0.9))
                .frame(width: 26, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.system(size: 16, weight: .regular, design: .serif))
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? Theme.tertiaryText : Theme.primaryText)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    if let due = task.dueLocalDate {
                        Text("到期 \(due)")
                    }
                    if let estimate = task.estimateMinutes {
                        Text("预计 \(estimate) 分钟")
                    }
                    if task.priority == 2 {
                        Text("最高")
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
            }

            Spacer(minLength: 8)

            if hoveredFocus == task.id {
                Button {
                    store.perform { app in try app.tasks.removeFocus(taskID: task.id, on: store.today) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .buttonStyle(.plain)
                .help("移除重点，任务保留")
            }

            EditorialCheckbox(isDone: task.isDone) {
                if task.isDone {
                    store.perform { app in try app.tasks.reopen(task.id) }
                } else {
                    store.perform({ app in try app.tasks.complete(task.id) }, toast: "已完成「\(task.title)」")
                }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 2)
        .contentShape(Rectangle())
        .onHover { hovering in hoveredFocus = hovering ? task.id : nil }
        .overlay(alignment: .bottom) { Hairline(color: Theme.separator.opacity(0.55)) }
    }

    // MARK: - Timeline

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Kicker(text: "今日安排")
                Text("\(store.todayEvents.count) 日程 · \(store.todayBlocks.count) 时间块")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
                Spacer()
                Button("安排时间") { store.route = .calendar }
                    .font(Theme.small)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }
            DayTimeline(entries: dayEntries, dayStart: dayStart) { entry in
                if let occurrence = entry.occurrence {
                    store.selectedOccurrence = occurrence
                    store.inspectorVisible = true
                } else if let block = entry.block {
                    store.selectedTaskID = block.taskID
                    store.inspectorVisible = true
                }
            }
            .frame(height: 430)
            Hairline()
            HStack(spacing: 16) {
                legend(color: Theme.accent, text: "日程")
                legend(color: Theme.success, text: "任务时间块")
                legend(color: Theme.error, text: "冲突")
                Spacer()
                Text("时间块只表示计划")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Rectangle().fill(color).frame(width: 7, height: 2)
            Text(text).font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
        }
    }

    private var dayStart: Date {
        DateUtils.startOfDay(store.today, zone: .current)
    }

    struct DayEntry: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isBlock: Bool
        let conflict: Bool
        let occurrence: EventOccurrence?
        let block: TimeBlock?
    }

    private var dayEntries: [DayEntry] {
        var entries: [DayEntry] = []
        let events = store.todayEvents
        for event in events {
            let conflict = events.contains { other in
                other.id != event.id && DateUtils.overlaps(event.start, event.end, other.start, other.end)
            }
            entries.append(DayEntry(id: event.id, title: event.event.title, start: event.start, end: event.end,
                                    isBlock: false, conflict: conflict, occurrence: event, block: nil))
        }
        for block in store.todayBlocks {
            entries.append(DayEntry(id: block.id, title: block.taskTitle ?? "任务时间块", start: block.startAt,
                                    end: block.endAt, isBlock: true, conflict: false, occurrence: nil, block: block))
        }
        return entries.sorted { $0.start < $1.start }
    }

    // MARK: - Completed

    private var completedSection: some View {
        let completed = store.tasks.filter {
            $0.status == .done && ($0.completedAt.map { Calendar.current.isDateInToday($0) } ?? false)
        }
        return VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup(isExpanded: $showCompleted) {
                VStack(spacing: 0) {
                    ForEach(completed) { task in
                        HStack(spacing: 10) {
                            Text("✓")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.success)
                            Text(task.title)
                                .font(Theme.small)
                                .foregroundStyle(Theme.secondaryText)
                                .strikethrough()
                            Spacer()
                            if let completedAt = task.completedAt {
                                Text(DateUtils.format(completedAt, format: "HH:mm"))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Theme.tertiaryText)
                            }
                        }
                        .padding(.vertical, 8)
                        .overlay(alignment: .bottom) { Hairline(color: Theme.separator.opacity(0.4)) }
                    }
                }
                .padding(.top, 4)
            } label: {
                HStack(spacing: 8) {
                    Text("今天完成")
                        .font(Theme.body)
                        .foregroundStyle(Theme.secondaryText)
                    Text("\(completed.count)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Theme.tertiaryText)
                    Spacer()
                    Text("完成不等于按计划投入")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .accentColor(Theme.tertiaryText)
        }
    }

    // MARK: - Right rail

    private var quoteSection: some View {
        let quote = store.todayQuote
        return VStack(alignment: .leading, spacing: 10) {
            Kicker(text: "今日一句")
            VStack(alignment: .leading, spacing: 7) {
                Text(quote.text)
                    .font(.system(size: 16, weight: .regular, design: .serif))
                    .foregroundStyle(Theme.primaryText)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                if let original = quote.original {
                    Text(original)
                        .font(.system(size: 11.5, design: .serif))
                        .italic()
                        .foregroundStyle(Theme.secondaryText)
                        .lineSpacing(2)
                        .lineLimit(3)
                }
            }
            .id(quote.id)
            .transition(.opacity.combined(with: .offset(y: -4)))
            .animation(.easeInOut(duration: 0.24), value: store.quoteOffset)
            HStack(spacing: 4) {
                Text("— \(quote.author) · \(quote.role)")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
                Button("换一句") {
                    store.quoteOffset += 1
                }
                .font(.system(size: 10.5))
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
                Button {
                    store.perform({ app in
                        _ = try app.inbox.capture("\(quote.text)\n— \(quote.author)（\(quote.source)）", kind: "text")
                    }, toast: "已收藏到 Inbox")
                } label: {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 10))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
                .help("收藏到 Inbox")
            }
            Text(quote.source)
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.tertiaryText)
        }
    }

    private var readingSection: some View {
        let reading = store.books.filter { $0.status == .reading }.prefix(2)
        return VStack(alignment: .leading, spacing: 12) {
            Kicker(text: "正在读")
            if reading.isEmpty {
                Text("还没有标记为在读的书。")
                    .font(Theme.small)
                    .foregroundStyle(Theme.secondaryText)
                Button("添加第一本书") { store.sheet = .newBook }
                    .font(Theme.small)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            } else {
                ForEach(Array(reading)) { book in
                    HStack(alignment: .top, spacing: 10) {
                        BookCoverView(title: book.title, width: 28, height: 40, image: store.coverImage(for: book))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(book.title)
                                .font(.system(size: 14, weight: .regular, design: .serif))
                                .lineLimit(2)
                            ProgressBar(value: book.progressFraction ?? 0, tint: Theme.accent, height: 2)
                            Text(book.progressText)
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        Spacer(minLength: 0)
                        Button {
                            readingBook = book
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 9))
                                .foregroundStyle(Theme.accent)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.bottom, 10)
                    .overlay(alignment: .bottom) { Hairline(color: Theme.separator.opacity(0.45)) }
                }
                HStack {
                    Text("今日阅读 \(store.todayReadingMinutes) 分钟")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.tertiaryText)
                    Spacer()
                    Button("记录") { readingBook = reading.first }
                        .font(.system(size: 10.5))
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }

    private var healthSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Kicker(text: "身体")
            if let sleep = store.latestSleep {
                HStack(alignment: .firstTextBaseline, spacing: 26) {
                    stat(String(format: "%.1f", sleep.hours), "最近睡眠 / 小时")
                    stat(sleep.quality.map { "\($0)" } ?? "—", "主观质量 / 5")
                }
                Text("\(DateUtils.format(sleep.wakeAt, format: "M月d日")) 起床")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
            } else {
                Text("尚未记录睡眠。")
                    .font(Theme.small)
                    .foregroundStyle(Theme.secondaryText)
            }
            HStack(spacing: 6) {
                Text(store.todayWorkouts.isEmpty ? "今天还没有训练" : "今天训练 \(store.todayWorkouts.count) 次")
                    .font(Theme.small)
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
                Button("去记录") { store.route = .health }
                    .font(.system(size: 9.5))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(.top, 2)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 28, weight: .light, design: .serif))
                .monospacedDigit()
                .foregroundStyle(Theme.primaryText)
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.tertiaryText)
        }
    }

    private var reflectionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Kicker(text: "今日复盘")
            if let reflection = store.todayReflection, !reflectionPreview(reflection).isEmpty {
                Text(reflectionPreview(reflection))
                    .font(.system(size: 14.5, design: .serif))
                    .lineSpacing(5)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(6)
                Button("继续写") { openDailyReflection() }
                    .font(Theme.small)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            } else {
                Text("今天的复盘")
                    .font(.system(size: 21, weight: .regular, design: .serif))
                    .foregroundStyle(Theme.primaryText)
                Text("记录完成、阻碍和明天的一个调整。")
                    .font(.system(size: 13.5))
                    .foregroundStyle(Theme.secondaryText)
                    .lineSpacing(4)
                Button("写今日复盘") { openDailyReflection() }
                    .font(Theme.small)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Theme.accent.opacity(0.35)).frame(height: 1).offset(y: 2)
                    }
            }
        }
    }

    private func reflectionPreview(_ note: Note) -> String {
        note.bodyMD
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in
                !line.isEmpty && line != "-" && !line.hasPrefix("## ") &&
                !["今天值得保留的", "主要阻碍", "明天的一个调整"].contains(line)
            }
            .prefix(6)
            .joined(separator: "\n")
    }

    private func openDailyReflection() {
        let note = store.performValue { app in
            try app.reflection.journalEntry(kind: .dailyReflection, localDate: store.today.value)
        }
        if let note {
            store.selectedNoteID = note.id
            store.route = .reflection
        }
    }
}

struct EditorialCheckbox: View {
    let isDone: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 1.5)
                    .stroke(isDone ? Theme.success : Theme.secondaryText.opacity(0.7), lineWidth: 1)
                    .frame(width: 15, height: 15)
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Theme.success)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .scaleEffect(isDone ? 1.02 : 1)
            .animation(.spring(response: 0.26, dampingFraction: 0.7), value: isDone)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct FocusDropDelegate: DropDelegate {
    let targetTaskID: String
    let date: LocalDate
    let store: AppStore

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [UTType.plainText]).first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let dragged = object as? NSString else { return }
            let draggedID = dragged as String
            Task { @MainActor in
                guard let current = store.services?.tasks.focusItems(on: date) else { return }
                var ids = current.map(\.taskID)
                guard let from = ids.firstIndex(of: draggedID), let to = ids.firstIndex(of: targetTaskID), from != to else { return }
                ids.remove(at: from)
                ids.insert(draggedID, at: to)
                store.perform { app in try app.tasks.reorderFocus(ids, on: date) }
            }
        }
        return true
    }
}

// MARK: - Day timeline

struct DayTimeline: View {
    let entries: [TodayView.DayEntry]
    let dayStart: Date
    var onSelect: (TodayView.DayEntry) -> Void
    @State private var positioned = false
    @State private var pulse = false

    private let hourHeight: CGFloat = 40
    private let startHour = 0
    private let endHour = 24

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    hourGrid
                    ForEach(Array(layout.enumerated()), id: \.element.entry.id) { _, item in
                        entryView(item)
                    }
                    currentTimeLine
                }
                .frame(height: CGFloat(endHour - startHour) * hourHeight)
                .padding(.leading, 46)
            }
            .onAppear {
                if !pulse {
                    withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { pulse = true }
                }
                guard !positioned else { return }
                positioned = true
                let hour = Calendar.current.component(.hour, from: Date())
                let target = max(startHour, min(endHour - 1, hour - 2))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    proxy.scrollTo("hour-\(target)", anchor: .top)
                }
            }
        }
    }

    private var hourGrid: some View {
        VStack(spacing: 0) {
            ForEach(startHour..<endHour, id: \.self) { hour in
                HStack(alignment: .top, spacing: 6) {
                    Text(String(format: "%02d:00", hour))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(Theme.tertiaryText)
                        .frame(width: 40, alignment: .trailing)
                        .offset(y: -4)
                    Rectangle()
                        .fill(Theme.separator.opacity(0.38))
                        .frame(height: 1)
                }
                .frame(height: hourHeight, alignment: .top)
                .id("hour-\(hour)")
            }
        }
    }

    private var currentTimeLine: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let minutes = context.date.timeIntervalSince(dayStart) / 60
            if minutes >= 0 && minutes < Double((endHour - startHour) * 60) {
                HStack(spacing: 3) {
                    Circle().fill(Theme.error)
                        .frame(width: 4, height: 4)
                        .scaleEffect(pulse ? 1.5 : 0.85)
                        .opacity(pulse ? 0.55 : 1)
                    Rectangle().fill(Theme.error.opacity(0.65)).frame(height: 1)
                }
                .padding(.leading, 38)
                .offset(y: CGFloat(minutes / 60) * hourHeight)
            }
        }
    }

    private struct LayoutItem {
        let entry: TodayView.DayEntry
        let column: Int
        let columns: Int
    }

    private var layout: [LayoutItem] {
        let sorted = entries.sorted { $0.start < $1.start }
        var result: [LayoutItem] = []
        var cluster: [(entry: TodayView.DayEntry, column: Int)] = []
        var clusterEnd = Date.distantPast
        var active: [(end: Date, column: Int)] = []

        func flushCluster() {
            guard !cluster.isEmpty else { return }
            let columns = (cluster.map(\.column).max() ?? 0) + 1
            result.append(contentsOf: cluster.map { LayoutItem(entry: $0.entry, column: $0.column, columns: columns) })
            cluster = []
            active = []
        }

        for entry in sorted {
            if entry.start >= clusterEnd { flushCluster() }
            active.removeAll { $0.end <= entry.start }
            var column = 0
            while active.contains(where: { $0.column == column }) { column += 1 }
            active.append((entry.end, column))
            cluster.append((entry, column))
            clusterEnd = max(clusterEnd, entry.end)
        }
        flushCluster()
        return result
    }

    private func entryView(_ item: LayoutItem) -> some View {
        let entry = item.entry
        let startMinutes = entry.start.timeIntervalSince(dayStart) / 60
        let endMinutes = entry.end.timeIntervalSince(dayStart) / 60
        let y = CGFloat(max(0, startMinutes / 60)) * hourHeight
        let height = max(18, CGFloat(max(10, endMinutes - startMinutes) / 60) * hourHeight)
        let color = entry.isBlock ? Theme.success : Theme.accent
        return GeometryReader { geo in
            let width = (geo.size.width - 4) / CGFloat(item.columns)
            Button {
                onSelect(entry)
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        if entry.conflict {
                            Circle().fill(Theme.error).frame(width: 3, height: 3)
                        }
                        Text(entry.title)
                            .font(.system(size: 11.5, weight: .medium))
                            .lineLimit(2)
                            .foregroundStyle(Theme.primaryText)
                    }
                    Text("\(DateUtils.format(entry.start, format: "HH:mm")) – \(DateUtils.format(entry.end, format: "HH:mm"))")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(Theme.secondaryText)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .background(color.opacity(entry.conflict ? 0.12 : 0.06))
                .overlay(alignment: .leading) {
                    Rectangle().fill(entry.conflict ? Theme.error : color).frame(width: 2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(width: width, height: height)
            .offset(x: CGFloat(item.column) * width, y: y)
        }
    }
}
