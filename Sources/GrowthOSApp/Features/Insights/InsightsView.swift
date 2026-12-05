import SwiftUI
import GrowthOSCore

struct InsightsView: View {
    @EnvironmentObject var store: AppStore
    @State private var range: InsightRange = .week
    @State private var snapshot: InsightsSnapshot?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                header
                if let snapshot {
                    sampleBanner(snapshot)
                    HStack(alignment: .top, spacing: Theme.Spacing.md) {
                        metricCard(title: "任务完成率", value: snapshot.taskCompletionRate.map { "\(Int($0 * 100))%" } ?? "无计划样本",
                                   note: snapshot.plannedTaskCount == 0 ? "期间没有带到期日的计划任务，不显示 0%" : "\(snapshot.completedTaskCount) / \(snapshot.plannedTaskCount) 项计划任务",
                                   detail: "分母只含期间计划完成的任务；完成不推定按计划执行。")
                        metricCard(title: "阅读时长", value: "\(snapshot.readingMinutes) 分钟",
                                   note: "重叠会话已合并去重", detail: "只统计实际 ReadingSession；计划阅读不算。")
                        metricCard(title: "读完书籍", value: "\(snapshot.booksFinished) 本",
                                   note: "按阅读周期结束日", detail: "重读会新建 cycle，不覆盖历史。")
                    }
                    HStack(alignment: .top, spacing: Theme.Spacing.md) {
                        metricCard(title: "写作", value: "\(snapshot.writingPublished) 发布",
                                   note: "\(snapshot.writingDrafts) 篇草稿", detail: "仅统计标记为 published 的 Note 计入发布作品。")
                        metricCard(title: "训练", value: "\(snapshot.workoutDays) 天",
                                   note: "按有训练的日期去重", detail: "同一天多次训练只算一天。")
                        metricCard(title: "睡眠中位数", value: snapshot.sleepMedianHours.map { String(format: "%.1f h", $0) } ?? "—",
                                   note: "记录 \(snapshot.sleepNights) 晚", detail: "只基于已记录夜晚；缺失不当 0。")
                    }
                    timeAllocation(snapshot)
                    inputOutput(snapshot)
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(Theme.Spacing.lg)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Insights")
        .onAppear(perform: load)
        .onChange(of: range) { _, _ in load() }
        .onChange(of: store.revision) { _, _ in load() }
    }

    private func load() {
        snapshot = store.services?.insights.snapshot(range: range)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text("结构性观察，不是成就排行榜").font(Theme.title)
                Text("每个数字都标明分母与样本；图表帮助理解，而不是增加焦虑。")
                    .font(Theme.small).foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            Picker("", selection: $range) {
                ForEach(InsightRange.allCases, id: \.self) { range in
                    Text(range.label).tag(range)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)
        }
    }

    private func sampleBanner(_ snapshot: InsightsSnapshot) -> some View {
        HStack(spacing: 16) {
            Label("\(snapshot.rangeLabel)", systemImage: "calendar")
            Label("样本 \(snapshot.sampleDays) 天", systemImage: "checkmark.circle")
            Label("缺失 \(snapshot.missingDays) 天", systemImage: "questionmark.circle")
            Spacer()
            Button("把事实卡带入周复盘") {
                openWeeklyReview()
            }
            .buttonStyle(SecondaryButtonStyle())
        }
        .font(Theme.tiny)
        .foregroundStyle(Theme.secondaryText)
    }

    private func openWeeklyReview() {
        let weekStart = DateUtils.localDateString(DateUtils.weekInterval(containing: Date(), zone: .current).start, zone: .current)
        let note = store.performValue { app in
            try app.reflection.journalEntry(kind: .weeklyReview, localDate: weekStart)
        }
        if let note {
            store.selectedNoteID = note.id
            store.route = .reflection
        }
    }

    private func metricCard(title: String, value: String, note: String, detail: String) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(title).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                    Spacer()
                    Image(systemName: "info.circle")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                        .help(detail)
                }
                Text(value).font(.system(size: 23, weight: .semibold, design: .rounded)).monospacedDigit()
                Text(note).font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func timeAllocation(_ snapshot: InsightsSnapshot) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("时间分配").font(Theme.section)
                    Text("依据 Activity · 未记录不虚构")
                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                    Spacer()
                    Text("\(snapshot.timeAllocation.reduce(0) { $0 + $1.sampleCount }) 条活动记录")
                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                }
                if snapshot.timeAllocation.isEmpty {
                    Text("这个区间没有 Activity 记录。GrowthOS 不会把计划时间当成实际投入，也不会补零。")
                        .font(Theme.small)
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.vertical, 10)
                } else {
                    let maxValue = snapshot.timeAllocation.map(\.value).max() ?? 1
                    ForEach(snapshot.timeAllocation) { bucket in
                        HStack(spacing: 10) {
                            Text(bucket.label).font(Theme.small).frame(width: 90, alignment: .leading)
                            GeometryReader { geo in
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(Theme.accent.opacity(0.65))
                                    .frame(width: max(2, geo.size.width * bucket.value / maxValue), height: 12)
                            }
                            .frame(height: 12)
                            Text("\(Int(bucket.value)) 分").font(Theme.tiny).frame(width: 60, alignment: .trailing)
                            Text("\(bucket.sampleCount) 条").font(.system(size: 10)).foregroundStyle(Theme.tertiaryText).frame(width: 44, alignment: .trailing)
                        }
                    }
                }
            }
        }
    }

    private func inputOutput(_ snapshot: InsightsSnapshot) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("输入 → 输出").font(Theme.section)
                    Spacer()
                    Text("\(snapshot.inputOutputPairs) 组关联").font(Theme.small).foregroundStyle(Theme.accent)
                }
                Text("这里只展示对象之间「某输入关联某输出」的关系，不宣称阅读导致了写作，也不把相关性解释为因果。")
                    .font(Theme.tiny)
                    .foregroundStyle(Theme.secondaryText)
                Text("关联在笔记、书籍、决策之间由你显式建立；AI 不会自动创建。")
                    .font(Theme.tiny)
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
    }
}
