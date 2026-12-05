import SwiftUI
import GrowthOSCore

struct HealthView: View {
    @EnvironmentObject var store: AppStore
    @State private var showWorkout = false
    @State private var showSleep = false
    @State private var editingSleep: SleepRecord?

    private var stats7: (median: Double?, nights: Int, missing: Int) {
        store.services?.health.sleepStats(days: 7) ?? (nil, 0, 7)
    }

    private var workoutDays7: Int {
        let (start, end) = DateUtils.weekInterval(containing: Date(), zone: .current)
        return store.services?.health.workoutDayCount(from: start, to: end) ?? 0
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text("身体").font(Theme.serifDisplay)
                            InfoTip(text: "只显示记录与趋势，不提供医学诊断。")
                        }
                        Text("训练、睡眠与精力")
                            .font(Theme.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    summary
                    if geo.size.width > 1000 {
                        HStack(alignment: .top, spacing: Theme.Spacing.lg) {
                            workoutColumn
                            sleepColumn
                        }
                    } else {
                        VStack(spacing: Theme.Spacing.lg) {
                            workoutColumn
                            sleepColumn
                        }
                    }
                }
                .padding(Theme.Spacing.lg)
                .frame(maxWidth: 1200)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Health")
        .sheet(isPresented: $showWorkout) {
            AddWorkoutSheet().environmentObject(store)
        }
        .sheet(isPresented: $showSleep) {
            AddSleepSheet().environmentObject(store)
        }
        .sheet(item: $editingSleep) { record in
            EditSleepSheet(record: record).environmentObject(store)
        }
    }

    private var summary: some View {
        HStack(spacing: 12) {
            summaryCard(title: "本周训练", value: "\(workoutDays7)", unit: "天", note: "按有训练的日期去重")
            summaryCard(title: "7 天睡眠中位数", value: stats7.median.map { String(format: "%.1f", $0) } ?? "—", unit: "小时", note: "记录 \(stats7.nights) 晚 · 缺失 \(stats7.missing) 晚")
            summaryCard(title: "最近主观精力", value: store.latestSleep?.energy.map(String.init) ?? "—", unit: "/5", note: store.latestSleep.map { DateUtils.format($0.wakeAt, format: "M月d日") } ?? "尚未记录")
            if let latest = store.latestSleep {
                summaryCard(title: "最近入睡", value: DateUtils.format(latest.sleepAt, format: "HH:mm"), unit: "", note: "起床 \(DateUtils.format(latest.wakeAt, format: "HH:mm"))")
            }
        }
    }

    private func summaryCard(title: String, value: String, unit: String, note: String) -> some View {
        Card(padding: Theme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text(value).font(.system(size: 26, weight: .semibold)).monospacedDigit()
                    Text(unit).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                }
                Text(note).font(Theme.caption).foregroundStyle(Theme.tertiaryText).lineLimit(1)
            }
        }
    }

    private var workoutColumn: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                Text("训练记录").font(Theme.section)
                Spacer()
                Button {
                    showWorkout = true
                } label: {
                    Label("记录训练", systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            if store.workouts.isEmpty {
                EmptyStateView(title: "还没有训练记录", message: "记录类型、时长与动作组。",
                               actionTitle: "记录第一次训练") { showWorkout = true }
                    .frame(height: 260)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.large))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.large).stroke(Theme.separator))
            } else {
                ForEach(store.workouts.prefix(30)) { workout in
                    workoutCard(workout)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func workoutCard(_ workout: WorkoutRecord) -> some View {
        Card(padding: Theme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(workout.type).font(Theme.cardTitle)
                    Text(workout.localDate).font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                    Spacer()
                    if let intensity = workout.intensity {
                        TagChip(text: "强度 \(intensity)/5", color: intensity >= 4 ? Theme.warning : Theme.secondaryText)
                    }
                    if let duration = workout.durationMinutes {
                        Text("\(duration) 分钟").font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                    }
                }
                if workout.sets.isEmpty {
                    Text("未记录动作组").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                } else {
                    Text(workout.sets.map { "\($0.exerciseName) \($0.summary)" }.joined(separator: "  ·  "))
                        .font(Theme.tiny)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(3)
                    if workout.volumeKg > 0 {
                        Text("训练量 \(Int(workout.volumeKg)) kg").font(.system(size: 10.5)).foregroundStyle(Theme.tertiaryText)
                    }
                }
                if !workout.notes.isEmpty {
                    Text(workout.notes).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .contextMenu {
            Button("删除记录") { store.perform { app in try app.health.deleteWorkout(workout.id) } }
        }
    }

    private var sleepColumn: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                Text("睡眠").font(Theme.section)
                Spacer()
                Button {
                    showSleep = true
                } label: {
                    Label("记录睡眠", systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("最近 14 晚").font(Theme.small)
                        Spacer()
                        Text("虚线柱 = 缺失记录，不当作 0 小时")
                            .font(.system(size: 9)).foregroundStyle(Theme.tertiaryText)
                    }
                    SleepBarChart(records: store.sleepRecords)
                        .frame(height: 120)
                }
            }

            if store.sleepRecords.isEmpty {
                EmptyStateView(title: "还没有睡眠记录", message: "记录入睡与起床时刻。",
                               actionTitle: "记录睡眠") { showSleep = true }
                    .frame(height: 240)
            } else {
                ForEach(store.sleepRecords.prefix(20)) { record in
                    sleepRow(record)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func sleepRow(_ record: SleepRecord) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(String(format: "%.1f 小时", record.hours))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                    TagChip(text: record.kind == .nap ? "午睡" : "夜间")
                }
                Text("\(DateUtils.format(record.sleepAt, format: "M-d HH:mm")) → \(DateUtils.format(record.wakeAt, format: "M-d HH:mm"))")
                    .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
            }
            Spacer()
            if let quality = record.quality {
                Text("质量 \(quality)/5").font(Theme.tiny).foregroundStyle(Theme.secondaryText)
            }
            if let energy = record.energy {
                Text("精力 \(energy)/5").font(Theme.tiny).foregroundStyle(Theme.secondaryText)
            }
            Button("修正") { editingSleep = record }
                .buttonStyle(.plain)
                .font(Theme.tiny)
                .foregroundStyle(Theme.accent)
        }
        .padding(9)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.separator, lineWidth: 1))
    }
}

