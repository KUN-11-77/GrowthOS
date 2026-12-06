import SwiftUI
import GrowthOSCore

struct GrowthView: View {
    @EnvironmentObject var store: AppStore
    @State private var selectedCapability: Capability?
    @State private var showGoalSheet = false
    @State private var evidenceTarget: Capability?
    @State private var showEvidenceSheet = false
    @State private var showAnalysis = false
    @State private var taskGoal: GrowthGoal?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                intro
                seasonSection
                capabilitiesGrid
                projectsSection
                goalsSection
            }
            .padding(Theme.Spacing.lg)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Growth")
        .sheet(item: $selectedCapability) { capability in
            CapabilityDetailSheet(capabilityID: capability.id) { target in
                evidenceTarget = target
                showEvidenceSheet = true
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showGoalSheet) {
            CreateGoalSheet().environmentObject(store)
        }
        .sheet(isPresented: $showEvidenceSheet) {
            if let evidenceTarget {
                AddEvidenceSheet(capability: evidenceTarget).environmentObject(store)
            }
        }
        .sheet(isPresented: $showAnalysis) {
            GrowthAnalysisSheet().environmentObject(store)
        }
        .sheet(item: $taskGoal) { goal in
            NewTaskSheet(initialGoalID: goal.id).environmentObject(store)
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Kicker(text: "能力档案")
                    Text("证据与轨迹")
                        .font(.system(size: 30, weight: .regular, design: .serif))
                }
                Spacer()
                Button {
                    showAnalysis = true
                } label: {
                    Label("AI 分析", systemImage: "sparkles")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            HStack(spacing: 20) {
                Text("\(store.capabilities.filter(\.isActive).count) 项能力")
                Text("\(totalEvidence) 条证据")
                Text("\(store.goals.filter { $0.status == .active }.count) 个进行中目标")
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.tertiaryText)
        }
        .padding(.bottom, 4)
    }

    private var totalEvidence: Int {
        store.capabilities.reduce(0) { sum, capability in
            sum + (store.services?.growth.evidenceCount(capabilityID: capability.id) ?? 0)
        }
    }

    private var seasonSection: some View {
        Group {
            if let title = store.services?.settings.string("current_season"), !title.isEmpty {
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Kicker(text: "当前阶段")
                        Text(title)
                            .font(.system(size: 26, weight: .regular, design: .serif))
                        if let main = store.services?.settings.string("current_season_main") {
                            Text(main)
                                .font(Theme.small)
                                .foregroundStyle(Theme.secondaryText)
                                .lineSpacing(3)
                                .lineLimit(3)
                        }
                    }
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 4) {
                        if let end = store.services?.settings.string("current_season_end") {
                            Text("复查 \(end)").font(Theme.caption).foregroundStyle(Theme.tertiaryText)
                        }
                        if let secondary = store.services?.settings.string("current_season_secondary") {
                            Text("辅助：\(secondary)").font(Theme.caption).foregroundStyle(Theme.tertiaryText).lineLimit(2)
                        }
                    }
                }
                .padding(16)
                .background(Theme.surfaceAlt.opacity(0.45), in: RoundedRectangle(cornerRadius: Theme.Radius.large))
            }
        }
    }

    private var projectNotes: [Note] {
        store.notes.filter { $0.kind == .projectRetro || $0.title.contains("项目档案") }
    }

    private var projectsSection: some View {
        Group {
            if !projectNotes.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Kicker(text: "项目档案")
                    VStack(spacing: 0) {
                        ForEach(projectNotes) { note in
                            Button {
                                store.selectedNoteID = note.id
                                store.route = .reflection
                            } label: {
                                HStack(alignment: .center, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(note.displayTitle)
                                            .font(.system(size: 17, weight: .regular, design: .serif))
                                            .lineLimit(1)
                                        Text(note.kind.label)
                                            .font(Theme.caption)
                                            .foregroundStyle(Theme.secondaryText)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 9))
                                        .foregroundStyle(Theme.tertiaryText)
                                }
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Hairline()
                        }
                    }
                }
            }
        }
    }

    private var supportNames: Set<String> { ["阅读学习", "身心基础"] }
    private func isSupport(_ capability: Capability) -> Bool {
        capability.layer == "support" || supportNames.contains(capability.name)
    }

    private var capabilitiesGrid: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            capabilityGroup(title: "核心能力", items: store.capabilities.filter { !isSupport($0) })
            capabilityGroup(title: "长期支撑", items: store.capabilities.filter { isSupport($0) })
        }
    }

    private func capabilityGroup(title: String, items: [Capability]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Kicker(text: title)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 12)], spacing: 12) {
                ForEach(items.filter(\.isActive)) { capability in
                let evidence = store.services?.growth.evidence(capabilityID: capability.id) ?? []
                Button {
                    selectedCapability = capability
                } label: {
                    Card {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(capability.name)
                                    .font(.system(size: 18, weight: .regular, design: .serif))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(evidence.count) 证据")
                                    .font(Theme.caption)
                                    .foregroundStyle(Theme.tertiaryText)
                            }
                            if let latest = evidence.first {
                                Text(latest.objectTitle)
                                    .font(Theme.small)
                                    .foregroundStyle(Theme.secondaryText)
                                    .lineLimit(1)
                                Text(DateUtils.format(latest.observedAt, format: "M月d日"))
                                    .font(Theme.caption)
                                    .foregroundStyle(Theme.tertiaryText)
                            } else {
                                Text("暂无证据")
                                    .font(Theme.caption)
                                    .foregroundStyle(Theme.tertiaryText)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
    }

    private var goalsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                SectionTitle(text: "目标")
                Spacer()
                Button {
                    showGoalSheet = true
                } label: {
                    Label("新建目标", systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            if store.goals.isEmpty {
                EmptyStateView(title: "还没有长期目标",
                               message: "写方向、结果与复查日；项目细节留给 Research OS。",
                               actionTitle: "创建第一个目标") { showGoalSheet = true }
                    .frame(height: 220)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.large))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.large).stroke(Theme.separator))
            } else {
                ForEach(store.goals) { goal in
                    Card(padding: Theme.Spacing.sm) {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(goal.title).font(Theme.cardTitle)
                                    TagChip(text: goal.status.label, color: goal.status == .achieved ? Theme.success : Theme.accent)
                                }
                                if !goal.outcome.isEmpty {
                                    Text(goal.outcome).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                                }
                                HStack(spacing: 10) {
                                    if let start = goal.startDate, let end = goal.endDate {
                                        Text("\(start) → \(end)")
                                    }
                                    if let review = goal.reviewDate {
                                        Text("复查 \(review)")
                                    }
                                    Text("关联任务 \(store.services?.growth.linkedTaskCount(goalID: goal.id) ?? 0)")
                                    Button("添加任务") { taskGoal = goal }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 10))
                                        .foregroundStyle(Theme.accent)
                                }
                                .font(.system(size: 9.5))
                                .foregroundStyle(Theme.tertiaryText)
                            }
                            Spacer()
                            Menu {
                                ForEach(GoalStatus.allCases, id: \.self) { status in
                                    Button(status.label) {
                                        store.perform { app in try app.growth.setGoalStatus(goal.id, status) }
                                    }
                                }
                                Divider()
                                Button("删除") { store.perform { app in try app.growth.deleteGoal(goal.id) } }
                            } label: {
                                Image(systemName: "ellipsis.circle").foregroundStyle(Theme.secondaryText)
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Capability detail

struct CapabilityDetailSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let capabilityID: String
    var addEvidence: (Capability) -> Void

    private var capability: Capability? { store.capabilities.first { $0.id == capabilityID } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let capability {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(capability.name).font(.system(size: 21, weight: .semibold, design: .serif))
                        Text("能力档案 · 长期证据").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                    }
                    Spacer()
                    Button("停用（证据保留）") {
                        store.perform({ app in try app.growth.setCapabilityActive(capability.id, active: false) }, toast: "已停用，证据不会删除")
                        dismiss()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
                }
                .padding(Theme.Spacing.lg)

                DividerLine()

                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                        Card {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("定义").font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                                Text(capability.definition).font(Theme.body)
                                if !capability.subskills.isEmpty {
                                    PropertyRow(label: "子能力", value: capability.subskills)
                                }
                                if !capability.practiceMethods.isEmpty {
                                    PropertyRow(label: "训练方式", value: capability.practiceMethods)
                                }
                                if !capability.reviewPrompt.isEmpty {
                                    PropertyRow(label: "复盘问题", value: capability.reviewPrompt)
                                }
                                if !capability.evidencePolicy.isEmpty {
                                    Text(capability.evidencePolicy)
                                        .font(Theme.tiny)
                                        .foregroundStyle(Theme.tertiaryText)
                                }
                            }
                        }

                        HStack {
                            SectionTitle(text: "证据时间线")
                            Spacer()
                            Button {
                                addEvidence(capability)
                                dismiss()
                            } label: {
                                Label("添加证据", systemImage: "plus")
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }

                        let evidence = store.services?.growth.evidence(capabilityID: capability.id) ?? []
                        if evidence.isEmpty {
                            Text("还没有证据。从一条笔记、一次决策或一次复盘开始。")
                                .font(Theme.small).foregroundStyle(Theme.tertiaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(Theme.Spacing.md)
                                .background(Theme.surfaceAlt.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                        } else {
                            ForEach(evidence) { link in
                                HStack(alignment: .top, spacing: 10) {
                                    VStack(spacing: 0) {
                                        Circle().fill(Theme.accent).frame(width: 7, height: 7)
                                        Rectangle().fill(Theme.separator).frame(width: 1)
                                    }
                                    .padding(.top, 5)
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(link.objectTitle).font(Theme.cardTitle)
                                            Text(link.objectType).font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
                                            Spacer()
                                            Text(DateUtils.format(link.observedAt, format: "yyyy-MM-dd")).font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                                        }
                                        Text(link.userExplanation).font(Theme.small).foregroundStyle(Theme.primaryText)
                                        if !link.confidenceText.isEmpty {
                                            Text("不确定：\(link.confidenceText)").font(Theme.tiny).foregroundStyle(Theme.warning)
                                        }
                                    }
                                }
                                .padding(.bottom, 8)
                                .contextMenu {
                                    Button("移除证据") { store.perform { app in try app.growth.removeEvidence(link.id) } }
                                }
                            }
                        }
                    }
                    .padding(Theme.Spacing.lg)
                }
            }
        }
        .frame(width: 720, height: 640)
    }
}

