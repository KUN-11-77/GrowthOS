import SwiftUI
import UniformTypeIdentifiers
import GrowthOSCore

struct TodayView: View {
    @EnvironmentObject var store: AppStore
    @State private var readingBook: Book?
    @State private var showCompleted = false
    @State private var hoveredFocus: String?
    @State private var showDailyReview = false

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    quoteHero
                    seasonLine
                    Hairline().padding(.top, 26)
                    if geo.size.width > 980 {
                        HStack(alignment: .top, spacing: 48) {
                            VStack(alignment: .leading, spacing: 34) {
                                focusSection
                                scheduleSection
                                completedSection
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            VStack(alignment: .leading, spacing: 30) {
                                readingSection
                                healthSection
                                reflectionSection
                            }
                            .frame(width: 286)
                        }
                        .padding(.top, 30)
                    } else {
                        VStack(alignment: .leading, spacing: 32) {
                            focusSection
                            scheduleSection
                            completedSection
                            readingSection
                            healthSection
                            reflectionSection
                        }
                        .padding(.top, 26)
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
        .sheet(isPresented: $showDailyReview) {
            DailyReviewSheet().environmentObject(store)
        }
        .navigationTitle("Today")
    }

    private var seasonLine: some View {
        Group {
            if let season = store.services?.settings.string("current_season"), !season.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Kicker(text: "当前阶段")
                    Text(season).font(.system(size: 12, weight: .medium))
                    if let main = store.services?.settings.string("current_season_main") {
                        Text("· \(main)")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer()
                    if let end = store.services?.settings.string("current_season_end") {
                        Text("复盘 \(end)").font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
                    }
                }
                .padding(.top, 18)
            }
        }
    }

    // MARK: - Quote hero

    private var quoteHero: some View {
        let quote = store.todayQuote
        return TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Kicker(text: "今日一句")
                    Text(DateUtils.format(now, format: "M月d日 EEEE"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondaryText)
                    Spacer()
                    FlipClock()
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(quote.text)
                        .font(.system(size: 32, weight: .regular, design: .serif))
                        .foregroundStyle(Theme.primaryText)
                        .lineSpacing(9)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 900, alignment: .leading)
                    if let original = quote.original {
                        Text(original)
                            .font(.system(size: 13, design: .serif))
                            .italic()
                            .foregroundStyle(Theme.secondaryText)
                            .lineSpacing(3)
                            .lineLimit(3)
                            .frame(maxWidth: 780, alignment: .leading)
                    }
                }
                .id(quote.id)
                .transition(.opacity.combined(with: .offset(y: -4)))
                .animation(.easeInOut(duration: 0.24), value: store.quoteOffset)