struct SleepBarChart: View {
    let records: [SleepRecord]
    private let days = 14

    var body: some View {
        GeometryReader { geo in
            let dates = (0..<days).map { Calendar.current.date(byAdding: .day, value: -($0), to: Date())! }.reversed()
            let hours = Dictionary(grouping: records.filter { $0.kind == .night }, by: { DateUtils.localDateString($0.wakeAt, zone: .current) })
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(dates), id: \.self) { day in
                    let key = DateUtils.localDateString(day, zone: .current)
                    let value = hours[key]?.reduce(0.0) { $0 + $1.hours } ?? 0
                    let has = hours[key] != nil
                    VStack(spacing: 2) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 2).fill(Theme.separator.opacity(0.4))
                            if has {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(value >= 7 ? Theme.success : Theme.warning)
                                    .frame(height: max(3, min(1, value / 10) * (geo.size.height - 18)))
                            } else {
                                RoundedRectangle(cornerRadius: 2)
                                    .stroke(Theme.tertiaryText.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                                    .frame(height: geo.size.height - 18)
                            }
                        }
                        Text(has ? String(format: "%.0f", value) : "—")
                            .font(.system(size: 7.5, design: .monospaced))
                            .foregroundStyle(Theme.tertiaryText)
                        Text(DateUtils.format(day, format: "d"))
                            .font(.system(size: 8))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: - Add workout

struct AddWorkoutSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    struct Row: Identifiable {
        let id = UUID()
        var name = ""
        var sets = 3
        var reps = 8
        var weight = ""
    }

    @State private var type = "力量训练"
    @State private var date = Date()
    @State private var duration = 45
    @State private var intensity = 3
    @State private var notes = ""
    @State private var rows: [Row] = [Row()]
    @State private var templateID: String?

    private var templates: [WorkoutTemplate] { store.services?.health.templates() ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "记录训练", subtitle: "从最近一次训练或模板开始；重量与次数不会自动标记完成。")

            HStack(spacing: 12) {
                Picker("类型", selection: $type) {
                    Text("力量训练").tag("力量训练")
                    Text("有氧").tag("有氧")
                    Text("灵活性").tag("灵活性")
                    Text("其他").tag("其他")
                }
                .frame(width: 150)
                DatePicker("", selection: $date, displayedComponents: .date).labelsHidden()
                Stepper("\(duration) 分钟", value: $duration, in: 5...300, step: 5)
            }
            .font(Theme.small)

            HStack {
                Text("主观强度").font(Theme.small)
                Picker("", selection: $intensity) {
                    ForEach(1...5, id: \.self) { value in
                        Text("\(value)").tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)
                Menu("从模板开始") {
                    ForEach(templates) { template in
                        Button(template.name) { apply(template) }
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("动作").font(Theme.tiny).frame(width: 160, alignment: .leading)
                    Text("组数").font(Theme.tiny).frame(width: 46)
                    Text("次数").font(Theme.tiny).frame(width: 46)
                    Text("重量 kg").font(Theme.tiny).frame(width: 80)
                    Spacer()
                }
                ForEach($rows) { $row in
                    HStack {
                        TextField("动作", text: $row.name).textFieldStyle(.roundedBorder).frame(width: 160)
                        Stepper("\(row.sets)", value: $row.sets, in: 1...12).frame(width: 46)
                        Stepper("\(row.reps)", value: $row.reps, in: 1...100).frame(width: 46)
                        TextField("—", text: $row.weight).textFieldStyle(.roundedBorder).frame(width: 80)
                        Button {
                            rows.removeAll { $0.id == row.id }
                        } label: {
                            Image(systemName: "minus.circle").foregroundStyle(Theme.tertiaryText)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                }
                Button {
                    rows.append(Row())
                } label: {
                    Label("添加动作", systemImage: "plus").font(Theme.tiny)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
            }

            TextField("备注", text: $notes).textFieldStyle(.roundedBorder)

            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存训练") {
                    let inputs = rows.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }.flatMap { row -> [ExerciseSetInput] in
                        let weight = Double(row.weight)
                        return (0..<row.sets).map { index in
                            ExerciseSetInput(exerciseName: row.name, setIndex: index, weightKg: weight, reps: row.reps, unit: weight == nil ? "count" : "kg")
                        }
                    }
                    store.perform({ app in
                        _ = try app.health.addWorkout(type: type, localDate: LocalDate(date: date, zone: .current).value,
                                                      durationMinutes: duration, intensity: intensity, notes: notes, sets: inputs)
                    }, toast: "训练已记录")
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 640, height: 560)
    }

    private func apply(_ template: WorkoutTemplate) {
        type = template.type == "strength" ? "力量训练" : (template.type == "cardio" ? "有氧" : "灵活性")
        guard let data = template.itemsJSON.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let list = object as? [[String: Any]] else { return }
        rows = list.map { item in
            Row(name: item["name"] as? String ?? "", sets: item["sets"] as? Int ?? 1,
                reps: item["reps"] as? Int ?? 8, weight: "")
        }
        if rows.isEmpty { rows = [Row()] }
    }
}

// MARK: - Sleep sheets

struct AddSleepSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var sleepAt: Date
    @State private var wakeAt: Date
    @State private var quality = 3
    @State private var energy = 3
    @State private var kind: SleepKind = .night
    @State private var manualMinutes = ""
    @State private var reason = ""

    init() {
        let now = Date()
        let wake = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: now) ?? now
        let sleep = Calendar.current.date(byAdding: .hour, value: -8, to: wake) ?? now
        _sleepAt = State(initialValue: sleep)
        _wakeAt = State(initialValue: wake)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "记录睡眠", subtitle: "允许跨午夜；缺失夜晚不补零。")

            Picker("类型", selection: $kind) {
                Text("夜间睡眠").tag(SleepKind.night)
                Text("午睡").tag(SleepKind.nap)
            }
            .pickerStyle(.segmented)
            .frame(width: 200)

            HStack(spacing: 12) {
                DatePicker("入睡日期", selection: $sleepAt, displayedComponents: .date)
                DatePicker("时间", selection: $sleepAt, displayedComponents: .hourAndMinute)
            }
            HStack(spacing: 12) {
                DatePicker("起床日期", selection: $wakeAt, displayedComponents: .date)
                DatePicker("时间", selection: $wakeAt, displayedComponents: .hourAndMinute)
            }
            if wakeAt <= sleepAt {
                Text("起床时间必须晚于入睡时间").font(Theme.tiny).foregroundStyle(Theme.error)
            }
            if wakeAt.timeIntervalSince(sleepAt) > 18 * 3600 {
                Text("这段记录超过 18 小时，请检查是否填错日期。").font(Theme.tiny).foregroundStyle(Theme.warning)
            }

            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 2) {
                    FieldLabel(text: "主观睡眠质量")
                    Picker("", selection: $quality) {
                        ForEach(1...5, id: \.self) { value in Text("\(value)").tag(value) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 180)
                }
                VStack(alignment: .leading, spacing: 2) {
                    FieldLabel(text: "起床后精力")
                    Picker("", selection: $energy) {
                        ForEach(1...5, id: \.self) { value in Text("\(value)").tag(value) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 180)
                }
            }

            HStack {
                TextField("手动修正时长（分钟，可选）", text: $manualMinutes).textFieldStyle(.roundedBorder).frame(width: 220)
                TextField("修正原因", text: $reason).textFieldStyle(.roundedBorder)
            }

            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") {
                    store.perform({ app in
                        _ = try app.health.addSleep(sleepAt: sleepAt, wakeAt: wakeAt, quality: quality, energy: energy,
                                                    kind: kind, manualDurationMinutes: Int(manualMinutes), correctionReason: reason)
                    }, toast: "睡眠已记录")
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(wakeAt <= sleepAt)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 580, height: 500)
    }
}