// MARK: - Add evidence

struct AddEvidenceSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let capability: Capability

    @State private var objectType: ObjectType = .note
    @State private var objectID: String?
    @State private var explanation = ""
    @State private var confidence = ""
    @State private var observedAt = Date()

    private struct Option: Identifiable {
        let id: String
        let title: String
        let subtitle: String
    }

    private var options: [Option] {
        switch objectType {
        case .note:
            return store.notes.map { Option(id: $0.id, title: $0.displayTitle, subtitle: $0.kind.label) }
        case .book:
            return store.books.map { Option(id: $0.id, title: $0.title, subtitle: $0.authorLine) }
        case .task:
            return store.tasks.map { Option(id: $0.id, title: $0.title, subtitle: $0.status.label) }
        case .workout:
            return store.workouts.map { Option(id: $0.id, title: $0.type, subtitle: $0.localDate) }
        case .decision:
            return store.decisions.map { Option(id: $0.id, title: $0.question, subtitle: "决策") }
        case .goal:
            return store.goals.map { Option(id: $0.id, title: $0.title, subtitle: "目标") }
        default:
            return []
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "添加证据 · \(capability.name)", subtitle: "证据必须指向真实对象，并写下它证明了什么、仍不确定什么。")

            HStack(spacing: 12) {
                Picker("对象类型", selection: $objectType) {
                    Text("笔记").tag(ObjectType.note)
                    Text("书籍").tag(ObjectType.book)
                    Text("任务").tag(ObjectType.task)
                    Text("训练").tag(ObjectType.workout)
                    Text("决策").tag(ObjectType.decision)
                    Text("目标").tag(ObjectType.goal)
                }
                .frame(width: 240)
                DatePicker("", selection: $observedAt, displayedComponents: .date).labelsHidden()
            }

            Picker("对象", selection: $objectID) {
                Text("选择对象").tag(String?.none)
                ForEach(options) { option in
                    Text(option.title).tag(String?.some(option.id))
                }
            }
            .labelsHidden()
            .frame(maxWidth: 420, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                FieldLabel(text: "它证明了什么 / 仍不确定什么")
                TextEditor(text: $explanation)
                    .frame(height: 120)
                    .padding(6)
                    .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 6))
            }
            TextField("不确定之处（可选）", text: $confidence).textFieldStyle(.roundedBorder)

            Spacer()
            HStack {
                Text("证据 = 事实 + 你的解释。")
                    .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("添加证据") {
                    guard let id = objectID else { return }
                    store.perform({ app in
                        _ = try app.growth.addEvidence(capabilityID: capability.id, objectType: objectType,
                                                       objectID: id, explanation: explanation,
                                                       confidence: confidence, observedAt: observedAt)
                    }, toast: "证据已加入时间线")
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(objectID == nil || explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 620, height: 520)
        .onChange(of: objectType) { _, _ in objectID = options.first?.id }
        .onAppear { objectID = options.first?.id }
    }
}

