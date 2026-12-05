import Foundation

public final class SeedService {
    private let pool: DatabasePool
    private let library: LibraryService
    private let growth: GrowthService
    private let attachments: AttachmentStore?
    private let coverDirectory: URL?

    public init(pool: DatabasePool, library: LibraryService, growth: GrowthService,
                attachments: AttachmentStore? = nil, coverDirectory: URL? = nil) {
        self.pool = pool
        self.library = library
        self.growth = growth
        self.attachments = attachments
        self.coverDirectory = coverDirectory
    }

    public func seedIfNeeded() {
        seedCapabilities()
        seedLibrary()
        seedSources()
        seedWorkoutTemplates()
        backfillCovers()
    }

    /// 给没有封面的种子书补充系列封面；不覆盖用户自选封面。
    private func backfillCovers() {
        guard let attachments, let coverDirectory else { return }
        if let row = try? pool.read({ db in
            try db.query("SELECT value FROM app_settings WHERE key = 'series_covers_backfilled';").first
        }), row.text("value") == "1" {
            return
        }
        for book in library.books() where book.coverAttachmentID == nil {
            guard let isbn = book.isbn13 else { continue }
            let url = coverDirectory.appendingPathComponent("\(isbn).jpg")
            guard FileManager.default.fileExists(atPath: url.path),
                  let data = try? Data(contentsOf: url) else { continue }
            guard let record = try? attachments.save(data: data, mime: "image/jpeg") else { continue }
            try? library.setCover(book.id, attachmentID: record.id)
        }
        try? pool.write { db in
            try db.run("INSERT OR REPLACE INTO app_settings(key, value, updated_at) VALUES('series_covers_backfilled', '1', ?);",
                       [.int(DateUtils.nowMillis())])
        }
    }

    private func seedCapabilities() {
        let count = (try? pool.read { db in Int(try db.scalarInt("SELECT COUNT(*) AS v FROM capabilities;")) }) ?? 0
        guard count == 0 else { return }
        let items: [(String, String, String, String, String, String)] = [
            ("复杂问题解决", "面对没有标准答案的问题，建立模型、确定边界、拆分子问题、寻找关键变量并给出可行解。", "系统建模；问题分解；约束识别；方案权衡；结果验证", "科研项目；系统设计；重大项目复盘；真实复杂问题拆解", "过去半年，你是否独立完成过一次复杂系统的建模、分解、方案设计和结果验证？", "证据必须指向具体的项目复盘、方案文档或可验证成果；完成任务本身只证明行动发生。"),
            ("表达沟通", "把思考转化为他人可理解、可检验、可采纳的表达。", "结构化写作；论证组织；公开表达；倾听与反馈", "独立写作；汇报；教学；访谈", "你最近一次让读者改变判断的表达是什么？它做对了什么？", "文章、报告、演讲、决策备忘录均可作为证据；阅读量不算表达能力证据。"),
            ("商业金融认知", "理解企业、资本、市场与周期的运行机制，形成独立判断。", "商业模式分析；财务与估值；行业结构；风险与周期", "公司研究；年报与股东信；行业访谈；投资备忘录", "你能否用一个模型解释一家公司的竞争优势及其脆弱点？", "证据应指向独立分析或决策，而非转述他人观点；推荐来源需可追溯。"),
            ("执行与目标", "把模糊目标转化为明确行动并持续推进，对结果负责。", "目标拆解；优先级；节奏管理；复盘调整", "季度目标；周计划；重大项目推进", "你最近一次按期交付的关键因素是什么？如果重来会改变什么？", "计划兑现、里程碑与交付物是证据；忙碌时长不是执行力的证据。"),
            ("逻辑因果", "区分相关与因果，检验证据与推理，识别认知偏差。", "因果推断；论证分析；反事实思考；偏差识别", "决策日志；实验；论文阅读；复盘", "你上一次推翻自己判断时，依靠的是什么证据？", "决策复盘、实验记录、论证文章可作为证据；结论正确但推理错误不算。"),
            ("身心基础", "通过训练、睡眠与恢复维持长期学习与创造能力。", "力量训练；有氧；睡眠规律；精力管理", "每周训练；睡眠记录；精力观察", "过去一个月，训练与睡眠的哪些变化影响了你的工作状态？", "训练记录与睡眠记录是事实；不得由时长自动推断健康或能力。"),
            ("阅读学习", "从书籍、课程与访谈中形成自己的框架，并转化为输出。", "主题阅读；笔记提炼；质疑与应用；知识输出", "阅读路线；读书笔记；独立文章", "最近一本书改变了你哪个判断或做法？", "阅读时长与数量只是投入；有解释的输出、文章或应用案例才算证据。"),
        ]
        for (index, item) in items.enumerated() {
            let id = UUIDv7.generate()
            let now = DateUtils.nowMillis()
            try? pool.write { db in
                try db.run("""
                INSERT INTO capabilities(id, created_at, updated_at, name, definition, subskills, practice_methods, review_prompt, evidence_policy, sort_order)
                VALUES (?,?,?,?,?,?,?,?,?,?);
""",
                [.text(id), .int(now), .int(now), .text(item.0), .text(item.1), .text(item.2), .text(item.3), .text(item.4), .text(item.5), .int(Int64(index))])
            }
        }
    }

