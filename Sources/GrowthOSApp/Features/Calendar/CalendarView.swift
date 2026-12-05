import SwiftUI
import UniformTypeIdentifiers
import GrowthOSCore

enum CalendarMode: String, CaseIterable {
    case day = "日"
    case week = "周"
    case month = "月"
    case agenda = "议程"
}

struct CalendarView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.undoManager) private var undoManager

    @State private var mode: CalendarMode = .week
    @State private var anchor = Date()
    @State private var selectedDay = Date()
    @State private var occurrences: [EventOccurrence] = []
    @State private var blocks: [TimeBlock] = []
    @State private var showTaskPanel = false

    @State private var hourHeight: CGFloat = 44
    @State private var zoomBase: CGFloat = 44

    private var labelStep: Int {
        if hourHeight >= 92 { return 15 }
        if hourHeight >= 62 { return 30 }
        return 60
    }

    private var slotMinutes: Int {
        hourHeight >= 92 ? 15 : 30
    }
    private let startHour = 6
    private let endHour = 24

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                header
                DividerLine()
                HStack(spacing: 0) {
                    Group {
                        switch mode {
                        case .day: weekGrid(days: [selectedDay], showHeader: false)
                        case .week: weekGrid(days: daysOfWeek, showHeader: true)
                        case .month: monthView
                        case .agenda: agendaView
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showTaskPanel && (mode == .week || mode == .day) && geo.size.width > 980 {
                        DividerLine().frame(width: 1)
                        taskPanel.frame(width: 220)
                    }
                }
            }
        }
        .onAppear {
            if let index = CommandLine.arguments.firstIndex(of: "-calendarZoom"),
               index + 1 < CommandLine.arguments.count,
               let value = Double(CommandLine.arguments[index + 1]) {
                hourHeight = min(120, max(28, value))
                zoomBase = hourHeight
            }
            load()
        }
        .onChange(of: anchor) { _, _ in load() }
        .onChange(of: mode) { _, _ in load() }
        .onChange(of: store.revision) { _, _ in load() }
        .onChange(of: store.calendarAnchor) { _, newValue in
            if !Calendar.current.isDate(newValue, inSameDayAs: anchor) && mode != .month { anchor = newValue }
        }
        .navigationTitle("Calendar")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showTaskPanel.toggle()
                } label: {
                    Image(systemName: "sidebar.trailing")
                }
                .help("未排期任务栏")
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                .buttonStyle(.plain)
                .help("上一段")
            Button("今天") {
                anchor = Date()
                selectedDay = Date()
            }
            .buttonStyle(SecondaryButtonStyle())
            Button { shift(1) } label: { Image(systemName: "chevron.right") }
                .buttonStyle(.plain)
                .help("下一段")
            Text(rangeTitle)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, 4)
            Spacer()
            Menu {
                Button("紧凑") { setZoom(30) }
                Button("标准") { setZoom(44) }
                Button("宽松") { setZoom(60) }
                Button("精细") { setZoom(100) }
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("缩放时间轴，也可双指缩放")
            Picker("", selection: $mode) {
                ForEach(CalendarMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 220)
            Button {
                store.sheet = .newEvent(start: nil)
            } label: {
                Label("新建日程", systemImage: "plus")
            }
            .buttonStyle(SecondaryButtonStyle())
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, 10)
    }

    private func setZoom(_ value: CGFloat) {
        withAnimation(.easeOut(duration: 0.15)) {
            hourHeight = value
            zoomBase = value
        }
    }

    private var rangeTitle: String {
        switch mode {
        case .day:
            return DateUtils.format(selectedDay, format: "yyyy年M月d日 EEEE")
        case .week:
            let days = daysOfWeek
            guard let first = days.first, let last = days.last else { return "" }
            return "\(DateUtils.format(first, format: "M月d日")) – \(DateUtils.format(last, format: "M月d日"))"
        case .month:
            return DateUtils.format(anchor, format: "yyyy年M月")
        case .agenda:
            return "未来 30 天"
        }
    }

    private func shift(_ direction: Int) {
        let cal = Calendar.current
        switch mode {
        case .day:
            selectedDay = cal.date(byAdding: .day, value: direction, to: selectedDay) ?? selectedDay
            anchor = selectedDay
        case .week:
            anchor = cal.date(byAdding: .day, value: direction * 7, to: anchor) ?? anchor
        case .month:
            anchor = cal.date(byAdding: .month, value: direction, to: anchor) ?? anchor
        case .agenda:
            anchor = cal.date(byAdding: .day, value: direction * 30, to: anchor) ?? anchor
        }
    }

    /// 周视图采用「从今天开始的滚动七天」，第一列始终是当前锚点日（默认今天）。
    private var daysOfWeek: [Date] {
        let start = Calendar.current.startOfDay(for: anchor)
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }
    }

    // MARK: - Loading

    private func range() -> (Date, Date) {
        switch mode {
        case .day:
            return DateUtils.dayInterval(LocalDate(date: selectedDay, zone: .current), zone: .current)
        case .week:
            let start = Calendar.current.startOfDay(for: anchor)
            return (start, Calendar.current.date(byAdding: .day, value: 7, to: start) ?? start.addingTimeInterval(7 * 86400))
        case .month:
            let month = DateUtils.monthInterval(containing: anchor, zone: .current)
            let gridStart = DateUtils.weekInterval(containing: month.start, zone: .current).start
            return (gridStart, Calendar.current.date(byAdding: .day, value: 42, to: gridStart) ?? month.end)
        case .agenda:
            let start = DateUtils.startOfDay(LocalDate(date: anchor, zone: .current), zone: .current)
            return (start, Calendar.current.date(byAdding: .day, value: 30, to: start) ?? start)
        }
    }

    private func load() {
        guard let services = store.services else { return }
        let (start, end) = range()
        occurrences = services.calendar.occurrences(from: start, to: end)
        blocks = services.calendar.blocks(from: start, to: end)
        store.calendarAnchor = anchor
    }

    // MARK: - Week / Day grid

    private func weekGrid(days: [Date], showHeader: Bool) -> some View {
        VStack(spacing: 0) {
            if showHeader {
                HStack(spacing: 0) {
                    Color.clear.frame(width: 52)
                    ForEach(days, id: \.self) { day in
                        dayHeader(day)
                    }
                }
                .frame(height: 46)
                .background(Theme.surface)
            }
            allDayRow(days: days)
            DividerLine()
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    HStack(alignment: .top, spacing: 0) {
                        timeColumn
                        ForEach(days, id: \.self) { day in
                            dayColumn(day)
                        }
                    }
                    .frame(height: CGFloat(endHour - startHour) * hourHeight)
                }
                .onAppear {
                    let hour = max(startHour, min(endHour - 1, Calendar.current.component(.hour, from: Date()) - 2))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        proxy.scrollTo("hour-\(hour)", anchor: .top)
                    }
                }
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { value in
                            hourHeight = min(120, max(28, zoomBase * value))
                        }
                        .onEnded { _ in
                            zoomBase = hourHeight
                        }
                )
            }
        }
    }

    private func dayHeader(_ day: Date) -> some View {
        let isToday = Calendar.current.isDateInToday(day)
        return Button {
            selectedDay = day
            mode = .day
            anchor = day
        } label: {
            VStack(spacing: 3) {
                Text(weekdayShort(day))
                    .font(Theme.small)
                    .foregroundStyle(Theme.secondaryText)
                Text("\(Calendar.current.component(.day, from: day))")
                    .font(.system(size: 17, weight: isToday ? .semibold : .regular, design: .serif))
                    .foregroundStyle(isToday ? Theme.accent : Theme.primaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isToday ? Theme.accent.opacity(0.08) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func weekdayShort(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.dateFormat = "EEE"
        return f.string(from: date)
    }

    private func allDayRow(days: [Date]) -> some View {
        HStack(spacing: 0) {
            Text("全天")
                .font(Theme.tiny)
                .foregroundStyle(Theme.tertiaryText)
                .frame(width: 52, alignment: .trailing)
                .padding(.trailing, 6)
            ForEach(days, id: \.self) { day in
                let local = LocalDate(date: day, zone: .current)
                let dayEvents = occurrences.filter { $0.event.allDay && LocalDate(date: $0.start, zone: .current) == local }
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(dayEvents) { occurrence in
                        Text(occurrence.event.title)
                            .font(Theme.tiny)
                            .lineLimit(1)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background((EventCategory(rawValue: occurrence.event.category ?? "") ?? EventCategory.infer(occurrence.event.title)).color.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
                            .onTapGesture {
                                store.selectedOccurrence = occurrence
                                store.inspectorVisible = true
                            }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(2)
                .frame(minHeight: 26, alignment: .top)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Theme.separator.opacity(0.5)).frame(width: 1)
                }
            }
        }
        .frame(minHeight: 28)
        .background(Theme.surface)
    }

    private var timeColumn: some View {
        let totalHeight = CGFloat(endHour - startHour) * hourHeight
        return ZStack(alignment: .topTrailing) {
            ForEach(startHour..<endHour, id: \.self) { hour in
                Text(String(format: "%02d:00", hour))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.tertiaryText)
                    .frame(width: 52, alignment: .trailing)
                    .offset(y: CGFloat(hour - startHour) * hourHeight - 5)
                    .id("hour-\(hour)")
            }
            if labelStep < 60 {
                ForEach(0..<((endHour - startHour) * 60 / labelStep), id: \.self) { index in
                    let minutes = startHour * 60 + index * labelStep
                    if minutes % 60 != 0 {
                        Text(String(format: "%02d:%02d", minutes / 60, minutes % 60))
                            .font(.system(size: 8.5, design: .monospaced))
                            .foregroundStyle(Theme.tertiaryText.opacity(0.8))
                            .frame(width: 52, alignment: .trailing)
                            .offset(y: CGFloat(minutes - startHour * 60) / 60 * hourHeight - 4)
                    }
                }
            }
        }
        .frame(width: 52, height: totalHeight, alignment: .topTrailing)
        .padding(.trailing, 6)
    }

    private func dayColumn(_ day: Date) -> some View {
        let dayStart = Calendar.current.startOfDay(for: day)
        let dayEnd = Calendar.current.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86400)
        let gridStart = dayStart.addingTimeInterval(TimeInterval(startHour * 3600))
        let dayEvents = occurrences.filter { !$0.event.allDay && DateUtils.overlaps($0.start, $0.end, dayStart, dayEnd) }
        let dayBlocks = blocks.filter { $0.startAt < dayEnd && $0.endAt > dayStart }
        return ZStack(alignment: .topLeading) {
            // 点击/拖放粒度随缩放变化：30 / 15 分钟
            VStack(spacing: 0) {
                ForEach(0..<((endHour - startHour) * 60 / slotMinutes), id: \.self) { slot in
                    let slotStart = gridStart.addingTimeInterval(TimeInterval(slot * slotMinutes * 60))
                    Color.clear
                        .frame(height: hourHeight * CGFloat(slotMinutes) / 60)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            store.sheet = .newEvent(start: slotStart)
                        }
                        .onDrop(of: [UTType.plainText],
                                delegate: TaskBlockDropDelegate(slotStart: slotStart, store: store))
                }
            }
            // 时间线：小时重、细分轻
            VStack(spacing: 0) {
                ForEach(0..<((endHour - startHour) * 60 / slotMinutes), id: \.self) { slot in
                    let minutes = startHour * 60 + slot * slotMinutes
                    Rectangle()
                        .fill(Theme.separator.opacity(minutes % 60 == 0 ? 0.45 : 0.18))
                        .frame(height: minutes % 60 == 0 ? 0.8 : 0.4)
                        .frame(height: hourHeight * CGFloat(slotMinutes) / 60, alignment: .top)
                }
            }
            .allowsHitTesting(false)
            ForEach(layoutItems(events: dayEvents, blocks: dayBlocks, dayStart: dayStart), id: \.entry.id) { item in
                TimelineEntryView(entry: item.entry, column: item.column, columns: item.columns,
                                  hourHeight: hourHeight, dayStart: dayStart, dayEnd: dayEnd, gridStart: gridStart,
                                  onSelect: { entry in
                    if let occurrence = entry.occurrence {
                        store.selectedOccurrence = occurrence
                    } else if let block = entry.block {
                        store.selectedTaskID = block.taskID
                    }
                    store.inspectorVisible = true
                },
                                  onMove: { minutes in move(entry: item.entry, byMinutes: minutes) },
                                  onResize: { minutes in resize(entry: item.entry, byMinutes: minutes) })
            }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .leading) {
            Rectangle().fill(Theme.separator.opacity(0.5)).frame(width: 1)
        }
    }

    struct CalendarEntry: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isBlock: Bool
        let conflict: Bool
        let category: EventCategory
        let occurrence: EventOccurrence?
        let block: TimeBlock?
        var version: Int
    }

    private struct LayoutItem {
        let entry: CalendarEntry
        let column: Int
        let columns: Int
    }

    private func layoutItems(events: [EventOccurrence], blocks: [TimeBlock], dayStart: Date) -> [LayoutItem] {
        var entries: [CalendarEntry] = []
        for event in events {
            let conflict = events.contains { other in
                other.id != event.id && DateUtils.overlaps(event.start, event.end, other.start, other.end)
            }
            let category = EventCategory(rawValue: event.event.category ?? "") ?? EventCategory.infer(event.event.title)
            entries.append(CalendarEntry(id: event.id, title: event.event.title, start: event.start, end: event.end,
                                         isBlock: false, conflict: conflict, category: category, occurrence: event, block: nil, version: 0))
        }
        for block in blocks {
            let conflict = events.contains { DateUtils.overlaps(block.startAt, block.endAt, $0.start, $0.end) }
            entries.append(CalendarEntry(id: block.id, title: block.taskTitle ?? "任务时间块", start: block.startAt, end: block.endAt,
                                         isBlock: true, conflict: conflict, category: .other, occurrence: nil, block: block, version: block.version))
        }
        let sorted = entries.sorted { $0.start < $1.start }
        var result: [LayoutItem] = []
        var cluster: [(entry: CalendarEntry, column: Int)] = []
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

    private func move(entry: CalendarEntry, byMinutes minutes: Int) {
        guard minutes != 0 else { return }
        let newStart = entry.start.addingTimeInterval(TimeInterval(minutes * 60))
        let newEnd = entry.end.addingTimeInterval(TimeInterval(minutes * 60))
        if let occurrence = entry.occurrence {
            if occurrence.event.isRecurring {
                store.perform({ app in
                    try app.calendar.editOccurrence(eventID: occurrence.event.id, occurrenceStart: occurrence.occurrenceStart,
                                                    mode: .thisOnly, newStart: newStart, newEnd: newEnd)
                }, toast: "已移动本次重复日程（仅此项）")
            } else {
                let token = store.performValue { app in
                    try app.calendar.moveEvent(occurrence.event.id, newStart: newStart, newEnd: newEnd)
                }
                if let token { registerUndo(token, message: "移动日程") }
            }
        } else if let block = entry.block {
            let token = store.performValue { app in
                try app.calendar.moveBlock(block.id, newStart: newStart, newEnd: newEnd, expectedVersion: block.version)
            }
            if let token { registerUndo(token, message: "移动时间块") }
        }
    }

    private func resize(entry: CalendarEntry, byMinutes minutes: Int) {
        let newEnd = entry.end.addingTimeInterval(TimeInterval(minutes * 60))
        guard newEnd > entry.start.addingTimeInterval(300) else { return }
        if let occurrence = entry.occurrence {
            if occurrence.event.isRecurring {
                store.perform { app in
                    try app.calendar.editOccurrence(eventID: occurrence.event.id, occurrenceStart: occurrence.occurrenceStart,
                                                    mode: .thisOnly, newStart: occurrence.start, newEnd: newEnd)
                }
            } else {
                let token = store.performValue { app in
                    try app.calendar.moveEvent(occurrence.event.id, newStart: occurrence.start, newEnd: newEnd)
                }
                if let token { registerUndo(token, message: "调整日程时长") }
            }
        } else if let block = entry.block {
            let token = store.performValue { app in
                try app.calendar.moveBlock(block.id, newStart: block.startAt, newEnd: newEnd, expectedVersion: block.version)
            }
            if let token { registerUndo(token, message: "调整时间块时长") }
        }
    }

    private func registerUndo(_ token: UndoToken, message: String) {
        undoManager?.registerUndo(withTarget: store) { store in
            store.perform { app in try app.calendar.undo(token) }
        }
        undoManager?.setActionName(message)
    }

    // MARK: - Month

    private var monthView: some View {
        let month = DateUtils.monthInterval(containing: anchor, zone: .current)
        let gridStart = DateUtils.weekInterval(containing: month.start, zone: .current).start
        let days = (0..<42).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: gridStart) }
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { index in
                    let day = Calendar.current.date(byAdding: .day, value: index, to: gridStart) ?? gridStart
                    Text(weekdayShort(day))
                        .font(Theme.tiny)
                        .foregroundStyle(Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
            }
            .background(Theme.surface)
            DividerLine()
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 1) {
                    ForEach(days, id: \.self) { day in
                        monthCell(day, inMonth: Calendar.current.isDate(day, equalTo: month.start, toGranularity: .month))
                    }
                }
                .background(Theme.separator.opacity(0.6))
            }
        }
    }

    private func monthCell(_ day: Date, inMonth: Bool) -> some View {
        let local = LocalDate(date: day, zone: .current)
        let dayEvents = occurrences.filter { LocalDate(date: $0.start, zone: .current) == local }
        let isToday = Calendar.current.isDateInToday(day)
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("\(Calendar.current.component(.day, from: day))")
                    .font(.system(size: 11, weight: isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Theme.accent : (inMonth ? Theme.primaryText : Theme.tertiaryText))
                Spacer()
                if dayEvents.count > 2 {
                    Text("\(dayEvents.count)").font(.system(size: 8)).foregroundStyle(Theme.tertiaryText)
                }
            }
            ForEach(dayEvents.prefix(2)) { occurrence in
                HStack(spacing: 3) {
                    Circle().fill((EventCategory(rawValue: occurrence.event.category ?? "") ?? EventCategory.infer(occurrence.event.title)).color).frame(width: 4, height: 4)
                    Text(occurrence.event.title).font(.system(size: 9)).lineLimit(1)
                }
                .foregroundStyle(Theme.secondaryText)
            }
            if dayEvents.count > 2 {
                Text("还有 \(dayEvents.count - 2) 项")
                    .font(.system(size: 8.5))
                    .foregroundStyle(Theme.tertiaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(minHeight: 82, alignment: .topLeading)
        .background(isToday ? Theme.accent.opacity(0.05) : Theme.surface)
        .contentShape(Rectangle())
        .onTapGesture {
            selectedDay = day
            anchor = day
            mode = .day
            load()
        }
    }

    // MARK: - Agenda

    private var agendaView: some View {
        let grouped = Dictionary(grouping: occurrences) { DateUtils.localDateString($0.start, zone: .current) }
        let dates = grouped.keys.sorted()
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                if dates.isEmpty {
                    EmptyStateView(title: "未来 30 天没有日程",
                                   message: "点击周视图空白处创建事件，或把任务拖到时间轴安排时间块。",
                                   actionTitle: "回到周视图") { mode = .week }
                        .frame(height: 300)
                }
                ForEach(dates, id: \.self) { key in
                    if let day = LocalDate(key) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(DateUtils.format(DateUtils.startOfDay(day, zone: .current), format: "M月d日"))
                                    .font(Theme.section)
                                Text(DateUtils.weekdayName(DateUtils.startOfDay(day, zone: .current)))
                                    .font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                            }
                            ForEach(grouped[key] ?? []) { occurrence in
                                Button {
                                    store.selectedOccurrence = occurrence
                                    store.inspectorVisible = true
                                } label: {
                                    HStack {
                                        Text(DateUtils.format(occurrence.start, format: "HH:mm"))
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(Theme.secondaryText)
                                            .frame(width: 44, alignment: .leading)
                                        Circle().fill((EventCategory(rawValue: occurrence.event.category ?? "") ?? EventCategory.infer(occurrence.event.title)).color).frame(width: 5, height: 5)
                                        Text(occurrence.event.title).font(Theme.body)
                                        Spacer()
                                        if occurrence.event.isRecurring {
                                            Image(systemName: "repeat").font(.system(size: 9)).foregroundStyle(Theme.tertiaryText)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(Theme.Spacing.lg)
        }
    }

    // MARK: - Unscheduled tasks

    private var taskPanel: some View {
        let open = store.openTasks
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("未排期任务").font(Theme.body.weight(.medium))
                Text("\(open.count)").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                Spacer()
            }
            .padding(Theme.Spacing.sm)
            DividerLine()
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(open) { task in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(task.priority == 2 ? Theme.error : (task.priority == 1 ? Theme.warning : Theme.tertiaryText))
                                    .frame(width: 4, height: 4)
                                Text(task.title).font(Theme.body).lineLimit(2)
                                Spacer()
                            }
                            if let due = task.dueLocalDate {
                                Text("到期 \(due)").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                            }
                        }
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.surfaceAlt.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                        .onDrag { NSItemProvider(object: "task:\(task.id)" as NSString) }
                        .help("拖到时间轴创建时间块")
                    }
                    if open.isEmpty {
                        Text("没有待安排的任务")
                            .font(Theme.tiny)
                            .foregroundStyle(Theme.tertiaryText)
                            .padding(Theme.Spacing.md)
                    }
                }
                .padding(6)
            }
            Text("拖入只创建计划时间块。")
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.tertiaryText)
                .padding(8)
        }
        .background(Theme.surface)
    }
}

