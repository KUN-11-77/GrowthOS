import SwiftUI
import GrowthOSCore

struct DailyReviewSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var mainline = ""
    @State private var evidence = ""
    @State private var adjustment = ""
    @State private var stages: [String: Int] = [:]

    private let stageLabels = ["无", "理解", "重建", "应用", "创造"]

    private var capabilities: [Capability] {
        store.capabilities.filter(\.isActive)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "3 分钟复盘", subtitle: "\(store.today.value) · 只记录今天真正推进的能力")

            TextField("今天推进的主线（一句话）", text: $mainline)
                .textFieldStyle(.roundedBorder)

            VStack(alignment: .leading, spacing: 6) {
                Text("能力推进").font(Theme.caption).foregroundStyle(Theme.secondaryText)
                ForEach(capabilities) { capability in
                    HStack(spacing: 8) {
                        Text(capability.name)
                            .font(Theme.caption)
                            .frame(width: 170, alignment: .leading)
                            .lineLimit(1)
                        QuietSegmented(options: Array(stageLabels.enumerated()).map { ($0.offset, $0.element) },
                                       selection: Binding(
                                        get: { stages[capability.id] ?? 0 },
                                        set: { stages[capability.id] = $0 }
                                       ))
                        .frame(width: 320)
                    }
                }
            }

            TextField("今天的证据：哪一步真正推进了？", text: $evidence)
                .textFieldStyle(.roundedBorder)
            TextField("明天的一个调整", text: $adjustment)
                .textFieldStyle(.roundedBorder)

            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存复盘") { save() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 680, height: 650)
    }

    private func save() {
        let mainline = mainline.trimmingCharacters(in: .whitespacesAndNewlines)
        let evidence = evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        let adjustment = adjustment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !mainline.isEmpty || !evidence.isEmpty || stages.values.contains(where: { $0 > 0 }) else { return }

        let note = store.performValue { app in
            try app.reflection.journalEntry(kind: .dailyReflection, localDate: store.today.value)
        }
        guard let note else { return }

        var lines: [String] = ["<!-- daily-review -->", "## 今日能力复盘", "主线：\(mainline.isEmpty ? "—" : mainline)"]
        for capability in capabilities {
            let stage = stages[capability.id] ?? 0
            if stage > 0 {
                lines.append("- \(capability.name)：\(stageLabels[stage])")
            }
        }
        if !evidence.isEmpty { lines.append("证据：\(evidence)") }
        if !adjustment.isEmpty { lines.append("明天的一个调整：\(adjustment)") }
        let block = lines.joined(separator: "\n")
        let marker = "<!-- daily-review -->"
        let base = note.bodyMD.components(separatedBy: marker).first ?? note.bodyMD
        let body = base.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + block + "\n"

        store.perform({ app in
            _ = try app.reflection.saveDraft(noteID: note.id, expectedVersion: note.version, body: body)
            for capability in capabilities {
                let stage = stages[capability.id] ?? 0
                guard stage > 0 else { continue }
                let existing = app.growth.evidence(capabilityID: capability.id)
                guard !existing.contains(where: { $0.objectID == note.id }) else { continue }
                _ = try app.growth.addEvidence(
                    capabilityID: capability.id, objectType: .note, objectID: note.id,
                    explanation: "每日复盘 · \(stageLabels[stage])：\(evidence.isEmpty ? mainline : evidence)",
                    confidence: "daily-review"
                )
            }
        }, toast: "今日复盘已保存，能力证据已记录")
        dismiss()
    }
}
