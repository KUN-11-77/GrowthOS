import Foundation

/// 组合根：UI 只依赖服务接口，不直接接触 SQL。
public final class AppServices {
    public let env: AppEnvironment
    public let pool: DatabasePool
    public let settings: SettingsService
    public let audit: AuditService
    public let attachments: AttachmentStore
    public let links: ObjectLinkService
    public let tasks: TaskService
    public let calendar: CalendarService
    public let library: LibraryService
    public let reflection: ReflectionService
    public let health: HealthService
    public let growth: GrowthService
    public let inbox: InboxService
    public let search: SearchService
    public let insights: InsightsService
    public let backup: BackupService
    public let export: ExportService
    public let ai: AIService
    public let seed: SeedService
    public let trash: TrashService

    public init(root: URL? = nil) throws {
        let env = try AppEnvironment(root: root)
        self.env = env
        let pool = try DatabasePool(path: env.databaseURL.path)
        self.pool = pool

        // 架构升级前先做数据库级备份；备份失败则中止迁移，避免半升级状态。
        let currentVersion = (try? pool.read { db in Int(try db.scalarInt("PRAGMA user_version;")) }) ?? 0
        if currentVersion > 0 && currentVersion < Migrator.latestVersion {
            let dir = env.backupsURL.appendingPathComponent("pre-migration", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let stamp = DateUtils.format(Date(), format: "yyyyMMdd-HHmmss")
            let url = dir.appendingPathComponent("growthos-v\(currentVersion)-\(stamp).sqlite")
            try pool.database.backup(to: url.path)
        }

        try Migrator.migrate(pool.database)

        let settings = SettingsService(pool: pool)
        let audit = AuditService(pool: pool)
        let attachments = AttachmentStore(env: env, pool: pool)
        let tasks = TaskService(pool: pool, audit: audit)
        let calendar = CalendarService(pool: pool, audit: audit)
        let library = LibraryService(pool: pool, audit: audit)
        let reflection = ReflectionService(pool: pool, audit: audit)
        let health = HealthService(pool: pool, audit: audit)
        let growth = GrowthService(pool: pool, audit: audit)
        let inbox = InboxService(pool: pool, tasks: tasks, calendar: calendar, library: library, reflection: reflection, audit: audit)
        let ai = AIService(pool: pool, settings: settings)
        let seed = SeedService(pool: pool, library: library, growth: growth, attachments: attachments,
                               coverDirectory: Bundle.main.resourceURL?.appendingPathComponent("Covers", isDirectory: true))

        self.settings = settings
        self.audit = audit
        self.attachments = attachments
        self.links = ObjectLinkService(pool: pool)
        self.tasks = tasks
        self.calendar = calendar
        self.library = library
        self.reflection = reflection
        self.health = health
        self.growth = growth
        self.inbox = inbox
        self.search = SearchService(pool: pool)
        self.insights = InsightsService(pool: pool)
        self.backup = BackupService(env: env, pool: pool, settings: settings)
        self.export = ExportService(env: env, pool: pool)
        self.ai = ai
        self.seed = seed
        self.trash = TrashService(pool: pool)

        seed.seedIfNeeded()
        library.backfillChineseTitles()
    }

    public func markOnboardingComplete() throws { try settings.setBool("onboarding_completed", true) }

    public func close() { pool.close() }
}