    private struct SeedBook {
        let title: String
        let authors: [String]
        let isbn: String
        let year: Int
        let pages: Double
        let route: Int
    }

    private func seedLibrary() {
        let count = (try? pool.read { db in Int(try db.scalarInt("SELECT COUNT(*) AS v FROM books WHERE deleted_at IS NULL;")) }) ?? 0
        guard count == 0 else { return }

        let routes = [
            ("复杂问题与系统思维", "复杂问题解决"),
            ("逻辑、因果与判断", "逻辑因果"),
            ("表达与写作", "表达沟通"),
            ("金融、商业与经济", "商业金融认知"),
            ("执行与组织", "执行与目标"),
            ("历史、社会与世界认知", "阅读学习"),
            ("健康、运动与生活", "身心基础"),
        ]
        var collectionIDs: [String] = []
        for (index, route) in routes.enumerated() {
            let id = UUIDv7.generate()
            let now = DateUtils.nowMillis()
            try? pool.write { db in
                try db.run("INSERT INTO collections(id, created_at, updated_at, name, kind, sort_order) VALUES (?,?,?,?, 'route', ?);",
                           [.text(id), .int(now), .int(now), .text(route.0), .int(Int64(index))])
            }
            collectionIDs.append(id)
        }

        let seeds: [SeedBook] = [
            SeedBook(title: "Thinking in Systems", authors: ["Donella Meadows"], isbn: "9781603580557", year: 2008, pages: 240, route: 0),
            SeedBook(title: "The Fifth Discipline", authors: ["Peter M. Senge"], isbn: "9780385517256", year: 2006, pages: 445, route: 0),
            SeedBook(title: "The Model Thinker", authors: ["Scott E. Page"], isbn: "9780465094622", year: 2018, pages: 448, route: 0),
            SeedBook(title: "The Book of Why", authors: ["Judea Pearl", "Dana Mackenzie"], isbn: "9780465097609", year: 2018, pages: 432, route: 1),
            SeedBook(title: "Superforecasting", authors: ["Philip E. Tetlock", "Dan Gardner"], isbn: "9780804136693", year: 2015, pages: 352, route: 1),
            SeedBook(title: "The Scout Mindset", authors: ["Julia Galef"], isbn: "9780735217553", year: 2021, pages: 288, route: 1),
            SeedBook(title: "The Pyramid Principle", authors: ["Barbara Minto"], isbn: "9781292372266", year: 2021, pages: 240, route: 2),
            SeedBook(title: "On Writing Well", authors: ["William Zinsser"], isbn: "9780060891541", year: 2006, pages: 336, route: 2),
            SeedBook(title: "Made to Stick", authors: ["Chip Heath", "Dan Heath"], isbn: "9781400064281", year: 2007, pages: 336, route: 2),
            SeedBook(title: "Business Adventures", authors: ["John Brooks"], isbn: "9781440673498", year: 2014, pages: 468, route: 3),
            SeedBook(title: "The Outsiders", authors: ["William N. Thorndike"], isbn: "9781422162675", year: 2012, pages: 256, route: 3),
            SeedBook(title: "The Most Important Thing", authors: ["Howard Marks"], isbn: "9780231153683", year: 2011, pages: 248, route: 3),
            SeedBook(title: "The Effective Executive", authors: ["Peter F. Drucker"], isbn: "9780060833459", year: 2006, pages: 208, route: 4),
            SeedBook(title: "High Output Management", authors: ["Andrew S. Grove"], isbn: "9780679762881", year: 1995, pages: 272, route: 4),
            SeedBook(title: "Atomic Habits", authors: ["James Clear"], isbn: "9780735211292", year: 2018, pages: 320, route: 4),
            SeedBook(title: "Sapiens", authors: ["Yuval Noah Harari"], isbn: "9780062316097", year: 2015, pages: 464, route: 5),
            SeedBook(title: "Factfulness", authors: ["Hans Rosling"], isbn: "9781250123565", year: 2018, pages: 352, route: 5),
            SeedBook(title: "The Beginning of Infinity", authors: ["David Deutsch"], isbn: "9780143121350", year: 2012, pages: 496, route: 5),
            SeedBook(title: "Why We Sleep", authors: ["Matthew Walker"], isbn: "9781501144318", year: 2017, pages: 368, route: 6),
            SeedBook(title: "Outlive", authors: ["Peter Attia", "Bill Gifford"], isbn: "9780593236598", year: 2023, pages: 496, route: 6),
            SeedBook(title: "The Joy of Movement", authors: ["Kelly McGonigal"], isbn: "9780525534129", year: 2019, pages: 272, route: 6),
        ]

        for seed in seeds {
            let isbn = ISBN.isValid(seed.isbn) ? seed.isbn : nil
            let candidate = BookCandidate(
                title: seed.title, isbn: isbn, authors: seed.authors, language: "en",
                publishYear: seed.year,
                readingReason: "蓝图种子路线：\(routes[seed.route].0) · 待人工核验后阅读",
                sourceNote: "GrowthOS 蓝图种子书单（未核验个人推荐，仅作候选）",
                totalUnits: seed.pages
            )
            guard let book = try? library.add(candidate, duplicateDecision: .createAnyway) else { continue }
            if seed.route < collectionIDs.count {
                try? library.addToCollection(bookID: book.id, collectionID: collectionIDs[seed.route])
            }
        }
    }

