import SwiftUI
import AppKit
import GrowthOSCore

enum AppRoute: String, CaseIterable, Identifiable {
    case today, calendar, inbox, library, reflection, health, growth, insights, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "Today"
        case .calendar: return "Calendar"
        case .inbox: return "Inbox"
        case .library: return "Library"
        case .reflection: return "Reflection"
        case .health: return "Health"
        case .growth: return "Growth"
        case .insights: return "Insights"
        case .settings: return "设置"
        }
    }

    var symbol: String {
        switch self {
        case .today: return "sun.max"
        case .calendar: return "calendar"
        case .inbox: return "tray"
        case .library: return "books.vertical"
        case .reflection: return "square.and.pencil"
        case .health: return "figure.run"
        case .growth: return "chart.line.uptrend.xyaxis"
        case .insights: return "chart.bar.xaxis"
        case .settings: return "gearshape"
        }
    }

    var shortcut: KeyEquivalent? {
        switch self {
        case .today: return "1"
        case .calendar: return "2"
        case .inbox: return "3"
        case .library: return "4"
        case .reflection: return "5"
        case .health: return "6"
        case .growth: return "7"
        case .insights: return "8"
        case .settings: return nil
        }
    }
}

enum GlobalSheet: Identifiable {
    case quickCapture
    case search
    case commandPalette
    case newTask(prefill: String = "")
    case scheduleTask(taskID: String)
    case newEvent(start: Date? = nil)
    case newNote(kind: NoteKind)
    case newBook
    case onboarding

    var id: String {
        switch self {
        case .quickCapture: return "quickCapture"
        case .search: return "search"
        case .commandPalette: return "commandPalette"
        case .newTask: return "newTask"
        case .scheduleTask(let taskID): return "scheduleTask-\(taskID)"
        case .newEvent: return "newEvent"
        case .newNote(let kind): return "newNote-\(kind.rawValue)"
        case .newBook: return "newBook"
        case .onboarding: return "onboarding"
        }
    }
}

@MainActor
final class AppStore: ObservableObject {
    let services: AppServices?
    @Published var startupError: String?

    @Published var route: AppRoute = .today {
        didSet {
            guard oldValue != route else { return }
            clearSelection(for: oldValue)
        }
    }
    @Published var revision = 0
    @Published var toast: String?
    @Published var errorMessage: String?
    @Published var sheet: GlobalSheet?
    @Published var showOnboarding = false
    @Published var inspectorVisible = false
    @Published var commandQuery = ""
    @Published var quoteOffset = 0

    private let coverCache = NSCache<NSString, NSImage>()
    private var reminderTask: Task<Void, Never>?

    // Today
    @Published var today = LocalDate(date: Date(), zone: .current)
    @Published var focusItems: [FocusItem] = []
    @Published var todayEvents: [EventOccurrence] = []
    @Published var todayBlocks: [TimeBlock] = []
    @Published var todayActivities: [Activity] = []
    @Published var todayReadingSessions: [ReadingSession] = []
    @Published var todayWorkouts: [WorkoutRecord] = []
    @Published var runningActivity: Activity?
    @Published var todayReflection: Note?

    // Core lists
    @Published var tasks: [TaskItem] = []
    @Published var books: [Book] = []
    @Published var collections: [BookCollection] = []
    @Published var notes: [Note] = []
    @Published var decisions: [DecisionEntry] = []
    @Published var principles: [Principle] = []
    @Published var inboxItems: [InboxItem] = []
    @Published var workouts: [WorkoutRecord] = []
    @Published var sleepRecords: [SleepRecord] = []
    @Published var capabilities: [Capability] = []
    @Published var goals: [GrowthGoal] = []
    @Published var sources: [BookSource] = []
    @Published var sourceItems: [SourceItem] = []
    @Published var people: [Person] = []

    // Calendar
    @Published var calendarAnchor = Date()

    // Selection (Inspector)
    @Published var selectedBookID: String?
    @Published var selectedNoteID: String?
    @Published var selectedOccurrence: EventOccurrence?
    @Published var selectedTaskID: String?

    init() {
        do {
            let app = try AppServices()
            services = app
            if !app.settings.onboardingCompleted {
                showOnboarding = true
            }
            refresh()
            runDailyBackupIfNeeded()
            if CommandLine.arguments.contains("-syncObsidian") {
                syncAllToObsidian()
            }
            if let index = CommandLine.arguments.firstIndex(of: "-route"),
               index + 1 < CommandLine.arguments.count,
               let requested = AppRoute(rawValue: CommandLine.arguments[index + 1]) {
                route = requested
            }
        } catch {
            services = nil
            startupError = (error as? LocalizedError)?.errorDescription ?? "\(error)"
        }
    }

    var s: AppServices { services! }