                HStack(spacing: 16) {
                    Text("— \(quote.author) · \(quote.role)")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondaryText)
                    Button("换一句") { store.quoteOffset += 1 }
                        .font(.system(size: 11))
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
                    Spacer()
                    Text(quote.source)
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
        }
    }

    // MARK: - Focus

    private var focusSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Kicker(text: "今日重点")
                Spacer()
                Text("\(store.focusItems.count) / 3")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Theme.tertiaryText)
            }

            if store.focusItems.isEmpty {
                HStack(alignment: .center, spacing: 10) {
                    Text("今天最重要的三件事")
                        .font(.system(size: 18, weight: .regular, design: .serif))
                        .foregroundStyle(Theme.primaryText)
                    Spacer()
                    focusMenu
                }
                .padding(.vertical, 10)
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
                    focusMenu.padding(.top, 6)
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
            HStack(spacing: 4) {
                Text("添加")
                Image(systemName: "plus").font(.system(size: 8))
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.accent)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(store.focusItems.count >= 3)
    }

    private func focusRow(task: TaskItem, index: Int) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(String(format: "%02d", index + 1))
                .font(.system(size: 18, weight: .regular, design: .serif))
                .foregroundStyle(Theme.warning.opacity(0.9))
                .frame(width: 24, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.system(size: 15, weight: .regular, design: .serif))
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? Theme.tertiaryText : Theme.primaryText)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    if let due = task.dueLocalDate { Text("到期 \(due)") }
                    if let estimate = task.estimateMinutes { Text("\(estimate) 分钟") }
                    if task.priority == 2 { Text("最高") }
                }
                .font(.system(size: 10))
                .foregroundStyle(Theme.tertiaryText)
                if let block = store.todayBlocks.first(where: { $0.taskID == task.id }) {
                    Text("已安排 \(DateUtils.format(block.startAt, format: "HH:mm"))–\(DateUtils.format(block.endAt, format: "HH:mm"))")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.success)
                }
            }

            Spacer(minLength: 8)

            if let block = store.todayBlocks.first(where: { $0.taskID == task.id }) {
                Image(systemName: "calendar.badge.checkmark")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.success)
                    .help("已安排 \(DateUtils.format(block.startAt, format: "HH:mm"))–\(DateUtils.format(block.endAt, format: "HH:mm"))")
            } else {
                Button {
                    store.sheet = .scheduleTask(taskID: task.id)
                } label: {
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .buttonStyle(.plain)
                .help("安排时间")
            }

            if hoveredFocus == task.id {
                Button {
                    store.perform { app in try app.tasks.removeFocus(taskID: task.id, on: store.today) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .buttonStyle(.plain)
            }

            EditorialCheckbox(isDone: task.isDone) {
                if task.isDone {
                    store.perform { app in try app.tasks.reopen(task.id) }
                } else {
                    store.perform({ app in try app.tasks.complete(task.id) }, toast: "已完成「\(task.title)」")
                }
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onHover { hoveredFocus = $0 ? task.id : nil }
        .overlay(alignment: .bottom) { Hairline(color: Theme.separator.opacity(0.5)) }
    }

    // MARK: - Schedule

    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Kicker(text: "今日安排")
                Text("\(store.todayEvents.count) 日程 · \(store.todayBlocks.count) 时间块")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.tertiaryText)
                Spacer()
                Button("日历") { store.route = .calendar }
                    .font(.system(size: 11))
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
            .frame(height: 360)
            Hairline()
            HStack(spacing: 14) {
                legend(color: Theme.secondaryText, text: "日程按分类着色")
                legend(color: Theme.success, text: "时间块")
                legend(color: Theme.error, text: "冲突")
                Spacer()
                Text("时间块只表示计划")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Rectangle().fill(color).frame(width: 7, height: 2)
            Text(text).font(.system(size: 9.5)).foregroundStyle(Theme.tertiaryText)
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
        let category: EventCategory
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
            let category = EventCategory(rawValue: event.event.category ?? "") ?? EventCategory.infer(event.event.title)
            entries.append(DayEntry(id: event.id, title: event.event.title, start: event.start, end: event.end,
                                    isBlock: false, conflict: conflict, category: category, occurrence: event, block: nil))
        }
        for block in store.todayBlocks {
            entries.append(DayEntry(id: block.id, title: block.taskTitle ?? "任务时间块", start: block.startAt,
                                    end: block.endAt, isBlock: true, conflict: false, category: .other, occurrence: nil, block: block))
        }
        return entries.sorted { $0.start < $1.start }
    }

    // MARK: - Completed

    private var completedSection: some View {
        let completed = store.tasks.filter {
            $0.status == .done && ($0.completedAt.map { Calendar.current.isDateInToday($0) } ?? false)
        }
        return Group {
            if !completed.isEmpty {
                DisclosureGroup(isExpanded: $showCompleted) {
                    VStack(spacing: 0) {
                        ForEach(completed) { task in
                            HStack(spacing: 8) {
                                Text("✓").font(.system(size: 10)).foregroundStyle(Theme.success)
                                Text(task.title)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(Theme.tertiaryText)
                                    .strikethrough()
                                Spacer()
                            }
                            .padding(.vertical, 6)
                        }
                    }
                } label: {
                    Text("已完成 \(completed.count)")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .accentColor(Theme.tertiaryText)
            }
        }
    }

    // MARK: - Right rail

    private var readingSection: some View {
        let reading = store.books.filter { $0.status == .reading }.prefix(2)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Kicker(text: "正在读")
                Spacer()
                Button("书架") { store.route = .library }
                    .font(.system(size: 10.5))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }
            if reading.isEmpty {
                Button("添加第一本书") { store.sheet = .newBook }
                    .font(.system(size: 12.5))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            } else {
                ForEach(Array(reading)) { book in
                    HStack(alignment: .top, spacing: 10) {
                        BookCoverView(title: book.displayTitle, width: 26, height: 38, image: store.coverImage(for: book))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(book.displayTitle)
                                .font(.system(size: 13, design: .serif))
                                .lineLimit(2)
                            ProgressBar(value: book.progressFraction ?? 0, tint: Theme.accent, height: 2)
                            Text(book.progressText)
                                .font(.system(size: 9.5))
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { readingBook = book }
                }
            }
        }
    }

    private var healthSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Kicker(text: "身体")
                Spacer()
                Button("记录") { store.route = .health }
                    .font(.system(size: 10.5))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }
            HStack(spacing: 18) {
                if let sleep = store.latestSleep {
                    Text(String(format: "睡眠 %.1f h", sleep.hours))
                } else {
                    Text("睡眠 —")
                }
                Text(store.todayWorkouts.isEmpty ? "训练 —" : "训练 \(store.todayWorkouts.count) 次")
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.secondaryText)
        }
    }

    private var reflectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Kicker(text: "复盘")
                Spacer()
                Button("3 分钟复盘") { showDailyReview = true }
                    .font(.system(size: 10.5))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }
            if let reflection = store.todayReflection, !reflectionPreview(reflection).isEmpty {
                Text(reflectionPreview(reflection))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(3)
            } else {
                Text("今天还没有复盘")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.secondaryText)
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
            .prefix(3)
            .joined(separator: " ")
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
        let color = entry.isBlock ? Theme.success : entry.category.color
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