    private func seedSources() {
        let count = (try? pool.read { db in Int(try db.scalarInt("SELECT COUNT(*) AS v FROM people;")) }) ?? 0
        guard count == 0 else { return }
        let people: [(String, String, String)] = [
            ("Bill Gates", "科技、科学、教育、全球发展", "https://www.gatesnotes.com/"),
            ("Warren Buffett", "商业、资本配置、长期投资", "https://www.berkshirehathaway.com/"),
            ("Charlie Munger", "商业、思维模型、长期主义", "https://www.berkshirehathaway.com/"),
            ("Howard Marks", "风险、周期、投资心理", "https://www.oaktreecapital.com/insights"),
            ("Naval Ravikant", "财富、学习、认知、人生", "https://nav.al/"),
            ("Paul Graham", "创业、思考、写作", "https://paulgraham.com/"),
            ("Shane Parrish", "思维模型、决策、复杂问题", "https://fs.blog/"),
            ("Tim Ferriss", "学习方法、访谈、人物经验", "https://tim.blog/"),
            ("Ben Thompson", "科技产业、商业战略", "https://stratechery.com/"),
            ("Patrick O'Shaughnessy", "投资人、企业家、商业模式", "https://www.joincolossus.com/"),
        ]
        var personIDs: [String: String] = [:]
        for person in people {
            let id = UUIDv7.generate()
            let now = DateUtils.nowMillis()
            try? pool.write { db in
                try db.run("INSERT INTO people(id, created_at, updated_at, name, expertise, website) VALUES (?,?,?,?,?,?);",
                           [.text(id), .int(now), .int(now), .text(person.0), .text(person.1), .text(person.2)])
                personIDs[person.0] = id
            }
        }
        let sources: [(String, String, String, String, String?)] = [
            ("Gates Notes", "blog", "https://www.gatesnotes.com/", "https://www.gatesnotes.com/rss", "Bill Gates"),
            ("Berkshire Hathaway — Shareholder Letters", "website", "https://www.berkshirehathaway.com/letters/letters.html", "", "Warren Buffett"),
            ("Oaktree Insights", "blog", "https://www.oaktreecapital.com/insights", "", "Howard Marks"),
            ("Naval", "blog", "https://nav.al/", "https://nav.al/feed", "Naval Ravikant"),
            ("Paul Graham — Essays", "blog", "https://paulgraham.com/articles.html", "http://www.aaronsw.com/2002/feeds/pgessays.rss", "Paul Graham"),
            ("Farnam Street", "blog", "https://fs.blog/", "https://fs.blog/feed/", "Shane Parrish"),
            ("The Knowledge Project", "podcast", "https://fs.blog/knowledge-project-podcast/", "", "Shane Parrish"),
            ("The Tim Ferriss Show", "podcast", "https://tim.blog/podcast/", "https://tim.blog/feed/", "Tim Ferriss"),
            ("Stratechery", "blog", "https://stratechery.com/", "https://stratechery.com/feed/", "Ben Thompson"),
            ("Invest Like the Best", "podcast", "https://www.joincolossus.com/episodes", "", "Patrick O'Shaughnessy"),
            ("Acquired", "podcast", "https://www.acquired.fm/", "https://www.acquired.fm/episodes?format=rss", nil),
        ]
        for source in sources {
            let id = UUIDv7.generate()
            let now = DateUtils.nowMillis()
            try? pool.write { db in
                try db.run("INSERT INTO sources(id, created_at, updated_at, name, kind, url, feed_url, owner_person_id, description) VALUES (?,?,?,?,?,?,?,?,?);",
                           [.text(id), .int(now), .int(now), .text(source.0), .text(source.1), .text(source.2), .text(source.3),
                            source.4.flatMap { personIDs[$0] }.map(SQLValue.text) ?? .null, .text("蓝图研究队列来源；抓取前需逐站核验条款")])
            }
        }
    }