// MARK: - Create goal

struct CreateGoalSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var direction = ""
    @State private var outcome = ""
    @State private var hasDates = true
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(90 * 86400)
    @State private var review = Date().addingTimeInterval(30 * 86400)
    @State private var target = ""
    @State private var unit = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SheetHeader(title: "新建目标", subtitle: "没有可计量字段时不显示百分比。")
            TextField("目标标题", text: $title).textFieldStyle(.roundedBorder)
            TextField("方向（为什么做）", text: $direction, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(1...3)
            TextField("结果描述（如何判断完成）", text: $outcome, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(1...3)
            Toggle("设置起止期与复查日", isOn: $hasDates)
            if hasDates {
                DatePicker("开始", selection: $start, displayedComponents: .date)
                DatePicker("结束", selection: $end, displayedComponents: .date)
                DatePicker("复查", selection: $review, displayedComponents: .date)
            }
            HStack {
                TextField("可计量目标值（可选）", text: $target).textFieldStyle(.roundedBorder)
                TextField("单位（可选）", text: $unit).textFieldStyle(.roundedBorder).frame(width: 120)
            }
            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("创建目标") {
                    store.perform({ app in
                        _ = try app.growth.createGoal(
                            title: title, direction: direction, outcome: outcome,
                            startDate: hasDates ? LocalDate(date: start, zone: .current).value : nil,
                            endDate: hasDates ? LocalDate(date: end, zone: .current).value : nil,
                            reviewDate: hasDates ? LocalDate(date: review, zone: .current).value : nil,
                            targetValue: Double(target), unit: unit
                        )
                    }, toast: "目标已创建")
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 560, height: 480)
    }
}
