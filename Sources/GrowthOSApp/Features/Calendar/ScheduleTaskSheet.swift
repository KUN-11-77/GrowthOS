import SwiftUI
import GrowthOSCore

struct ScheduleTaskSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let taskID: String

    @State private var start: Date
    @State private var duration = 60

    init(taskID: String) {
        self.taskID = taskID
        let base = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
        let rounded = Calendar.current.date(bySetting: .minute, value: 0, of: base) ?? base
        _start = State(initialValue: rounded)
    }

    private var task: TaskItem? { store.tasks.first { $0.id == taskID } }
    private var end: Date { start.addingTimeInterval(TimeInterval(duration * 60)) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "安排时间", subtitle: task?.title ?? "任务")

            HStack(spacing: 12) {
                DatePicker("日期", selection: $start, displayedComponents: .date)
                DatePicker("开始", selection: $start, displayedComponents: .hourAndMinute)
            }

            HStack(spacing: 12) {
                FieldLabel(text: "时长")
                Picker("", selection: $duration) {
                    Text("30 分钟").tag(30)
                    Text("45 分钟").tag(45)
                    Text("1 小时").tag(60)
                    Text("1.5 小时").tag(90)
                    Text("2 小时").tag(120)
                    Text("3 小时").tag(180)
                }
                .labelsHidden()
                .frame(width: 140)
                Spacer()
                Text("结束 \(DateUtils.format(end, format: "HH:mm"))")
                    .font(Theme.caption)
                    .foregroundStyle(Theme.secondaryText)
            }

            Text("只创建计划时间块，不改变任务到期日，也不会标记完成。")
                .font(Theme.caption)
                .foregroundStyle(Theme.tertiaryText)

            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("加入日历") {
                    let label = "\(DateUtils.format(start, format: "M月d日 HH:mm"))–\(DateUtils.format(end, format: "HH:mm"))"
                    store.perform({ app in
                        _ = try app.calendar.createBlock(taskID: taskID, start: start, end: end)
                    }, toast: "已安排 \(label)")
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(task == nil || end <= start)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 520, height: 330)
    }
}
