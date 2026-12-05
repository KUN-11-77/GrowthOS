import SwiftUI
import GrowthOSCore

enum LibraryTab: String, CaseIterable {
    case shelf = "书架"
    case discover = "发现"
    case sources = "来源"
    case journal = "阅读记录"
}

enum BookViewMode: String, CaseIterable {
    case grid, list
}

struct LibraryView: View {
    @EnvironmentObject var store: AppStore
    @State private var tab: LibraryTab = .shelf
    @State private var statusFilter: BookStatus?
    @State private var collectionID: String?
    @State private var viewMode: BookViewMode = .grid
    @State private var query = ""
    @State private var candidates: [DiscoveryCandidate] = []
    @State private var allSessions: [ReadingSession] = []
    @State private var showAddSource = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            DividerLine()
            Group {
                switch tab {
                case .shelf: shelf
                case .discover: discover
                case .sources: sources
                case .journal: journal
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.canvas)
        .navigationTitle("Library")
        .sheet(isPresented: $showAddSource) {
            AddSourceSheet().environmentObject(store)
        }
        .onAppear { loadAuxiliary() }
        .onChange(of: store.revision) { _, _ in loadAuxiliary() }
    }

    private func loadAuxiliary() {
        guard let services = store.services else { return }
        candidates = services.library.discoveryCandidates()
        allSessions = services.library.recentSessions(limit: 120)
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: Theme.Spacing.sm) {
            HStack(spacing: 22) {
                ForEach(LibraryTab.allCases, id: \.self) { item in
                    Button {
                        tab = item
                        if item != .shelf { store.selectedBookID = nil }
                    } label: {
                        VStack(spacing: 5) {
                            Text(item.rawValue)
                                .font(.system(size: 14, weight: tab == item ? .medium : .regular))
                                .foregroundStyle(tab == item ? Theme.primaryText : Theme.secondaryText)
                            Rectangle()
                                .fill(tab == item ? Theme.accent : Color.clear)
                                .frame(height: 1.5)
                        }
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                }
            }

            Spacer()

            if tab == .shelf {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
                    TextField("筛选书架", text: $query)
                        .textFieldStyle(.plain)
                        .font(Theme.small)
                        .frame(width: 140)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 6))

                Menu {
                    Button("全部状态") { statusFilter = nil }
                    Divider()
                    ForEach(BookStatus.allCases, id: \.self) { status in
                        Button(status.label) { statusFilter = status }
                    }
                } label: {
                    Label(statusFilter?.label ?? "全部状态", systemImage: "line.3.horizontal.decrease.circle")
                        .font(Theme.small)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Picker("", selection: $viewMode) {
                    Image(systemName: "square.grid.2x2").tag(BookViewMode.grid)
                    Image(systemName: "list.bullet").tag(BookViewMode.list)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 80)
            }

            if tab == .sources {
                Button("添加来源") { showAddSource = true }
                    .buttonStyle(SecondaryButtonStyle())
            }

            Button {
                store.sheet = .newBook
            } label: {
                Label("添加书籍", systemImage: "plus")
            }
            .buttonStyle(SecondaryButtonStyle())
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, 10)
        .background(Theme.surface)
    }

    private var filteredBooks: [Book] {
        var list = store.books
        if let statusFilter { list = list.filter { $0.status == statusFilter } }
        if let collectionID {
            let ids = Set(collectionBookIDs(collectionID))
            list = list.filter { ids.contains($0.id) }
        }
        if !query.isEmpty {
            list = list.filter {
                $0.title.localizedCaseInsensitiveContains(query) || $0.authors.joined().localizedCaseInsensitiveContains(query)
            }
        }
        return list
    }

    private func collectionBookIDs(_ collectionID: String) -> [String] {
        guard let services = store.services else { return [] }
        return services.library.books(collectionID: collectionID).map(\.id)
    }

    // MARK: Shelf

    private var shelf: some View {
        Group {
            if let bookID = store.selectedBookID, store.books.contains(where: { $0.id == bookID }) {
                BookDetailView(bookID: bookID)
            } else {
                VStack(spacing: 0) {
                    collectionBar
                    if filteredBooks.isEmpty {
                        EmptyStateView(title: store.books.isEmpty ? "书架还是空的" : "没有符合条件的书",
                                       message: store.books.isEmpty ? "从蓝图种子书单开始，或添加你真正想读的第一本书。" : "调整状态筛选或清除搜索条件。",
                                       actionTitle: store.books.isEmpty ? "添加第一本书" : "清除筛选",
                                       action: {
                            if store.books.isEmpty { store.sheet = .newBook } else { statusFilter = nil; collectionID = nil; query = "" }
                        })
                    } else if viewMode == .grid {
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 154, maximum: 196), spacing: 20)], spacing: 24) {
                                ForEach(filteredBooks) { book in
                                    BookGridCard(book: book)
                                        .onTapGesture { store.selectedBookID = book.id }
                                        .contextMenu { bookMenu(book) }
                                }
                            }
                            .padding(Theme.Spacing.lg)
                        }
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(filteredBooks) { book in
                                    BookListRow(book: book)
                                        .onTapGesture { store.selectedBookID = book.id }
                                        .contextMenu { bookMenu(book) }
                                }
                            }
                            .padding(Theme.Spacing.md)
                        }
                    }
                }
            }
        }
    }

    private var collectionBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("全部", active: collectionID == nil) { collectionID = nil }
                ForEach(store.collections) { collection in
                    chip("\(collection.name) · \(collection.bookCount)", active: collectionID == collection.id) {
                        collectionID = collection.id
                    }
                }
                if store.collections.isEmpty {
                    Text("在添加书籍后创建主题书架")
                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                }
            }
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, 8)
        }
        .background(Theme.surface.opacity(0.5))
    }

    private func chip(_ text: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(active ? Theme.primaryText : Theme.secondaryText)
                .padding(.vertical, 4)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(active ? Theme.accent : Color.clear)
                        .frame(height: 1)
                        .offset(y: 2)
                }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func bookMenu(_ book: Book) -> some View {
        Button("开始阅读") { store.perform { app in try app.library.setStatus(book.id, .reading) } }
        Button("标记读完") { store.perform { app in try app.library.setStatus(book.id, .finished) } }
        Button("暂停") { store.perform { app in try app.library.setStatus(book.id, .paused) } }
        Divider()
        Button("删除（可恢复）") { store.perform({ app in try app.library.softDelete(book.id) }, toast: "已删除，可恢复") }
    }

    // MARK: Discover

    private var discover: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("发现不是自动收藏").font(Theme.section)
                        Text("候选先进入 Discovery Inbox，由你确认后才进入书架。缺少已核验来源证据的条目不会发布为推荐。")
                            .font(Theme.small)
                            .foregroundStyle(Theme.secondaryText)
                        HStack(spacing: 14) {
                            Label("能力目标 25%", systemImage: "target")
                            Label("来源证据 25%", systemImage: "checkmark.seal")
                            Label("当前主题 20%", systemImage: "bookmark")
                            Label("深度 15% · 难度 10% · 新鲜度 5%", systemImage: "slider.horizontal.3")
                        }
                        .font(Theme.tiny)
                        .foregroundStyle(Theme.tertiaryText)
                    }
                }

                if candidates.isEmpty {
                    EmptyStateView(title: "还没有待审核候选",
                                   message: "先在「来源」中加入你信任的人物或站点。抓取与 AI 抽取是 Phase 2 能力，当前版本不会伪造推荐。",
                                   actionTitle: "查看来源") { tab = .sources }
                        .frame(height: 260)
                } else {
                    SectionTitle(text: "待审核候选", trailing: "\(candidates.count) 项")
                    ForEach(candidates) { candidate in
                        CandidateRow(candidate: candidate) {
                            store.perform({ app in _ = try app.library.acceptCandidate(candidate.id) }, toast: "已加入书架")
                            loadAuxiliary()
                        } dismiss: {
                            store.perform { app in try app.library.dismissCandidate(candidate.id) }
                            loadAuxiliary()
                        }
                    }
                }
            }
            .padding(Theme.Spacing.lg)
            .frame(maxWidth: 980)
        }
    }

    // MARK: Sources

    private var sources: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                HStack {
                    SectionTitle(text: "信息来源")
                    Spacer()
                    Text("研究队列：先核验官方页面与原始出处，再建立推荐")
                        .font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 12)], spacing: 12) {
                    ForEach(store.sources) { source in
                        Card(padding: Theme.Spacing.sm) {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(source.name).font(Theme.cardTitle).lineLimit(1)
                                    Spacer()
                                    TagChip(text: source.kind)
                                }
                                Text(source.description)
                                    .font(Theme.tiny).foregroundStyle(Theme.secondaryText).lineLimit(2)
                                Text(source.url)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(Theme.tertiaryText)
                                    .lineLimit(1)
                            }
                        }
                    }
                }

                SectionTitle(text: "人物")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 12)], spacing: 12) {
                    ForEach(store.people) { person in
                        Card(padding: Theme.Spacing.sm) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(person.name).font(Theme.cardTitle)
                                Text(person.expertise).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                                Text(person.website).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(Theme.tertiaryText)
                            }
                        }
                    }
                }
            }
            .padding(Theme.Spacing.lg)
        }
    }

    // MARK: Journal

    private var journal: some View {
        let grouped = Dictionary(grouping: allSessions) { DateUtils.localDateString($0.startedAt, zone: .current) }
        let dates = grouped.keys.sorted(by: >)
        return ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                if dates.isEmpty {
                    EmptyStateView(title: "还没有阅读记录", message: "打开一本在读的书，记录一次实际阅读时间与理解。",
                                   actionTitle: "去书架") { tab = .shelf }
                        .frame(height: 300)
                }
                ForEach(dates, id: \.self) { key in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(key).font(Theme.small.weight(.medium)).foregroundStyle(Theme.secondaryText)
                        ForEach(grouped[key] ?? []) { session in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(session.minutes) 分")
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundStyle(Theme.accent)
                                    .frame(width: 48, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.bookTitle).font(Theme.body)
                                    if !session.keyPoints.isEmpty {
                                        Text(session.keyPoints).font(Theme.tiny).foregroundStyle(Theme.secondaryText).lineLimit(2)
                                    }
                                }
                                Spacer()
                                if let end = session.endProgress {
                                    Text("至 \(Int(end)) 页").font(Theme.tiny).foregroundStyle(Theme.tertiaryText)
                                }
                            }
                            .padding(10)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
            .padding(Theme.Spacing.lg)
            .frame(maxWidth: 900)
        }
    }
}

