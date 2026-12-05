import SwiftUI
import GrowthOSCore

struct ProgressBar: View {
    var value: Double
    var tint: Color = Theme.accent
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.separator.opacity(0.7))
                Capsule().fill(tint).frame(width: max(0, min(1, value)) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}

struct TaskCheckbox: View {
    let isDone: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 15))
                .foregroundStyle(isDone ? Theme.success : Theme.secondaryText)
                .scaleEffect(isDone ? 1.06 : 1)
                .animation(.spring(response: 0.26, dampingFraction: 0.7), value: isDone)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isDone ? "标记未完成" : "标记完成")
    }
}

struct StatusDot: View {
    let color: Color

    var body: some View {
        Circle().fill(color).frame(width: 6, height: 6)
    }
}

struct MiniStat: View {
    let value: String
    let label: String
    var tint: Color = Theme.primaryText

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(label)
                .font(Theme.tiny)
                .foregroundStyle(Theme.secondaryText)
        }
    }
}

struct BookCoverView: View {
    let title: String
    var width: CGFloat = 56
    var height: CGFloat = 80
    var image: NSImage? = nil

    private static let palette: [UInt32] = [0x2F4A45, 0x4D5643, 0x6C4B3A, 0x4B4455, 0x3E4D5A, 0x6B5A3F]

    private var coverColor: Color {
        let hash = title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFFFFFF }
        return Color(nsColor: NSColor(hex: Self.palette[hash % Self.palette.count]))
    }

    private var paperInk: Color { Color(nsColor: NSColor(hex: 0xF4EFE4)) }

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                typographic
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.black.opacity(0.14), lineWidth: 0.5))
    }

    private var typographic: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 2)
                .fill(coverColor)
            // 书脊
            Rectangle()
                .fill(Color.black.opacity(0.22))
                .frame(width: max(1, width * 0.024))
                .padding(.leading, max(1, width * 0.035))
            if width >= 78 {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.system(size: width * 0.118, weight: .regular, design: .serif))
                        .foregroundStyle(paperInk)
                        .lineSpacing(width * 0.012)
                        .lineLimit(4)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Rectangle().fill(paperInk.opacity(0.28)).frame(height: 0.5)
                        .padding(.bottom, height * 0.04)
                    Text("GROWTHOS LIBRARY")
                        .font(.system(size: max(4.5, width * 0.042), weight: .medium))
                        .tracking(0.8)
                        .foregroundStyle(paperInk.opacity(0.5))
                        .lineLimit(1)
                }
                .padding(.leading, width * 0.12)
                .padding(.trailing, width * 0.08)
                .padding(.vertical, height * 0.07)
            } else {
                Text(initials)
                    .font(.system(size: width * 0.26, weight: .regular, design: .serif))
                    .foregroundStyle(paperInk.opacity(0.9))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var initials: String {
        let stopWords: Set<String> = ["the", "a", "an", "of", "in", "on", "and", "for", "to"]
        let words = title.split(separator: " ")
            .map(String.init)
            .filter { !stopWords.contains($0.lowercased()) }
        if words.count >= 2 {
            return words.prefix(2).map { String($0.prefix(1)) }.joined().uppercased()
        }
        return String((words.first ?? title).prefix(2)).uppercased()
    }
}

struct TagChip: View {
    let text: String
    var color: Color = Theme.secondaryText

    var body: some View {
        Text(text)
            .font(Theme.tiny)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.1), in: Capsule())
    }
}

struct ReadingSessionSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let book: Book

    @State private var startedAt: Date
    @State private var endedAt: Date
    @State private var progress: String
    @State private var keyPoints = ""
    @State private var questions = ""
    @State private var applications = ""

    init(book: Book) {
        self.book = book
        let now = Date()
        _startedAt = State(initialValue: now.addingTimeInterval(-25 * 60))
        _endedAt = State(initialValue: now)
        _progress = State(initialValue: book.progressValue > 0 ? String(Int(book.progressValue)) : "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "记录这次阅读", subtitle: "只记录实际发生的时间与理解，不把计划当成完成。")

            HStack(spacing: Theme.Spacing.md) {
                DatePicker("开始", selection: $startedAt)
                DatePicker("结束", selection: $endedAt)
            }
            .font(Theme.small)

            HStack(spacing: 8) {
                Text(book.progressUnit == .page ? "读到第几页" : "进度")
                TextField("可选", text: $progress)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                if let total = book.totalUnits {
                    Text("/ \(Int(total)) \(book.progressUnit.label)")
                        .font(Theme.small)
                        .foregroundStyle(Theme.secondaryText)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                FieldLabel(text: "关键观点")
                TextEditor(text: $keyPoints).frame(height: 54).textFieldStyle(.plain)
                    .padding(6)
                    .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 6))
            }
            VStack(alignment: .leading, spacing: 4) {
                FieldLabel(text: "质疑 / 不同意")
                TextEditor(text: $questions).frame(height: 54)
                    .padding(6)
                    .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 6))
            }
            VStack(alignment: .leading, spacing: 4) {
                FieldLabel(text: "可应用之处")
                TextEditor(text: $applications).frame(height: 54)
                    .padding(6)
                    .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 6))
            }

            Spacer()
            HStack {
                Text("页面不得超过总页数；页数未知时可只记录时间。")
                    .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存记录", action: save)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(endedAt <= startedAt)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 560, height: 600)
    }

    private func save() {
        let started = startedAt
        let ended = endedAt
        let progressValue = Double(progress.trimmingCharacters(in: .whitespaces))
        store.perform({ app in
            _ = try app.library.addSession(bookID: book.id, start: started, end: ended,
                                           startProgress: nil, endProgress: progressValue,
                                           keyPoints: keyPoints, questions: questions, applications: applications)
        }, toast: "已记录 \(max(1, Int(ended.timeIntervalSince(started) / 60))) 分钟阅读")
        dismiss()
    }
}
