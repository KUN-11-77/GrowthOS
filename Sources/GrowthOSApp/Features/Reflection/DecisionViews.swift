import SwiftUI
import GrowthOSCore

struct DecisionSection: View {
    @EnvironmentObject var store: AppStore
    @State private var showCreate = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                HStack {
                    Text("决策日志").font(Theme.section)
                    Text("记录当时的判断，复查时只追加结果")
                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                    Spacer()
                    Button {
                        showCreate = true
                    } label: {
                        Label("新建决策", systemImage: "plus")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                if store.decisions.isEmpty {
                    EmptyStateView(title: "还没有决策记录",
                                   message: "在下决定时写下问题、选项、预期、关键假设与复查日期；三个月后回看，才知道错在信息、推理还是风险判断。",
                                   actionTitle: "记录第一个决策") { showCreate = true }
                        .frame(height: 300)
                } else {
                    ForEach(store.decisions) { decision in
                        DecisionCard(decision: decision)
                    }
                }
            }
            .padding(Theme.Spacing.lg)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showCreate) {
            CreateDecisionSheet().environmentObject(store)
        }
    }
}

struct DecisionCard: View {
    @EnvironmentObject var store: AppStore
    let decision: DecisionEntry
    @State private var outcomeDraft = ""
    @State private var expanded = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(decision.question).font(Theme.cardTitle).lineLimit(2)
                    Spacer()
                    Text(DateUtils.format(decision.createdAt, format: "yyyy-MM-dd"))
                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                }
                Text(decision.context).font(Theme.small).foregroundStyle(Theme.secondaryText).lineLimit(expanded ? nil : 2)

                if expanded {
                    if !decision.options.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            FieldLabel(text: "当时选项")
                            Text(decision.options.joined(separator: " · ")).font(Theme.small)
                        }
                    }
                    PropertyRow(label: "选择", value: decision.chosenOption.isEmpty ? "—" : decision.chosenOption)
                    PropertyRow(label: "预期", value: decision.expectedOutcome)
                    PropertyRow(label: "信心", value: decision.confidence.isEmpty ? "—" : decision.confidence)
                    PropertyRow(label: "关键假设", value: decision.assumptions)
                    PropertyRow(label: "反证条件", value: decision.disconfirming)
                    if let review = decision.reviewLocalDate {
                        PropertyRow(label: "复查日", value: review)
                    }
                }

                if !decision.outcome.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        FieldLabel(text: "复查结果")
                        Text(decision.outcome).font(Theme.small)
                        if let reviewedAt = decision.reviewedAt {
                            Text("追加于 \(DateUtils.format(reviewedAt, format: "yyyy-MM-dd HH:mm"))")
                                .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                        }
                    }
                } else {
                    HStack(spacing: 6) {
                        TextField("追加复查结果（不会改写当时判断）", text: $outcomeDraft)
                            .textFieldStyle(.roundedBorder)
                            .font(Theme.small)
                        Button("追加") {
                            store.perform({ app in try app.reflection.reviewDecision(decision.id, outcome: outcomeDraft) }, toast: "已追加复查结果")
                            outcomeDraft = ""
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(outcomeDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                Button(expanded ? "收起" : "查看当时的完整快照") {
                    withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
                }
                .buttonStyle(.plain)
                .font(Theme.tiny)
                .foregroundStyle(Theme.accent)
            }
        }
    }
}

struct CreateDecisionSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var question = ""
    @State private var context = ""
    @State private var options = ""
    @State private var chosen = ""
    @State private var expected = ""
    @State private var confidence = ""
    @State private var assumptions = ""
    @State private var disconfirming = ""
    @State private var hasReview = false
    @State private var reviewDate = Date().addingTimeInterval(90 * 86400)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SheetHeader(title: "记录一个决策", subtitle: "信息不完整也可以记录；重要的是保留当时的判断与复查条件。")
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    labeled("问题", $question, "例如：是否把研究方向收窄到系统建模？")
                    labeled("背景", $context, "当时的信息与约束")
                    labeled("可选方案（每行一个）", $options, "A\nB")
                    labeled("选择", $chosen, "A")
                    labeled("预期结果", $expected, "三个月后应看到什么信号？")
                    labeled("信心区间", $confidence, "例如 60%")
                    labeled("关键假设", $assumptions, "哪些假设成立才可能成功？")
                    labeled("反证条件", $disconfirming, "看到什么就应推翻这个判断？")
                    Toggle("设置复查日期", isOn: $hasReview)
                    if hasReview {
                        DatePicker("复查", selection: $reviewDate, displayedComponents: .date)
                            .font(Theme.small)
                    }
                }
            }
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存决策") {
                    let optionList = options.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    store.perform({ app in
                        _ = try app.reflection.createDecision(question: question, context: context, options: optionList,
                                                              chosen: chosen, expected: expected, confidence: confidence,
                                                              assumptions: assumptions, disconfirming: disconfirming,
                                                              reviewDate: hasReview ? LocalDate(date: reviewDate, zone: .current).value : nil)
                    }, toast: "决策已记录")
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 620, height: 600)
    }

    private func labeled(_ label: String, _ binding: Binding<String>, _ placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            FieldLabel(text: label)
            TextField(placeholder, text: binding, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)
        }
    }
}