    var openTasks: [TaskItem] { tasks.filter(\.isOpen) }
    var todayQuote: DailyQuote { QuoteLibrary.quote(for: Date(), offset: quoteOffset) }
    var latestSleep: SleepRecord? { sleepRecords.first }
    var todayReadingMinutes: Int { todayReadingSessions.reduce(0) { $0 + $1.minutes } }
    var newInboxCount: Int { inboxItems.filter { $0.status == .new }.count }

    func refresh() {
        guard let services else { return }
        today = LocalDate(date: Date(), zone: .current)
        focusItems = services.tasks.focusItems(on: today)
            todayEvents = services.calendar.occurrences(on: today)
            todayBlocks = services.calendar.blocks(on: today)
            todayActivities = services.calendar.activities(on: today)
            todayReadingSessions = services.library.sessions(on: today)
            todayWorkouts = services.health.workouts(on: today)
            runningActivity = services.calendar.runningActivity()
            todayReflection = services.reflection.existingJournalEntry(kind: .dailyReflection, localDate: today.value)

            tasks = services.tasks.list(.all, limit: 2000)
            books = services.library.books()
            collections = services.library.collections()
            notes = services.reflection.notes()
            decisions = services.reflection.decisions()
            principles = services.reflection.principles()
            inboxItems = services.inbox.items(status: nil)
            workouts = services.health.workouts(limit: 200)
            sleepRecords = services.health.sleepRecords(limit: 180)
            capabilities = services.growth.capabilities(includeInactive: true)
            goals = services.growth.goals()
            sources = services.library.sources()
            sourceItems = services.library.sourceItems()
            people = services.library.people()
        revision += 1
        scheduleReminders()
    }

    func backupBeforeQuit() {
        guard let services else { return }
        let last = services.settings.int("last_backup_at") ?? 0
        let now = Int(DateUtils.nowMillis())
        guard now - last >= 2 * 3600 * 1000 else { return }
        if (try? services.backup.createSnapshot()) != nil {
            try? services.settings.set("last_backup_date", today.value)
            try? services.settings.set("last_backup_at", String(now))
        }
    }