// MARK: - Cards

struct BookGridCard: View {
    @EnvironmentObject var store: AppStore
    let book: Book

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BookCoverView(title: book.title, width: 112, height: 160, image: store.coverImage(for: book))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(book.title)
                .font(.system(size: 14.5, weight: .regular, design: .serif))
                .lineLimit(2)
                .foregroundStyle(Theme.primaryText)
            Text(book.authorLine)
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
            HStack(spacing: 6) {
                Text(book.status.label)
                    .font(.system(size: 10))
                    .foregroundStyle(book.status == .finished ? Theme.success : Theme.tertiaryText)
                if book.status == .reading || book.status == .paused {
                    Rectangle().fill(Theme.separator).frame(width: 36, height: 1)
                    Text(book.progressText)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Theme.tertiaryText)
                }
                Spacer()
            }
        }
        .contentShape(Rectangle())
    }
}

struct BookListRow: View {
    @EnvironmentObject var store: AppStore
    let book: Book

    var body: some View {
        HStack(spacing: 12) {
            BookCoverView(title: book.title, width: 34, height: 48, image: store.coverImage(for: book))
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title).font(Theme.body).lineLimit(1)
                Text(book.authorLine).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            Text(book.status.label).font(Theme.tiny).foregroundStyle(Theme.secondaryText).frame(width: 54, alignment: .leading)
            if book.totalUnits != nil {
                ProgressBar(value: book.progressFraction ?? 0).frame(width: 110)
            }
            Text(book.progressText).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.tertiaryText).frame(width: 90, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
    }
}