struct PrincipleSection: View {
    @EnvironmentObject var store: AppStore
    @State private var showCreate = false
    @State private var revising: Principle?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                HStack {
                    Text("个人原则").font(Theme.section)
                    Text("修订保留 supersedes 链，旧版本不会消失")
                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                    Spacer()
                    Button {
                        showCreate = true
                    } label: {
                        Label("新建原则", systemImage: "plus")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                if store.principles.isEmpty {
                    EmptyStateView(title: "还没有形成原则",
                                   message: "原则不是口号，而是你在具体情境中验证过的判断。写下适用情境、反例与证据。",
                                   actionTitle: "写下第一条原则") { showCreate = true }
                        .frame(height: 300)
                } else {
                    ForEach(store.principles) { principle in
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(principle.title).font(.system(size: 16, weight: .semibold, design: .serif))
                                    Text("v\(principle.versionNo)").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                                    Spacer()
                                    Button("修订") { revising = principle }
                                        .buttonStyle(SecondaryButtonStyle())
                                }
                                if !principle.context.isEmpty {
                                    Text("适用：\(principle.context)").font(Theme.small).foregroundStyle(Theme.secondaryText)
                                }
                                if !principle.counterexamples.isEmpty {
                                    Text("反例：\(principle.counterexamples)").font(Theme.tiny).foregroundStyle(Theme.warning)
                                }
                                if !principle.bodyMD.isEmpty {
                                    Text(principle.bodyMD).font(Theme.small)
                                }
                                HStack(spacing: 10) {
                                    if !principle.evidence.isEmpty {
                                        Text("证据：\(principle.evidence)").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                                    }
                                    Spacer()
                                    Text(DateUtils.format(principle.updatedAt, format: "yyyy-MM-dd"))
                                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                                }
                            }
                        }
                    }
                }
            }
            .padding(Theme.Spacing.lg)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showCreate) {
            PrincipleEditorSheet(existing: nil).environmentObject(store)
        }
        .sheet(item: $revising) { principle in
            PrincipleEditorSheet(existing: principle).environmentObject(store)
        }
    }
}

struct PrincipleEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let existing: Principle?

    @State private var title = ""
    @State private var context = ""
    @State private var counterexamples = ""
    @State private var evidence = ""
    @State private var body_ = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SheetHeader(title: existing == nil ? "新建原则" : "修订原则",
                        subtitle: existing == nil ? "原则应可被反例检验。" : "修订会创建新版本，并保留旧版本与 supersedes 链。")
            TextField("标题", text: $title).textFieldStyle(.roundedBorder)
            TextField("适用情境", text: $context).textFieldStyle(.roundedBorder)
            TextField("反例 / 边界", text: $counterexamples).textFieldStyle(.roundedBorder)
            TextField("证据", text: $evidence).textFieldStyle(.roundedBorder)
            VStack(alignment: .leading, spacing: 2) {
                FieldLabel(text: "展开")
                TextEditor(text: $body_)
                    .frame(height: 180)
                    .padding(6)
                    .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 6))
            }
            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(existing == nil ? "保存" : "保存修订") {
                    if let existing {
                        store.perform({ app in
                            _ = try app.reflection.revisePrinciple(existing.id, title: title, context: context,
                                                                   counterexamples: counterexamples, evidence: evidence, body: body_)
                        }, toast: "已生成新版本")
                    } else {
                        store.perform({ app in
                            _ = try app.reflection.createPrinciple(title: title, context: context,
                                                                   counterexamples: counterexamples, evidence: evidence, body: body_)
                        }, toast: "原则已保存")
                    }
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 620, height: 520)
        .onAppear {
            guard let existing else { return }
            title = existing.title
            context = existing.context
            counterexamples = existing.counterexamples
            evidence = existing.evidence
            body_ = existing.bodyMD
        }
    }
}