    private func runDailyBackupIfNeeded() {
        guard let services, services.settings.bool("auto_backup_daily", default: true) else { return }
        let todayKey = today.value
        guard services.settings.string("last_backup_date") != todayKey else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let services = self.services else { return }
            if (try? services.backup.createSnapshot()) != nil {
                try? services.settings.set("last_backup_date", todayKey)
                try? services.settings.set("last_backup_at", String(DateUtils.nowMillis()))
            }
        }
    }

    private func scheduleReminders() {
        reminderTask?.cancel()
        reminderTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled, let services else { return }
            let events = services.calendar.occurrences(from: Date(), to: Date().addingTimeInterval(14 * 86400))
            await ReminderScheduler.shared.refreshStatus()
            ReminderScheduler.shared.reschedule(occurrences: events)
            ReminderScheduler.shared.scheduleDailyQuote()
            ReminderScheduler.shared.scheduleDailyReview()
        }
    }

    func requestNotificationPermission() async {
        await ReminderScheduler.shared.requestPermission()
        scheduleReminders()
    }

    func report(_ error: Error) {
        if let domain = error as? DomainError {
            errorMessage = domain.errorDescription
        } else {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "\(error)"
        }
    }

    func perform(_ action: (AppServices) throws -> Void, toast message: String? = nil) {
        guard let services else { return }
        do {
            try action(services)
            refresh()
            if let message { showToast(message) }
        } catch {
            report(error)
        }
    }

    func performValue<T>(_ action: (AppServices) throws -> T) -> T? {
        guard let services else { return nil }
        do {
            let value = try action(services)
            refresh()
            return value
        } catch {
            report(error)
            return nil
        }
    }

    func showToast(_ message: String) {
        toast = message
        let captured = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
            if self?.toast == captured { self?.toast = nil }
        }
    }

    // MARK: - Navigation helpers

    func open(_ route: AppRoute) {
        if self.route == route {
            clearSelection(for: route)
        } else {
            self.route = route
        }
    }

    /// 切换模块时清掉上一个模块的详情选择，避免回到书架仍停在某本书。
    func clearSelection(for route: AppRoute) {
        switch route {
        case .library:
            selectedBookID = nil
        case .calendar:
            selectedOccurrence = nil
            selectedTaskID = nil
        case .reflection:
            selectedNoteID = nil
        case .today:
            selectedTaskID = nil
        default:
            break
        }
    }

    func newItemForCurrentRoute() {
        switch route {
        case .today: sheet = .newTask()
        case .calendar: sheet = .newEvent()
        case .inbox: sheet = .quickCapture
        case .library: sheet = .newBook
        case .reflection: sheet = .newNote(kind: .thinkingNote)
        case .health: sheet = .quickCapture
        case .growth: sheet = .newNote(kind: .thinkingNote)
        case .insights: refresh()
        case .settings: break
        }
    }

    func searchScope() -> SearchScope {
        switch route {
        case .library: return .books
        case .reflection: return .notes
        case .inbox: return .all
        default: return .all
        }
    }

    func book(id: String) -> Book? { books.first { $0.id == id } }

    func coverImage(for book: Book) -> NSImage? {
        guard let attachmentID = book.coverAttachmentID else { return nil }
        let key = attachmentID as NSString
        if let cached = coverCache.object(forKey: key) { return cached }
        guard let url = services?.attachments.fileURL(id: attachmentID),
              let image = NSImage(contentsOf: url) else { return nil }
        coverCache.setObject(image, forKey: key)
        return image
    }

    func invalidateCoverCache() {
        coverCache.removeAllObjects()
    }

    // MARK: - AI provider

    var aiProvider: String { services?.settings.string("ai_provider") ?? "local" }

    func deepSeekConfig() -> DeepSeekConfig? {
        guard let key = KeychainStore.get("deepseek-api-key"), !key.isEmpty else { return nil }
        let model = services?.settings.string("ai_model") ?? "deepseek-chat"
        let base = URL(string: services?.settings.string("ai_base_url") ?? "https://api.deepseek.com")
            ?? URL(string: "https://api.deepseek.com")!
        return DeepSeekConfig(apiKey: key, model: model, baseURL: base)
    }

    // MARK: - Obsidian (one-way export)

    var obsidianVaultURL: URL? {
        guard let path = UserDefaults.standard.string(forKey: "obsidian_vault_path"), !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    var obsidianEnabled: Bool {
        UserDefaults.standard.bool(forKey: "obsidian_enabled") && obsidianVaultURL != nil
    }

    var obsidianFolder: String {
        if let value = UserDefaults.standard.object(forKey: "obsidian_folder") as? String { return value }
        return "GrowthOS"
    }

    func linkedBook(for note: Note) -> Book? {
        guard let services else { return nil }
        let links = services.links.links(toType: .note, toID: note.id)
        for link in links where link.fromType == .book {
            if let book = try? services.library.book(link.fromID) { return book }
        }
        return nil
    }

    @discardableResult
    func syncNoteToObsidian(_ noteID: String, silent: Bool = true) -> URL? {
        guard obsidianEnabled, let vault = obsidianVaultURL,
              let services, let note = try? services.reflection.note(noteID) else { return nil }
        do {
            return try ObsidianExporter.export(note: note, book: linkedBook(for: note), vaultURL: vault, folder: obsidianFolder)
        } catch {
            if !silent { report(error) }
            return nil
        }
    }

    func syncAllToObsidian() {
        guard let vault = obsidianVaultURL, let services else {
            showToast("请先在设置中选择 Obsidian Vault")
            return
        }
        var count = 0
        do {
            for note in services.reflection.notes(limit: 5000) {
                _ = try ObsidianExporter.export(note: note, book: linkedBook(for: note), vaultURL: vault, folder: obsidianFolder)
                count += 1
            }
            showToast("已同步 \(count) 篇笔记到 Obsidian")
        } catch {
            report(error)
        }
    }
    func note(id: String) -> Note? { notes.first { $0.id == id } }
    func task(id: String) -> TaskItem? { tasks.first { $0.id == id } }

    func completeOnboarding(firstTaskTitle: String?, goalTitle: String?) {
        perform { app in
            try app.markOnboardingComplete()
            var goalID: String?
            if let goalTitle, !goalTitle.trimmingCharacters(in: .whitespaces).isEmpty {
                goalID = try app.growth.createGoal(title: goalTitle, direction: "", outcome: "", startDate: nil, endDate: nil, reviewDate: nil)
            }
            if let firstTaskTitle, !firstTaskTitle.trimmingCharacters(in: .whitespaces).isEmpty {
                let task = try app.tasks.create(title: firstTaskTitle, goalID: goalID)
                _ = try app.tasks.addFocus(taskID: task.id, on: LocalDate(date: Date(), zone: .current))
            }
        }
        showOnboarding = false
        route = .today
    }

    func backupNow() -> URL? {
        guard let services else { return nil }
        do {
            let result = try services.backup.createSnapshot()
            showToast("已创建备份：\(result.url.lastPathComponent)")
            return result.url
        } catch {
            report(error)
            return nil
        }
    }

    func verifyLatestBackup() {
        guard let services else { return }
        guard let latest = services.backup.snapshots().first else {
            showToast("还没有备份快照")
            return
        }
        do {
            _ = try services.backup.verify(snapshot: latest)
            showToast("备份校验通过：\(latest.lastPathComponent)")
        } catch {
            report(error)
        }
    }

    func exportAll() {
        perform({ app in
            let result = try app.export.exportAll()
            NSWorkspace.shared.activateFileViewerSelecting([result.url])
        }, toast: "已导出完整数据（JSONL + Markdown + 附件 + ICS）")
    }

    func revealDataFolder() {
        guard let services else { return }
        NSWorkspace.shared.activateFileViewerSelecting([services.env.root])
    }
}
