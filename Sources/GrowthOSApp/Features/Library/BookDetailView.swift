import SwiftUI
import AppKit
import UniformTypeIdentifiers
import GrowthOSCore

struct BookDetailView: View {
    @EnvironmentObject var store: AppStore
    let bookID: String

    @State private var progressText = ""
    @State private var showSession = false
    @State private var sessions: [ReadingSession] = []
    @State private var linkedNoteIDs: [String] = []

    private var book: Book? { store.books.first { $0.id == bookID } }

    var body: some View {
        Group {
            if let book {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                        backBar(book)
                        header(book)
                        progressCard(book)
                        reasonCard(book)
                        notesSection(book)
                        sessionsSection(book)
                    }
                    .padding(Theme.Spacing.lg)
                    .frame(maxWidth: 980)
                    .frame(maxWidth: .infinity)
                }
            } else {
                EmptyStateView(title: "书籍已删除", message: "可以在回收站恢复，或返回书架。",
                               actionTitle: "返回书架") { store.selectedBookID = nil }
            }
        }
        .onAppear { sync(book) }
        .onChange(of: book?.id) { _, _ in sync(book) }
        .onChange(of: store.revision) { _, _ in sync(book) }
        .sheet(isPresented: $showSession) {
            if let book { ReadingSessionSheet(book: book).environmentObject(store) }
        }
    }

    private func sync(_ book: Book?) {
        guard let book else { return }
        progressText = String(Int(book.progressValue))
        sessions = store.services?.library.sessions(bookID: book.id) ?? []
        let links = store.services?.links.links(fromType: .book, fromID: book.id) ?? []
        linkedNoteIDs = links.filter { $0.toType == .note }.map(\.toID)
    }

    private func backBar(_ book: Book) -> some View {
        HStack {
            Button {
                store.selectedBookID = nil
            } label: {
                Label("书架", systemImage: "chevron.left")
                    .font(Theme.small)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.secondaryText)
            Spacer()
            Menu {
                ForEach(BookStatus.allCases, id: \.self) { status in
                    Button(status.label) {
                        store.perform { app in try app.library.setStatus(book.id, status) }
                    }
                }
                if book.coverAttachmentID != nil {
                    Button("移除封面") {
                        store.perform { app in try app.library.setCover(book.id, attachmentID: nil) }
                        store.invalidateCoverCache()
                    }
                }
                Divider()
                Button("删除（可恢复）") {
                    store.perform({ app in try app.library.softDelete(book.id) }, toast: "已删除书籍")
                    store.selectedBookID = nil
                }
            } label: {
                Label("更多", systemImage: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private func header(_ book: Book) -> some View {
        HStack(alignment: .top, spacing: Theme.Spacing.lg) {
            VStack(spacing: 6) {
                BookCoverView(title: book.displayTitle, width: 136, height: 196, image: store.coverImage(for: book))
                Button("更换封面") { chooseCover(book) }
                    .font(.system(size: 9.5))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondaryText)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(book.displayTitle)
                    .font(.system(size: 30, weight: .regular, design: .serif))
                    .foregroundStyle(Theme.primaryText)
                    .textSelection(.enabled)
                if let original = book.originalTitle {
                    Text(original)
                        .font(.system(size: 15, design: .serif))
                        .italic()
                        .foregroundStyle(Theme.secondaryText)
                        .textSelection(.enabled)
                }
                if !book.subtitle.isEmpty {
                    Text(book.subtitle).font(Theme.body).foregroundStyle(Theme.secondaryText)
                }
                Text(book.authorLine).font(Theme.small).foregroundStyle(Theme.secondaryText)

                HStack(spacing: 8) {
                    TagChip(text: book.status.label, color: book.status == .finished ? Theme.success : Theme.accent)
                    if let year = book.publishYear { TagChip(text: "\(year)") }
                    if !book.language.isEmpty { TagChip(text: book.language == "zh" ? "中文" : "English") }
                    if let isbn = book.isbn13 { TagChip(text: ISBN.format(isbn)) }
                }

                HStack(spacing: 10) {
                    Button {
                        showSession = true
                    } label: {
                        Label("记录阅读", systemImage: "book.pencil")
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        createReadingNote(book)
                    } label: {
                        Label("写读书笔记", systemImage: "note.text.badge.plus")
                    }
                    .buttonStyle(SecondaryButtonStyle())

                    if book.status != .finished {
                        Button("标记读完") {
                            store.perform { app in try app.library.setStatus(book.id, .finished) }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    } else {
                        Button("重新阅读") {
                            store.perform { app in try app.library.setStatus(book.id, .reading) }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                }
                .padding(.top, 4)

                DividerLine()
                HStack(spacing: 30) {
                    MiniStat(value: "\(sessions.count)", label: "阅读记录")
                    MiniStat(value: "\(sessions.reduce(0) { $0 + $1.minutes })", label: "累计分钟")
                    MiniStat(value: book.totalUnits.map { "\(Int($0))" } ?? "—", label: "总\(book.progressUnit.label)")
                }
                .padding(.top, 4)
            }
            Spacer()
        }
    }

    private func progressCard(_ book: Book) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("阅读进度").font(Theme.section)
                    Spacer()
                    Text(book.progressText).font(Theme.small).foregroundStyle(Theme.secondaryText)
                }
                ProgressBar(value: book.progressFraction ?? 0, height: 7)
                HStack(spacing: 8) {
                    TextField(book.progressUnit == .page ? "当前页" : "当前进度", text: $progressText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 100)
                    Text(book.progressUnit.label).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                    Button("更新") {
                        guard let value = Double(progressText.trimmingCharacters(in: .whitespaces)) else { return }
                        store.perform({ app in try app.library.setProgress(book.id, value: value) }, toast: "进度已更新")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Spacer()
                    if book.totalUnits == nil {
                        Text("页码未知时只记时间")
                            .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                    }
                }
            }
        }
    }

    private func reasonCard(_ book: Book) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "为什么读 · 出处")
                if book.readingReason.isEmpty {
                    Text("还没有写下阅读目的。")
                        .font(Theme.small).foregroundStyle(Theme.tertiaryText)
                } else {
                    Text(book.readingReason).font(Theme.small).foregroundStyle(Theme.primaryText)
                }
                DividerLine()
                PropertyRow(label: "推荐出处", value: book.sourceNote.isEmpty ? "未填写（自己发现也请标明）" : book.sourceNote)
                PropertyRow(label: "出版社", value: book.publisher.isEmpty ? "—" : book.publisher)
            }
        }
    }

    private func notesSection(_ book: Book) -> some View {
        let notes = linkedNoteIDs.compactMap { id in store.notes.first { $0.id == id } }
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "关联笔记", trailing: "新建") { createReadingNote(book) }
                if notes.isEmpty {
                    Text("与本书关联")
                        .font(Theme.small).foregroundStyle(Theme.tertiaryText)
                } else {
                    ForEach(notes) { note in
                        Button {
                            store.selectedNoteID = note.id
                            store.route = .reflection
                        } label: {
                            HStack {
                                Image(systemName: "note.text").foregroundStyle(Theme.accent)
                                Text(note.displayTitle).font(Theme.small)
                                Spacer()
                                Text(DateUtils.format(note.updatedAt, format: "M月d日"))
                                    .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func sessionsSection(_ book: Book) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "阅读记录", trailing: "记录一次") { showSession = true }
                if sessions.isEmpty {
                    Text("记录实际阅读与理解")
                        .font(Theme.small).foregroundStyle(Theme.tertiaryText)
                } else {
                    ForEach(sessions.prefix(12)) { session in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(DateUtils.format(session.startedAt, format: "yyyy-MM-dd HH:mm"))
                                    .font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                                Text("\(session.minutes) 分钟").font(Theme.tiny).foregroundStyle(Theme.accent)
                                Spacer()
                                if let end = session.endProgress {
                                    Text("至 \(Int(end)) \(book.progressUnit.label)")
                                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                                }
                            }
                            if !session.keyPoints.isEmpty {
                                Text("观点：\(session.keyPoints)").font(Theme.small).lineLimit(2)
                            }
                            if !session.questions.isEmpty {
                                Text("质疑：\(session.questions)").font(Theme.small).foregroundStyle(Theme.secondaryText).lineLimit(2)
                            }
                            if !session.applications.isEmpty {
                                Text("应用：\(session.applications)").font(Theme.small).foregroundStyle(Theme.secondaryText).lineLimit(2)
                            }
                            DividerLine().padding(.vertical, 3)
                        }
                    }
                }
            }
        }
    }

    private func chooseCover(_ book: Book) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "选择封面"
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "image/jpeg"
        store.perform({ app in
            let record = try app.attachments.save(data: data, mime: mime)
            try app.library.setCover(book.id, attachmentID: record.id)
        }, toast: "封面已更新")
        store.invalidateCoverCache()
    }

    private func createReadingNote(_ book: Book) {
        let created = store.performValue { app -> Note in
            let note = try app.reflection.createNote(kind: .readingNote,
                                                     title: "《\(book.displayTitle)》读书笔记",
                                                     body: "## 关键观点\n\n## 我的理解与质疑\n\n## 可应用之处\n")
            try app.links.link(fromType: .book, fromID: book.id, toType: .note, toID: note.id, relation: "readingNote")
            return note
        }
        if let created {
            store.selectedNoteID = created.id
            store.route = .reflection
        }
    }
}