struct CandidateRow: View {
    let candidate: DiscoveryCandidate
    var accept: () -> Void
    var dismiss: () -> Void

    var body: some View {
        Card(padding: Theme.Spacing.sm) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "sparkle.magnifyingglass")
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.title).font(Theme.cardTitle)
                    Text(candidate.reason).font(Theme.tiny).foregroundStyle(Theme.secondaryText)
                    HStack(spacing: 8) {
                        TagChip(text: candidate.targetType)
                        if let isbn = candidate.isbn { TagChip(text: ISBN.format(isbn)) }
                        Text("置信度 \(Int(candidate.confidence * 100))% · 仅用于排序")
                            .font(.system(size: 9)).foregroundStyle(Theme.tertiaryText)
                    }
                }
                Spacer()
                Button("加入书架", action: accept).buttonStyle(PrimaryButtonStyle())
                Button("忽略", action: dismiss).buttonStyle(SecondaryButtonStyle())
            }
        }
    }
}

struct AddSourceSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind = "website"
    @State private var url = ""
    @State private var feed = ""
    @State private var description = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SheetHeader(title: "添加可信来源", subtitle: "先保存官方站点或节目页；抓取与自动发现属于 Phase 2。")
            TextField("名称", text: $name).textFieldStyle(.roundedBorder)
            Picker("类型", selection: $kind) {
                Text("网站").tag("website")
                Text("博客").tag("blog")
                Text("播客").tag("podcast")
                Text("Newsletter").tag("newsletter")
            }
            .frame(width: 220)
            TextField("官方 URL", text: $url).textFieldStyle(.roundedBorder)
            TextField("Feed URL（可选）", text: $feed).textFieldStyle(.roundedBorder)
            TextField("说明 / 许可备注", text: $description).textFieldStyle(.roundedBorder)
            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("添加") {
                    store.perform({ app in
                        _ = try app.library.addSource(name: name, kind: kind, url: url, feedURL: feed, description: description)
                    }, toast: "来源已添加")
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(width: 520, height: 380)
    }
}