// MARK: - Entry view

struct TimelineEntryView: View {
    let entry: CalendarView.CalendarEntry
    let column: Int
    let columns: Int
    let hourHeight: CGFloat
    let dayStart: Date
    let dayEnd: Date
    let gridStart: Date
    var onSelect: (CalendarView.CalendarEntry) -> Void
    var onMove: (Int) -> Void
    var onResize: (Int) -> Void

    @State private var dragOffset: CGSize = .zero
    @State private var resizing = false

    private var entryColor: Color {
        entry.isBlock ? Theme.success : entry.category.color
    }

    var body: some View {
        let displayStart = max(entry.start, gridStart)
        let displayEnd = min(entry.end, dayEnd)
        let startMinutes = displayStart.timeIntervalSince(gridStart) / 60
        let endMinutes = displayEnd.timeIntervalSince(gridStart) / 60
        let baseY = CGFloat(max(0, startMinutes / 60)) * hourHeight
        let height = max(19, CGFloat(max(15, endMinutes - startMinutes) / 60) * hourHeight)
        GeometryReader { geo in
            let width = max(40, (geo.size.width - 4) / CGFloat(columns))
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 3) {
                    if entry.conflict {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(Theme.error)
                    }
                    Text(entry.title)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(height < 34 ? 1 : 3)
                        .foregroundStyle(Theme.primaryText)
                }
                if height > 30 {
                    Text("\(DateUtils.format(entry.start, format: "HH:mm"))–\(DateUtils.format(entry.end, format: "HH:mm"))")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: 0)
                if height > 44 {
                    Rectangle()
                        .fill(Theme.secondaryText.opacity(0.25))
                        .frame(width: 24, height: 2)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 2)
                        .contentShape(Rectangle().inset(by: -4))
                        .gesture(
                            DragGesture(minimumDistance: 2)
                                .onChanged { value in resizing = true }
                                .onEnded { value in
                                    resizing = false
                                    let minutes = Int((value.translation.height / hourHeight * 60 / 15).rounded()) * 15
                                    onResize(minutes)
                                }
                        )
                }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .frame(width: width, height: height, alignment: .topLeading)
            .background(entryColor.opacity(entry.conflict ? 0.2 : 0.12),
                        in: RoundedRectangle(cornerRadius: 5))
            .overlay(alignment: .leading) {
                Rectangle().fill(entry.conflict ? Theme.error : entryColor)
                    .frame(width: 2.5)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
            }
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(entry.conflict ? Theme.error.opacity(0.65) : entryColor.opacity(0.25), lineWidth: 1)
            )
            .contentShape(Rectangle())
            .offset(x: CGFloat(column) * width + dragOffset.width,
                    y: baseY + dragOffset.height)
            .zIndex(resizing ? 10 : 1)
            .onTapGesture { onSelect(entry) }
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        guard !resizing else { return }
                        dragOffset = CGSize(width: 0, height: value.translation.height)
                    }
                    .onEnded { value in
                        guard !resizing else { return }
                        let minutes = Int((value.translation.height / hourHeight * 60 / 15).rounded()) * 15
                        dragOffset = .zero
                        onMove(minutes)
                    }
            )
            .help("拖动移动，底部拖动调整时长")
        }
    }
}

// MARK: - Drop task to create block

struct TaskBlockDropDelegate: DropDelegate {
    let slotStart: Date
    let store: AppStore

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [UTType.plainText]).first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let text = object as? NSString else { return }
            let value = text as String
            guard value.hasPrefix("task:") else { return }
            let taskID = String(value.dropFirst(5))
            Task { @MainActor in
                let start = slotStart
                store.perform({ app in
                    _ = try app.calendar.createBlock(taskID: taskID, start: start, end: start.addingTimeInterval(3600))
                }, toast: "已创建时间块（只表示计划）")
            }
        }
        return true
    }
}