struct EditSleepSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let record: SleepRecord

    @State private var wakeAt: Date
    @State private var quality: Int
    @State private var energy: Int
    @State private var manualMinutes: String
    @State private var reason: String

    init(record: SleepRecord) {
        self.record = record
        _wakeAt = State(initialValue: record.wakeAt)
        _quality = State(initialValue: record.quality ?? 3)
        _energy = State(initialValue: record.energy ?? 3)
        _manualMinutes = State(initialValue: record.manualDurationMinutes.map(String.init) ?? "")
        _reason = State(initialValue: record.correctionReason)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "修正睡眠记录", subtitle: "保留修改时间与原因，不覆盖原始事实。")
            HStack(spacing: 12) {
                DatePicker("起床日期", selection: $wakeAt, displayedComponents: .date)
                DatePicker("时间", selection: $wakeAt, displayedComponents: .hourAndMinute)
            }
            HStack {
                Stepper("质量 \(quality)/5", value: $quality, in: 1...5)
                Stepper("精力 \(energy)/5", value: $energy, in: 1...5)
            }
            TextField("手动时长（分钟）", text: $manualMinutes).textFieldStyle(.roundedBorder)
            TextField("修正原因", text: $reason).textFieldStyle(.roundedBorder)
            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存修正") {
                    store.perform({ app in
                        try app.health.updateSleep(record.id, wakeAt: wakeAt, quality: quality, energy: energy,
                                                   manualMinutes: Int(manualMinutes), reason: reason)
                    }, toast: "已修正并保留原因")
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(wakeAt <= record.sleepAt)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 520, height: 380)
    }
}
