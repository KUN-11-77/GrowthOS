import SwiftUI
import GrowthOSCore

struct InspectorView: View {
    @EnvironmentObject var store: AppStore
    @State private var sessionBook: Book?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                HStack {
                    Text("Inspector").font(Theme.small.weight(.medium)).foregroundStyle(Theme.secondaryText)
                    Spacer()
                    Button {
                        store.inspectorVisible = false
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 9))
                    }
                    .buttonStyle(.plain)
                }
                DividerLine()
                content
            }
            .padding(Theme.Spacing.md)
        }
        .background(Theme.surface)
        .sheet(item: $sessionBook) { book in
            ReadingSessionSheet(book: book).environmentObject(store)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch store.route {
        case .library:
            if let id = store.selectedBookID, let book = store.book(id: id) {
                bookInspector(book)
            } else {
                hint("选择一本书", "点击封面查看元数据、进度、推荐出处与阅读记录。")
            }
        case .calendar:
            if let occurrence = store.selectedOccurrence {
                eventInspector(occurrence)
            } else if let taskID = store.selectedTaskID, let task = store.task(id: taskID) {
                taskInspector(task)
            } else {
                hint("选择一个日程或时间块", "拖到时间轴只创建计划；实际耗时需要手动开始/结束 Activity。")
            }
        case .reflection:
            if let id = store.selectedNoteID, let note = store.note(id: id) {
                noteInspector(note)
            } else {
                hint("选择一条记录", "编辑区自动保存；手动快照会保留版本，可恢复为新版本。")
            }
        case .today:
            if let taskID = store.selectedTaskID, let task = store.task(id: taskID) {
                taskInspector(task)
            } else {
                todayInspector
            }
        case .growth:
            hint("能力证据", "证据必须链接真实对象，并写下它证明了什么、仍不确定什么。")
        case .health:
            hint("身体记录", "这里只显示记录与趋势，不给医学诊断，也不合成健康分。")
        case .insights:
            hint("派生指标", "所有数字都有分母与样本；没有 Activity 就不虚构耗时。")
        case .inbox:
            hint("整理收件箱", "转换会保留原记录与目标 ID，可撤销。")
        case .settings:
            hint("设置", "数据位置、备份、导出与 AI 授权都在这里。")
        }
    }

    private func hint(_ title: String, _ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.cardTitle)
            Text(message)
                .font(Theme.tiny)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
    }

    private func bookInspector(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                BookCoverView(title: book.title, width: 52, height: 74, image: store.coverImage(for: book))
                VStack(alignment: .leading, spacing: 3) {
                    Text(book.title).font(.system(size: 14, weight: .semibold, design: .serif)).lineLimit(3)
                    Text(book.authorLine).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                    TagChip(text: book.status.label, color: book.status == .finished ? Theme.success : Theme.accent)
                }
            }
            ProgressBar(value: book.progressFraction ?? 0)
            Text(book.progressText).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
            DividerLine()
            PropertyRow(label: "ISBN", value: book.isbn13.map { ISBN.format($0) } ?? "—")
            PropertyRow(label: "出版", value: [book.publisher, book.publishYear.map(String.init)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
            if !book.readingReason.isEmpty {
                Text(book.readingReason).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
            }
            if !book.sourceNote.isEmpty {
                Text("出处：\(book.sourceNote)").font(.system(size: 9.5)).foregroundStyle(Theme.tertiaryText)
            }
            DividerLine()
            HStack(spacing: 6) {
                Button("记录阅读") { sessionBook = book }
                    .buttonStyle(SecondaryButtonStyle())
                Menu {
                    ForEach(BookStatus.allCases, id: \.self) { status in
                        Button(status.label) { store.perform { app in try app.library.setStatus(book.id, status) } }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            Button {
                store.perform({ app in try app.library.softDelete(book.id) }, toast: "已删除，可恢复")
                store.selectedBookID = nil
            } label: {
                Text("删除书籍").font(Theme.tiny).foregroundStyle(Theme.error)
            }
            .buttonStyle(.plain)
        }
    }

    private func eventInspector(_ occurrence: EventOccurrence) -> some View {
        let event = occurrence.event
        let zone = DateUtils.zone(event.zoneID)
        return VStack(alignment: .leading, spacing: 10) {
            Text(event.title).font(Theme.cardTitle)
            PropertyRow(label: "日期", value: DateUtils.format(occurrence.start, format: "yyyy-MM-dd EEEE", zone: zone))
            PropertyRow(label: "时间", value: event.allDay ? "全天" : "\(DateUtils.format(occurrence.start, format: "HH:mm", zone: zone)) – \(DateUtils.format(occurrence.end, format: "HH:mm", zone: zone))")
            HStack {
                Text("分类").font(Theme.caption).foregroundStyle(Theme.secondaryText)
                Spacer()
                Picker("", selection: Binding(
                    get: { EventCategory(rawValue: event.category ?? "") ?? EventCategory.infer(event.title) },
                    set: { newValue in
                        store.perform { app in try app.calendar.setCategory(event.id, category: newValue) }
                        if let updated = store.todayEvents.first(where: { $0.event.id == event.id }) {
                            store.selectedOccurrence = updated
                        }
                    }
                )) {
                    ForEach(EventCategory.allCases, id: \.self) { item in
                        Text(item.label).tag(item)
                    }
                }
                .labelsHidden()
                .frame(width: 100)
            }
            PropertyRow(label: "时区", value: event.zoneID)
            if event.isRecurring {
                PropertyRow(label: "重复", value: event.recurrenceRule ?? "")
            }
            if let location = event.location, !location.isEmpty {
                PropertyRow(label: "地点", value: location)
            }
            if let notes = event.notes, !notes.isEmpty {
                Text(notes).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
            }
            Text("计划时间与实际 Activity 分开记录。")
                .font(.system(size: 9.5)).foregroundStyle(Theme.tertiaryText)
            DividerLine()
            if event.isRecurring {
                Button("删除本次") {
                    store.perform({ app in
                        try app.calendar.deleteOccurrence(eventID: event.id, occurrenceStart: occurrence.occurrenceStart)
                    }, toast: "已删除本次 occurrence，规则保留")
                    store.selectedOccurrence = nil
                }
                .buttonStyle(SecondaryButtonStyle())
                Text("删除单次只会创建取消例外，不会删除重复规则。")
                    .font(.system(size: 9)).foregroundStyle(Theme.tertiaryText)
            }
            Button {
                store.perform({ app in try app.calendar.deleteEvent(event.id) }, toast: "日程已删除，可恢复")
                store.selectedOccurrence = nil
            } label: {
                Text("删除整个日程").font(Theme.tiny).foregroundStyle(Theme.error)
            }
            .buttonStyle(.plain)
            Button("在日历中定位") {
                store.calendarAnchor = occurrence.start
                store.route = .calendar
            }
            .buttonStyle(.plain)
            .font(Theme.tiny)
            .foregroundStyle(Theme.accent)
        }
    }

    private func setDue(_ task: TaskItem, _ date: String?) {
        store.perform { app in try app.tasks.setDueDate(task.id, date) }
    }

    private func taskInspector(_ task: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(task.title).font(Theme.cardTitle)
            PropertyRow(label: "状态", value: task.status.label)
            HStack {
                Text("到期").font(Theme.caption).foregroundStyle(Theme.secondaryText)
                Spacer()
                Menu(task.dueLocalDate ?? "未设置") {
                    Button("清除") { setDue(task, nil) }
                    Button("今天") { setDue(task, store.today.value) }
                    Button("明天") { setDue(task, LocalDate(date: Date().addingTimeInterval(86400), zone: .current).value) }
                    Button("一周后") { setDue(task, LocalDate(date: Date().addingTimeInterval(7 * 86400), zone: .current).value) }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            HStack {
                Text("优先级").font(Theme.caption).foregroundStyle(Theme.secondaryText)
                Spacer()
                Picker("", selection: Binding(
                    get: { task.priority },
                    set: { value in store.perform { app in try app.tasks.setPriority(task.id, value) } }
                )) {
                    Text("普通").tag(0)
                    Text("重要").tag(1)
                    Text("最高").tag(2)
                }
                .labelsHidden()
                .frame(width: 90)
            }
            HStack {
                Text("预计").font(Theme.caption).foregroundStyle(Theme.secondaryText)
                Spacer()
                Stepper(task.estimateMinutes.map { "\($0) 分钟" } ?? "未设置", value: Binding(
                    get: { task.estimateMinutes ?? 0 },
                    set: { value in store.perform { app in try app.tasks.setEstimate(task.id, minutes: value == 0 ? nil : value) } }
                ), in: 0...480, step: 15)
                .fixedSize()
            }
            HStack {
                Text("目标").font(Theme.caption).foregroundStyle(Theme.secondaryText)
                Spacer()
                Picker("", selection: Binding(
                    get: { task.goalID ?? "" },
                    set: { newValue in
                        store.perform { app in
                            try app.tasks.setGoal(task.id, newValue.isEmpty ? nil : newValue)
                        }
                    }
                )) {
                    Text("无").tag("")
                    ForEach(store.goals) { goal in
                        Text(goal.title).tag(goal.id)
                    }
                }
                .labelsHidden()
                .frame(width: 160)
            }
            DividerLine()
            if task.isOpen {
                HStack(spacing: 8) {
                    Button("标记完成") {
                        store.perform({ app in try app.tasks.complete(task.id) }, toast: "已完成")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button("安排时间") {
                        store.sheet = .scheduleTask(taskID: task.id)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            } else if task.status == .done {
                Button("重新打开") {
                    store.perform { app in try app.tasks.reopen(task.id) }
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            Text("完成不会自动生成 Activity；实际投入需要手动记录。")
                .font(.system(size: 9.5)).foregroundStyle(Theme.tertiaryText)
            Button {
                store.perform({ app in try app.tasks.softDelete(task.id) }, toast: "已删除，可在回收站恢复")
                store.selectedTaskID = nil
            } label: {
                Text("删除任务").font(Theme.tiny).foregroundStyle(Theme.error)
            }
            .buttonStyle(.plain)
        }
    }

    private func noteInspector(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(note.displayTitle).font(.system(size: 14, weight: .semibold, design: .serif)).lineLimit(3)
            PropertyRow(label: "类型", value: note.kind.label)
            PropertyRow(label: "版本", value: "v\(note.version)")
            PropertyRow(label: "字数", value: "\(note.bodyMD.filter { !$0.isWhitespace }.count)")
            PropertyRow(label: "更新", value: DateUtils.format(note.updatedAt, format: "MM-dd HH:mm"))
            PropertyRow(label: "状态", value: note.status == "published" ? "已发布" : "草稿")
            DividerLine()
            HStack(spacing: 6) {
                Button("打开编辑器") {
                    store.route = .reflection
                }
                .buttonStyle(SecondaryButtonStyle())
                Button(note.status == "published" ? "设为草稿" : "发布") {
                    store.perform { app in try app.reflection.setPublished(note.id, published: note.status != "published") }
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            Text("删除后关联会标记悬空，恢复笔记后链接自动复活。")
                .font(.system(size: 9)).foregroundStyle(Theme.tertiaryText)
        }
    }

    private var todayInspector: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("今天").font(Theme.cardTitle)
            Text("\(store.today.value) · \(TimeZone.current.identifier)")
                .font(Theme.tiny).foregroundStyle(Theme.secondaryText)
            ForEach(store.focusItems) { item in
                if let task = item.task {
                    HStack(spacing: 6) {
                        Circle().fill(task.priority == 2 ? Theme.error : Theme.accent).frame(width: 5, height: 5)
                        Text(task.title).font(Theme.small).lineLimit(1)
                    }
                }
            }
            if store.focusItems.isEmpty {
                Text("还没有今日重点。最多选择三项。")
                    .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
            }
            DividerLine()
            Text("\(store.todayEvents.count) 个日程 · \(store.todayBlocks.count) 个时间块 · \(store.todayReadingSessions.count) 次阅读")
                .font(Theme.tiny).foregroundStyle(Theme.secondaryText)
            Button("查看完整日历") { store.route = .calendar }
                .buttonStyle(SecondaryButtonStyle())
        }
    }
}
