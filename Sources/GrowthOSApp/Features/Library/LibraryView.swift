import SwiftUI
import GrowthOSCore

enum LibraryTab: String, CaseIterable {
    case home = "图书馆"
    case shelf = "书籍"
    case lists = "书单"
}

enum BookViewMode: String, CaseIterable {
    case grid, list
}

struct LibraryView: View {
    @EnvironmentObject var store: AppStore
    @State private var tab: LibraryTab = CommandLine.arguments.contains("-libraryLists") ? .lists : .home
    @State private var selectedListID: String?
    @State private var statusFilter: BookStatus?
    @State private var languageFilter: String?
    @State private var collectionID: String?
    @State private var viewMode: BookViewMode = .grid
    @State private var query = ""
    @State private var allSessions: [ReadingSession] = []

    var body: some View {
        VStack(spacing: 0) {
            topBar
            DividerLine()
            Group {
                switch tab {
                case .home: home
                case .shelf: shelf
                case .lists: curated
                }
            }
            .id(tab)
            .transition(.opacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(.easeInOut(duration: 0.18), value: tab)
        .background(Theme.canvas)
        .navigationTitle("Library")
        .onAppear {
            loadAuxiliary()
            if let index = CommandLine.arguments.firstIndex(of: "-libraryTab"),
               index + 1 < CommandLine.arguments.count,
               let requested = LibraryTab(rawValue: CommandLine.arguments[index + 1]) {
                tab = requested
            }
            if let index = CommandLine.arguments.firstIndex(of: "-libraryList"),
               index + 1 < CommandLine.arguments.count {
                let needle = CommandLine.arguments[index + 1]
                selectedListID = store.collections.first { $0.name.contains(needle) }?.id
            }
        }
        .onChange(of: store.revision) { _, _ in loadAuxiliary() }
    }

    private func loadAuxiliary() {
        guard let services = store.services else { return }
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
                        if item != .lists { selectedListID = nil }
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

                filterMenu

                Picker("", selection: $viewMode) {
                    Image(systemName: "square.grid.2x2").tag(BookViewMode.grid)
                    Image(systemName: "list.bullet").tag(BookViewMode.list)
                }
                .pickerStyle(.segmented)
                .tint(Theme.accent)
                .labelsHidden()
                .frame(width: 80)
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

    private var activeFilterCount: Int {
        (statusFilter == nil ? 0 : 1) + (languageFilter == nil ? 0 : 1) + (collectionID == nil ? 0 : 1)
    }

    private var filterMenu: some View {
        Menu {
            Section("状态") {
                Button("全部") { statusFilter = nil }
                ForEach(BookStatus.allCases, id: \.self) { status in
                    Button(status.label) { statusFilter = status }
                }
            }
            Section("语言") {
                Button("全部") { languageFilter = nil }
                Button("中文") { languageFilter = "zh" }
                Button("English") { languageFilter = "en" }
            }
            Section("主题") {
                Button("全部") { collectionID = nil }
                ForEach(store.collections.filter { !$0.isCurated }) { collection in
                    Button("\(collection.name) · \(collection.bookCount)") { collectionID = collection.id }
                }
            }
            if activeFilterCount > 0 {
                Divider()
                Button("清除筛选") {
                    statusFilter = nil
                    languageFilter = nil
                    collectionID = nil
                }
            }
        } label: {
            Label(activeFilterCount == 0 ? "筛选" : "筛选 \(activeFilterCount)", systemImage: "line.3.horizontal.decrease.circle")
                .font(Theme.small)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var filteredBooks: [Book] {
        var list = store.books
        if let statusFilter { list = list.filter { $0.status == statusFilter } }
        if let languageFilter { list = list.filter { $0.language == languageFilter } }
        if let collectionID {
            let ids = Set(collectionBookIDs(collectionID))
            list = list.filter { ids.contains($0.id) }
        }
        if !query.isEmpty {
            list = list.filter {
                $0.title.localizedCaseInsensitiveContains(query) || $0.titleZh.localizedCaseInsensitiveContains(query) || $0.authors.joined().localizedCaseInsensitiveContains(query)
            }
        }
        return list
    }

    private func collectionBookIDs(_ collectionID: String) -> [String] {
        guard let services = store.services else { return [] }
        return services.library.books(collectionID: collectionID).map(\.id)
    }

    // MARK: Home

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 48) {
                homeHeader
                continueReading
                recentlyAdded
                curatedStrip
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 30)
            .frame(maxWidth: 1200)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var homeHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("你的图书馆")
                .font(Theme.serifDisplay)
            Text("\(store.books.count) 本书 · \(store.collections.filter(\.isCurated).count) 份书单")
                .font(Theme.caption)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private var continueReading: some View {
        VStack(alignment: .leading, spacing: 14) {
            let active = store.books.first(where: { $0.status == .reading })
            Kicker(text: active == nil ? "下一本" : "继续阅读")
            let featured: Book? = {
                if let active { return active }
                return store.books.filter { $0.status == .want }.first
            }()
            if let book = featured {
                HStack(alignment: .top, spacing: 22) {
                    BookCoverView(title: book.displayTitle, width: 108, height: 160, image: store.coverImage(for: book))
                    VStack(alignment: .leading, spacing: 8) {
                        Text(book.displayTitle)
                            .font(Theme.serifTitle)
                            .lineLimit(2)
                        if let original = book.originalTitle {
                            Text(original)
                                .font(.system(size: 14, design: .serif))
                                .italic()
                                .foregroundStyle(Theme.tertiaryText)
                                .lineLimit(1)
                        }
                        Text(book.authorLine)
                            .font(Theme.small)
                            .foregroundStyle(Theme.secondaryText)
                        Text(book.progressText)
                            .font(Theme.caption)
                            .foregroundStyle(Theme.tertiaryText)
                        ProgressBar(value: book.progressFraction ?? 0, tint: Theme.accent, height: 2)
                            .frame(width: 220)
                        HStack(spacing: 8) {
                            Button("打开") { tab = .shelf; store.selectedBookID = book.id }
                                .buttonStyle(PrimaryButtonStyle())
                            Button("书架") { tab = .shelf; store.selectedBookID = nil }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                        .padding(.top, 4)
                    }
                    Spacer()
                }
            } else {
                HStack {
                    Text("选一本书，开始阅读。")
                        .font(Theme.serifSection)
                    Spacer()
                    Button("去书架") { tab = .shelf }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .padding(.vertical, 8)
            }
        }
    }

    private var recentlyAdded: some View {
        let recent = store.books.sorted { $0.createdAt > $1.createdAt }.prefix(5)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Kicker(text: "最近加入")
                Spacer()
                Button("全部") { tab = .shelf }
                    .font(Theme.caption)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }
            HStack(alignment: .top, spacing: 20) {
                ForEach(Array(recent)) { book in
                    Button {
                        tab = .shelf
                        store.selectedBookID = book.id
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            BookCoverView(title: book.displayTitle, width: 92, height: 136, image: store.coverImage(for: book))
                            Text(book.displayTitle)
                                .font(.system(size: 12.5, design: .serif))
                                .foregroundStyle(Theme.primaryText)
                                .lineLimit(2)
                                .frame(width: 92, alignment: .leading)
                            if let original = book.originalTitle {
                                Text(original)
                                    .font(.system(size: 10, design: .serif))
                                    .italic()
                                    .foregroundStyle(Theme.tertiaryText)
                                    .lineLimit(1)
                                    .frame(width: 92, alignment: .leading)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var curatedStrip: some View {
        let lists = store.collections.filter(\.isCurated).prefix(3)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Kicker(text: "编辑书单")
                Spacer()
                Button("全部") { tab = .lists }
                    .font(Theme.caption)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }
            HStack(alignment: .top, spacing: 28) {
                ForEach(Array(lists)) { list in
                    Button {
                        tab = .lists
                        selectedListID = list.id
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                CuratorAvatarStack(curators: list.curator, size: 28)
                                Text(list.name)
                                    .font(.system(size: 18, weight: .regular, design: .serif))
                                    .lineLimit(2)
                            }
                            Text("\(list.bookCount) 本 · 待核验")
                                .font(Theme.caption)
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 10)
                        .overlay(alignment: .top) { Hairline() }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Shelf

    private var shelf: some View {
        Group {
            if let bookID = store.selectedBookID, store.books.contains(where: { $0.id == bookID }) {
                BookDetailView(bookID: bookID)
            } else {
                VStack(spacing: 0) {
                    if filteredBooks.isEmpty {
                        EmptyStateView(title: store.books.isEmpty ? "书架还是空的" : "没有符合条件的书",
                                       message: store.books.isEmpty ? "添加一本书开始。" : "调整状态筛选或清除搜索条件。",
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
                        .defaultScrollAnchor(.top)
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
                        .defaultScrollAnchor(.top)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func bookMenu(_ book: Book) -> some View {
        Button("开始阅读") { store.perform { app in try app.library.setStatus(book.id, .reading) } }
        Button("标记读完") { store.perform { app in try app.library.setStatus(book.id, .finished) } }
        Button("暂停") { store.perform { app in try app.library.setStatus(book.id, .paused) } }
        Divider()
        Button("删除（可恢复）") { store.perform({ app in try app.library.softDelete(book.id) }, toast: "已删除，可恢复") }
    }

    // MARK: Curated lists

    private var curated: some View {
        Group {
            if let list = store.collections.first(where: { $0.id == selectedListID && $0.isCurated }) {
                curatedDetail(list)
            } else {
                curatedOverview
            }
        }
    }

    private var curatedOverview: some View {
        let lists = store.collections.filter(\.isCurated)
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("书单").font(Theme.serifDisplay)
                    InfoTip(text: "推荐语境待逐条核验；不把名人推荐当作既定事实。")
                    Spacer()
                    Text("\(lists.count) 份")
                        .font(Theme.caption)
                        .foregroundStyle(Theme.tertiaryText)
                }
                Text("按人物与领域整理。")
                    .font(Theme.caption)
                    .foregroundStyle(Theme.secondaryText)

                if lists.isEmpty {
                    Text("书单将在数据库升级后生成。")
                        .font(Theme.small).foregroundStyle(Theme.tertiaryText)
                } else {
                    VStack(spacing: 0) {
                        ForEach(lists) { list in
                            Button {
                                selectedListID = list.id
                            } label: {
                                HStack(alignment: .center, spacing: 16) {
                                    CuratorAvatarStack(curators: list.curator, size: 40)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(list.name)
                                            .font(.system(size: 22, weight: .regular, design: .serif))
                                            .lineLimit(2)
                                        Text(list.description)
                                            .font(.system(size: 13))
                                            .foregroundStyle(Theme.secondaryText)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 12)
                                    Text("\(list.bookCount) 本")
                                        .font(Theme.mono)
                                        .foregroundStyle(Theme.tertiaryText)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(Theme.tertiaryText)
                                }
                                .padding(.vertical, 15)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Hairline()
                        }
                    }
                }
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 30)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.top)
    }

    private func curatedDetail(_ list: BookCollection) -> some View {
        let books = store.services?.library.books(collectionID: list.id) ?? []
        let numbered = list.name.contains("3 个月")
        return ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Button {
                    selectedListID = nil
                } label: {
                    Label("全部书单", systemImage: "chevron.left").font(Theme.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.secondaryText)

                HStack(alignment: .top, spacing: 16) {
                    CuratorAvatarStack(curators: list.curator, size: 48)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(list.name)
                            .font(.system(size: 32, weight: .regular, design: .serif))
                            .lineLimit(2)
                        Text(list.description)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.secondaryText)
                            .lineSpacing(3)
                        HStack(spacing: 8) {
                            Text("策展 · \(list.curator)").font(Theme.caption)
                            Text("·").font(Theme.caption).foregroundStyle(Theme.tertiaryText)
                            Text(list.sourceNote).font(Theme.caption)
                                .lineLimit(1)
                        }
                        .foregroundStyle(Theme.secondaryText)
                    }
                    Spacer(minLength: 8)
                    InfoTip(text: "推荐语境待逐条核验。")
                }

                if numbered {
                    VStack(spacing: 0) {
                        ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                            Button {
                                tab = .shelf
                                store.selectedBookID = book.id
                            } label: {
                                HStack(alignment: .center, spacing: 16) {
                                    Text(String(format: "%02d", index + 1))
                                        .font(Theme.mono)
                                        .foregroundStyle(Theme.warning)
                                        .frame(width: 20, alignment: .leading)
                                    BookCoverView(title: book.displayTitle, width: 52, height: 76, image: store.coverImage(for: book))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(book.displayTitle)
                                            .font(.system(size: 18, weight: .regular, design: .serif))
                                            .lineLimit(2)
                                        if let original = book.originalTitle {
                                            Text(original)
                                                .font(.system(size: 11, design: .serif))
                                                .italic()
                                                .foregroundStyle(Theme.tertiaryText)
                                                .lineLimit(1)
                                        }
                                        Text(book.authorLine)
                                            .font(Theme.caption)
                                            .foregroundStyle(Theme.secondaryText)
                                        Text(book.progressText)
                                            .font(Theme.caption)
                                            .foregroundStyle(Theme.tertiaryText)
                                    }
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 9))
                                        .foregroundStyle(Theme.tertiaryText)
                                }
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Hairline()
                        }
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 154, maximum: 196), spacing: 20)], spacing: 24) {
                        ForEach(books) { book in
                            BookGridCard(book: book)
                                .onTapGesture {
                                    tab = .shelf
                                    store.selectedBookID = book.id
                                }
                        }
                    }
                }
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 30)
            .frame(maxWidth: 960)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Journal

    private var journal: some View {
        let grouped = Dictionary(grouping: allSessions) { DateUtils.localDateString($0.startedAt, zone: .current) }
        let dates = grouped.keys.sorted(by: >)
        return ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                Kicker(text: "阅读日志")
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
    @State private var hovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BookCoverView(title: book.displayTitle, width: 112, height: 160, image: store.coverImage(for: book))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(book.displayTitle)
                .font(.system(size: 14.5, weight: .regular, design: .serif))
                .lineLimit(2)
                .foregroundStyle(Theme.primaryText)
            if let original = book.originalTitle {
                Text(original)
                    .font(.system(size: 10.5, design: .serif))
                    .italic()
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
            }
            Text(book.authorLine)
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
            if book.status == .reading || book.status == .paused {
                HStack(spacing: 6) {
                    Rectangle().fill(Theme.separator).frame(width: 28, height: 1)
                    Text(book.progressText)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Theme.tertiaryText)
                    Spacer()
                }
            }
        }
        .contentShape(Rectangle())
        .scaleEffect(hovered ? 1.012 : 1)
        .shadow(color: .black.opacity(hovered ? 0.07 : 0), radius: hovered ? 7 : 0, y: 2)
        .animation(.easeOut(duration: 0.18), value: hovered)
        .onHover { hovering in hovered = hovering }
    }
}

struct BookListRow: View {
    @EnvironmentObject var store: AppStore
    let book: Book

    var body: some View {
        HStack(spacing: 12) {
            BookCoverView(title: book.displayTitle, width: 34, height: 48, image: store.coverImage(for: book))
            VStack(alignment: .leading, spacing: 2) {
                Text(book.displayTitle).font(Theme.body).lineLimit(1)
                HStack(spacing: 6) {
                    if let original = book.originalTitle {
                        Text(original).font(.system(size: 10.5, design: .serif)).italic().lineLimit(1)
                    }
                    Text(book.authorLine).lineLimit(1)
                }
                .font(Theme.tiny)
                .foregroundStyle(Theme.secondaryText)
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