    private func seedWorkoutTemplates() {
        let count = (try? pool.read { db in Int(try db.scalarInt("SELECT COUNT(*) AS v FROM workout_templates;")) }) ?? 0
        guard count == 0 else { return }
        let templates: [(String, String, String)] = [
            ("力量 A · 推", "strength", #"[{"name":"Bench Press","sets":4,"reps":8},{"name":"Overhead Press","sets":3,"reps":8},{"name":"Row","sets":3,"reps":10}]"#),
            ("力量 B · 腿", "strength", #"[{"name":"Squat","sets":4,"reps":8},{"name":"Romanian Deadlift","sets":3,"reps":8},{"name":"Plank","sets":3,"reps":1}]"#),
            ("有氧 · Zone 2", "cardio", #"[{"name":"Zone 2 Run","duration":40}]"#),
            ("核心与灵活性", "mobility", #"[{"name":"Hanging Leg Raise","sets":3,"reps":10},{"name":"Dead Bug","sets":3,"reps":12}]"#),
        ]
        for template in templates {
            let id = UUIDv7.generate()
            let now = DateUtils.nowMillis()
            try? pool.write { db in
                try db.run("INSERT INTO workout_templates(id, created_at, updated_at, name, type, items_json) VALUES (?,?,?,?,?,?);",
                           [.text(id), .int(now), .int(now), .text(template.0), .text(template.1), .text(template.2)])
            }
        }
    }
}
