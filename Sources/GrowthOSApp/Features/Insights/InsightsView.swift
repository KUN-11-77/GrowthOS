import SwiftUI
import GrowthOSCore

struct InsightsView: View {
    @EnvironmentObject var store: AppStore
    @State private var report: AccumulationReport?
    @State private var range: InsightRange = .month
    @State private var snapshot: InsightsSnapshot?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                header
                if let report {
                    if report.totalReadingMinutes == 0 && report.totalWritingNotes == 0 &&
                        report.totalWorkoutDays == 0 && report.totalActivityMinutes == 0 {
                        accumulationEmpty
                    } else {
                        totals(report)
                        cumulativeChart(report)
                        ledger(report)
                        consistency(report)
                    }
                }
                periodSummary
                footnote
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 30)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Insights")
        .onAppear(perform: load)
        .onChange(of: range) { _, _ in load() }
        .onChange(of: store.revision) { _, _ in load() }
    }

    private func load() {
        guard let services = store.services else { return }
        report = services.insights.accumulation(monthsBack: 12)
        snapshot = services.insights.snapshot(range: range)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Kicker(text: "积累")
            HStack(alignment: .firstTextBaseline) {
                Text("复利账本")
                    .font(.system(size: 34, weight: .regular, design: .serif))
                Spacer()
                Text("近 12 个月")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
            }
            Text("按月累计阅读、写作、训练与活动。只统计实际记录，缺失月份不补零，也不做趋势预测。")
                .font(.system(size: 14))
                .foregroundStyle(Theme.secondaryText)
                .lineSpacing(3)
        }
    }

    private var accumulationEmpty: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("账本还没有开始")
                .font(.system(size: 26, weight: .regular, design: .serif))
            Text("最近 12 个月没有阅读、写作、训练或活动记录。先记录一次阅读或训练，累计曲线会从那里开始。")
                .font(.system(size: 13.5))
                .foregroundStyle(Theme.secondaryText)
                .lineSpacing(4)
                .frame(maxWidth: 560, alignment: .leading)
            HStack(spacing: 10) {
                Button("去 Library") { store.route = .library }
                    .buttonStyle(SecondaryButtonStyle())
                Button("去 Health") { store.route = .health }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(.vertical, 36)
        .overlay(alignment: .top) { Hairline() }
    }

    // MARK: - Totals

    private func totals(_ report: AccumulationReport) -> some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(alignment: .top, spacing: 34) {
                bigStat(String(format: "%.1f", Double(report.totalReadingMinutes) / 60), "小时", "累计阅读")
                bigStat("\(report.totalWritingNotes)", "篇", "写作笔记")
                bigStat("\(report.totalWorkoutDays)", "天", "训练（按日去重）")
                bigStat(String(format: "%.1f", Double(report.totalActivityMinutes) / 60), "小时", "活动记录")
                Spacer(minLength: 0)
            }
            .padding(.vertical, 18)
            Hairline()
        }
    }

    private func bigStat(_ value: String, _ unit: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 34, weight: .light, design: .serif))
                    .monospacedDigit()
                Text(unit)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
            }
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
        }
    }

    // MARK: - Chart

    private func cumulativeChart(_ report: AccumulationReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Kicker(text: "累计阅读 · 小时")
                Spacer()
                Text("每月累计，不插值")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
            }
            CumulativeChart(points: report.months.map(\.cumulativeReadingHours),
                            labels: report.months.map { shortLabel($0.key) })
                .frame(height: 170)
            HStack {
                Text(report.months.first?.label ?? "")
                Spacer()
                Text(report.months.last?.label ?? "")
            }
            .font(.system(size: 10))
            .foregroundStyle(Theme.tertiaryText)
        }
    }

    // MARK: - Ledger

    private func ledger(_ report: AccumulationReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Kicker(text: "月度账本")
            HStack(spacing: 0) {
                Text("月份").frame(width: 78, alignment: .leading)
                Text("本月阅读").frame(width: 82, alignment: .trailing)
                Text("累计阅读").frame(width: 82, alignment: .trailing)
                Text("文章").frame(width: 56, alignment: .trailing)
                Text("训练").frame(width: 56, alignment: .trailing)
                Text("活动").frame(width: 70, alignment: .trailing)
                Text("睡眠").frame(width: 62, alignment: .trailing)
                Spacer()
            }
            .font(.system(size: 10))
            .foregroundStyle(Theme.tertiaryText)
            .padding(.vertical, 6)

            ForEach(report.months.reversed()) { month in
                HStack(spacing: 0) {
                    Text(monthLabel(month.key))
                        .frame(width: 78, alignment: .leading)
                        .foregroundStyle(month.key == report.currentMonth?.key ? Theme.primaryText : Theme.secondaryText)
                    Text("\(month.readingMinutes) 分")
                        .frame(width: 82, alignment: .trailing)
                    Text(String(format: "%.1f h", month.cumulativeReadingHours))
                        .frame(width: 82, alignment: .trailing)
                    Text("\(month.writingNotes)")
                        .frame(width: 56, alignment: .trailing)
                    Text("\(month.workoutDays) 天")
                        .frame(width: 56, alignment: .trailing)
                    Text("\(month.activityMinutes) 分")
                        .frame(width: 70, alignment: .trailing)
                    Text("\(month.sleepNights) 晚")
                        .frame(width: 62, alignment: .trailing)
                    Spacer()
                }
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Theme.secondaryText)
                .padding(.vertical, 7)
                .background(month.key == report.currentMonth?.key ? Theme.selection.opacity(0.35) : Color.clear)
                .overlay(alignment: .bottom) { Hairline(color: Theme.separator.opacity(0.45)) }
            }
        }
    }

    // MARK: - Consistency

    private func consistency(_ report: AccumulationReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Kicker(text: "连续性")
            HStack(alignment: .firstTextBaseline, spacing: 24) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(report.activeMonths) / \(report.months.count)")
                        .font(.system(size: 24, weight: .light, design: .serif))
                        .monospacedDigit()
                    Text("有记录月份")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.tertiaryText)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(report.streakMonths)")
                        .font(.system(size: 24, weight: .light, design: .serif))
                        .monospacedDigit()
                    Text("当前连续月份")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.tertiaryText)
                }
                Spacer()
            }
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(report.months) { month in
                    let active = month.readingMinutes > 0 || month.writingNotes > 0 || month.workoutDays > 0 || month.activityMinutes > 0
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(active ? Theme.accent.opacity(0.75) : Theme.separator.opacity(0.5))
                            .frame(height: active ? 22 : 8)
                        Text(shortLabel(month.key))
                            .font(.system(size: 8))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 42, alignment: .bottom)
        }
    }

    // MARK: - Current period

    private var periodSummary: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Kicker(text: "本期")
                Spacer()
                Picker("", selection: $range) {
                    ForEach(InsightRange.allCases, id: \.self) { range in
                        Text(range.label).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)
            }
            if let snapshot {
                HStack(spacing: 26) {
                    Text("阅读 \(snapshot.readingMinutes) 分钟")
                    Text("任务 \(snapshot.taskCompletionRate.map { "\(Int($0 * 100))%" } ?? "无计划样本")（\(snapshot.completedTaskCount)/\(snapshot.plannedTaskCount)）")
                    Text("训练 \(snapshot.workoutDays) 天")
                    Text("睡眠中位数 \(snapshot.sleepMedianHours.map { String(format: "%.1f h", $0) } ?? "—")（\(snapshot.sleepNights) 晚）")
                    Spacer()
                    Button("带入周复盘") { openWeeklyReview() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.accent)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
                Text("样本 \(snapshot.sampleDays) 天 · 缺失 \(snapshot.missingDays) 天 · 阅读重叠已去重")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
        .padding(.top, 4)
    }

    private var footnote: some View {
        Text("口径：阅读=ReadingSession 合并重叠；文章=article / thinkingNote / readingNote；训练=有 Workout 的日期去重；活动=Activity；睡眠只计已记录夜晚。")
            .font(.system(size: 10))
            .foregroundStyle(Theme.tertiaryText)
            .lineSpacing(2)
            .padding(.top, 6)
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

    private func shortLabel(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let month = Int(parts[1]) else { return key }
        return "\(month)月"
    }

    private func monthLabel(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let month = Int(parts[1]) else { return key }
        return "\(month)月"
    }
}

struct CumulativeChart: View {
    let points: [Double]
    let labels: [String]
    @State private var drawn = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height - 6
            let maxValue = max(points.max() ?? 1, 1)
            ZStack(alignment: .topLeading) {
                // 基线
                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { index in
                        Rectangle()
                            .fill(Theme.separator.opacity(index == 0 ? 0.7 : 0.35))
                            .frame(height: 1)
                        if index < 3 { Spacer() }
                    }
                }
                .frame(height: h)

                if points.count > 1 {
                    let step = w / CGFloat(points.count - 1)
                    let coords = points.enumerated().map { index, value in
                        CGPoint(x: CGFloat(index) * step, y: h - CGFloat(value / maxValue) * h)
                    }
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: h))
                        for point in coords { path.addLine(to: point) }
                        path.addLine(to: CGPoint(x: w, y: h))
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [Theme.accent.opacity(0.18), Theme.accent.opacity(0.01)],
                                         startPoint: .top, endPoint: .bottom))
                    .opacity(drawn ? 1 : 0)

                    Path { path in
                        path.move(to: coords[0])
                        for point in coords.dropFirst() { path.addLine(to: point) }
                    }
                    .trim(from: 0, to: drawn ? 1 : 0)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))

                    ForEach(Array(coords.enumerated()), id: \.offset) { _, point in
                        Circle()
                            .fill(Theme.canvas)
                            .overlay(Circle().stroke(Theme.accent, lineWidth: 1))
                            .frame(width: 5, height: 5)
                            .position(point)
                    }
                }

                Text(String(format: "%.0f h", maxValue))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Theme.tertiaryText)
                    .offset(x: 2, y: -12)
            }
        }
        .onAppear {
            drawn = false
            withAnimation(.easeOut(duration: 0.85)) { drawn = true }
        }
    }
}
