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
        seedCuratedLists()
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
            ("系统工程与复杂问题分析", "面对没有标准答案的问题，建立系统模型、确定边界、拆分子问题、寻找关键变量并给出可行解。", "系统建模；问题分解；约束识别；方案权衡；结果验证", "科研项目；系统设计；重大项目复盘；真实复杂问题拆解", "过去半年，你是否独立完成过一次复杂系统的建模、分解、方案设计和结果验证？", "证据必须指向具体的项目复盘、方案文档或可验证成果；完成任务本身只证明行动发生。"),
            ("技术深度与数理基础", "在至少一个技术方向形成可独立推导、实现、验证与纠错的深度。", "数学推导；概率统计；优化；代码实现；调试与验证", "论文精读；从零实现；最小实验；关键模块审查", "离开 AI，你能否在白板上解释方法并独立定位一次错误？", "只有能解释、重建、修改、验证的关键实现才算技术深度证据；运行成功不等于掌握。"),
            ("独立研究与原创创造", "发现有价值的问题，形成可证伪假设，设计实验并承担完整研究问题。", "问题发现；Novelty 判断；实验设计；证据解释；论文写作", "科研项目；研究日志；论文投稿；专利", "你最近一次用实验推翻或修正自己的假设是什么？", "论文、专利、研究日志、可复现实验是证据；失败但产生信息也算。"),
            ("表达、沟通与国际协作", "把思考转化为他人可理解、可检验、可采纳的表达，并主动争取反馈。", "学术写作；公开表达；导师沟通；跨文化协作；主动争取", "组会；学术报告；论文写作；国际交流", "你最近一次主动找导师或同行争取反馈是什么？", "报告、论文、演讲、合作记录是证据；英语成绩只是基础，不等于学术表达。"),
            ("商业与社会理解", "理解企业、资本、市场、制度与人性的运行机制，形成独立判断。", "商业模式；财务与周期；产业竞争；组织激励；社会结构", "公司研究；年报；行业访谈；政策与历史阅读", "你能否独立解释一家公司的优势、脆弱点与利益相关者？", "独立分析、决策备忘录与可追溯案例是证据；转述观点和读书数量不算。"),
            ("身心健康与精力", "通过训练、睡眠、恢复与边界维持长期学习与创造能力。", "力量训练；有氧；睡眠规律；精力管理；工作边界", "每周训练；睡眠记录；精力观察；恢复安排", "过去一个月，训练与睡眠的哪些变化影响了你的工作状态？", "训练与睡眠记录是事实；不得由时长自动推断健康或能力。"),
            ("关系与生活质量", "保护家庭、亲密关系、友谊与生活体验，使长期成长不以牺牲生活为代价。", "家庭陪伴；关系维护；生活体验；边界与自由", "固定家庭时间；重要关系复盘；旅行与体验；拒绝不合理消耗", "过去一个月，你为重要关系留出了哪些不可被工作侵占的时间？", "这是约束项，不作为可打分的 KPI；用真实时间与经历记录。"),
        ]
        for (index, item) in items.enumerated() {
            let id = UUIDv7.generate()
            let now = DateUtils.nowMillis()
            try? pool.write { db in
                try db.run("""
                INSERT INTO capabilities(id, created_at, updated_at, name, definition, subskills, practice_methods, review_prompt, evidence_policy, sort_order, layer)
                VALUES (?,?,?,?,?,?,?,?,?,?,?);
""",
                [.text(id), .int(now), .int(now), .text(item.0), .text(item.1), .text(item.2), .text(item.3), .text(item.4), .text(item.5), .int(Int64(index)),
                 .text((item.0 == "身心健康与精力" || item.0 == "关系与生活质量") ? "support" : "core")])
            }
        }
    }

    private func seedCuratedLists() {
        let count = (try? pool.read { db in Int(try db.scalarInt("SELECT COUNT(*) AS v FROM collections WHERE is_curated = 1;")) }) ?? 0
        guard count == 0 else { return }
        let lists: [(name: String, curator: String, source: String, description: String, isbns: [String])] = [
            ("未来 3 个月 · 12 本", "GrowthOS 编辑部", "按每周一本排布，覆盖系统、商业、科技、写作、统计与健康",
             "每周一本。顺序可按你的兴趣调整；这是阅读计划，不是打卡任务。",
             ["9781603580557", "9781422162675", "9787508649719", "9781422196021", "9780062316097", "9787508633558",
              "9780060891541", "9781541618510", "9781501144318", "9787508671178", "9780143121350", "9781455586691"]),
            ("科技精英 · 创业与产品", "Ben Horowitz / Marc Andreessen / Reid Hoffman / Peter Thiel",
             "a16z、YC 与创业者公开访谈（逐条核验中）",
             "创业、组织、产品与科技史。多人物线索，不代表某一条具体推荐。",
             ["9780062273208", "9787508649719", "9780307887894", "9781476708690", "9780596006624", "9780679762881", "9781491973899"]),
            ("AI 与计算", "Sam Altman / Jensen Huang / Elon Musk",
             "公开访谈与行业书单（逐条核验中）",
             "AI、算力、风险与长期影响。含一本科幻经典作为想象边界。",
             ["9780199678112", "9781101946596", "9780393868333", "9780593716717", "9781524742676", "9780393239355", "9781982115852"]),
            ("比尔·盖茨 · 科学与社会", "比尔·盖茨", "Gates Notes 公开书单与书评（逐条核验中）",
             "科学、历史与全球发展。书名与出处保留，推荐语境待核验。",
             ["9780062316097", "9781250123565", "9780525427575", "9780143121350", "9780393317558"]),
            ("查理·芒格 · 多元思维模型", "查理·芒格", "《穷查理宝典》与股东会公开表述（逐条核验中）",
             "多元思维模型、激励机制与判断力。含中文版《穷查理宝典》。",
             ["9787508671178", "9780060555665", "9780062937650", "9781422162675", "9781603580557", "9780465094622"]),
            ("沃伦·巴菲特 · 商业与资本", "沃伦·巴菲特", "Berkshire 股东信与公开访谈（逐条核验中）",
             "商业、资本配置与长期持有。以原始股东信与访谈为主线。",
             ["9780060555665", "9781440673498", "9781422162675", "9780231153683", "9780857197689"]),
            ("纳瓦尔 · 财富与认知", "Naval Ravikant", "《纳瓦尔宝典》与公开播客（逐条核验中）",
             "财富、特定知识与长期游戏。",
             ["9780143121350", "9780062316097", "9787508671178", "9780812973815"]),
            ("保罗·格雷厄姆 · 创业与写作", "Paul Graham", "Paul Graham Essays 与公开访谈（逐条核验中）",
             "创业、写作与独立思考。",
             ["9787508649719", "9780307887894", "9780062273208", "9781476708690", "9781451648539", "9780060891541", "9780385480017"]),
            ("霍华德·马克斯 · 风险与周期", "霍华德·马克斯", "Oaktree 投资备忘录（逐条核验中）",
             "风险、周期与第二层次思维。",
             ["9780231153683", "9780060555665", "9780812973815", "9780735216358", "9781440673498"]),
            ("Shane Parrish · 决策与判断", "Shane Parrish", "Farnam Street 公开内容（逐条核验中）",
             "决策、概率与模型。",
             ["9781603580557", "9780465094622", "9780804136693", "9780735217553", "9781541618510", "9780316451406"]),
            ("Tim Ferriss · 学习与执行", "Tim Ferriss", "The Tim Ferriss Show 公开访谈（逐条核验中）",
             "学习、习惯与高产出。",
             ["9781455586691", "9780735211292", "9781501111112", "9780345472328", "9780735214484", "9780316017930", "9780061339202"]),
            ("本·霍洛维茨 · 科技创业", "本·霍洛维茨", "a16z 公开访谈与书单（逐条核验中）",
             "科技公司的创业、组织与产品。",
             ["9780062273208", "9787508649719", "9780307887894", "9781476708690", "9781451648539", "9780679762881"]),
        ]
        for list in lists {
            _ = try? library.createCuratedCollection(name: list.name, curator: list.curator, sourceNote: list.source,
                                                     description: list.description, isbns: list.isbns)
        }
    }

    private struct SeedBook {
        let title: String
        let authors: [String]
        let isbn: String
        let year: Int
        let pages: Double
        let route: Int
        var language: String = "en"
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

            SeedBook(title: "The Innovators", authors: ["Walter Isaacson"], isbn: "9781476708690", year: 2014, pages: 544, route: 0),
            SeedBook(title: "Steve Jobs", authors: ["Walter Isaacson"], isbn: "9781451648539", year: 2011, pages: 656, route: 3),
            SeedBook(title: "The Lean Startup", authors: ["Eric Ries"], isbn: "9780307887894", year: 2011, pages: 336, route: 4),
            SeedBook(title: "The Hard Thing About Hard Things", authors: ["Ben Horowitz"], isbn: "9780062273208", year: 2014, pages: 304, route: 4),
            SeedBook(title: "Good to Great", authors: ["Jim Collins"], isbn: "9780066620992", year: 2001, pages: 320, route: 3),
            SeedBook(title: "Influence", authors: ["Robert B. Cialdini"], isbn: "9780062937650", year: 2021, pages: 592, route: 1),
            SeedBook(title: "Deep Work", authors: ["Cal Newport"], isbn: "9781455586691", year: 2016, pages: 304, route: 4),
            SeedBook(title: "The Psychology of Money", authors: ["Morgan Housel"], isbn: "9780857197689", year: 2020, pages: 256, route: 3),
            SeedBook(title: "The Intelligent Investor", authors: ["Benjamin Graham"], isbn: "9780060555665", year: 2003, pages: 640, route: 3),
            SeedBook(title: "The Black Swan", authors: ["Nassim Nicholas Taleb"], isbn: "9780812973815", year: 2007, pages: 444, route: 1),
            SeedBook(title: "Thinking in Bets", authors: ["Annie Duke"], isbn: "9780735216358", year: 2018, pages: 288, route: 1),
            SeedBook(title: "Range", authors: ["David Epstein"], isbn: "9780735214484", year: 2019, pages: 352, route: 0),
            SeedBook(title: "Outliers", authors: ["Malcolm Gladwell"], isbn: "9780316017930", year: 2008, pages: 336, route: 5),
            SeedBook(title: "Grit", authors: ["Angela Duckworth"], isbn: "9781501111112", year: 2016, pages: 352, route: 4),
            SeedBook(title: "Mindset", authors: ["Carol S. Dweck"], isbn: "9780345472328", year: 2006, pages: 320, route: 6),
            SeedBook(title: "Flow", authors: ["Mihaly Csikszentmihalyi"], isbn: "9780061339202", year: 1990, pages: 336, route: 6),
            SeedBook(title: "Guns, Germs, and Steel", authors: ["Jared Diamond"], isbn: "9780393317558", year: 1997, pages: 480, route: 5),
            SeedBook(title: "Enlightenment Now", authors: ["Steven Pinker"], isbn: "9780525427575", year: 2018, pages: 576, route: 5),
            SeedBook(title: "The Signal and the Noise", authors: ["Nate Silver"], isbn: "9781594204111", year: 2012, pages: 544, route: 1),
            SeedBook(title: "Bird by Bird", authors: ["Anne Lamott"], isbn: "9780385480017", year: 1994, pages: 272, route: 2),
            SeedBook(title: "The Elements of Style", authors: ["William Strunk Jr.", "E. B. White"], isbn: "9780205309023", year: 1999, pages: 105, route: 2),
            SeedBook(title: "The Art of Statistics", authors: ["David Spiegelhalter"], isbn: "9781541618510", year: 2019, pages: 448, route: 1),
            SeedBook(title: "Noise", authors: ["Daniel Kahneman", "Olivier Sibony", "Cass R. Sunstein"], isbn: "9780316451406", year: 2021, pages: 464, route: 1),

            SeedBook(title: "The Innovator's Dilemma", authors: ["Clayton M. Christensen"], isbn: "9781422196021", year: 2013, pages: 288, route: 3),
            SeedBook(title: "The Three-Body Problem", authors: ["Cixin Liu"], isbn: "9780765382030", year: 2014, pages: 416, route: 5),
            SeedBook(title: "The Idea Factory", authors: ["Jon Gertner"], isbn: "9781594203497", year: 2012, pages: 432, route: 0),
            SeedBook(title: "The Mythical Man-Month", authors: ["Frederick P. Brooks Jr."], isbn: "9780201835953", year: 1995, pages: 322, route: 4),
            SeedBook(title: "Hackers & Painters", authors: ["Paul Graham"], isbn: "9780596006624", year: 2004, pages: 272, route: 4),
            SeedBook(title: "Designing Data-Intensive Applications", authors: ["Martin Kleppmann"], isbn: "9781449373320", year: 2017, pages: 616, route: 0),
            SeedBook(title: "The Manager's Path", authors: ["Camille Fournier"], isbn: "9781491973899", year: 2017, pages: 246, route: 4),
            SeedBook(title: "Superintelligence", authors: ["Nick Bostrom"], isbn: "9780199678112", year: 2014, pages: 352, route: 1),
            SeedBook(title: "Life 3.0", authors: ["Max Tegmark"], isbn: "9781101946596", year: 2017, pages: 384, route: 1),
            SeedBook(title: "The Alignment Problem", authors: ["Brian Christian"], isbn: "9780393868333", year: 2020, pages: 476, route: 1),
            SeedBook(title: "Co-Intelligence", authors: ["Ethan Mollick"], isbn: "9780593716717", year: 2024, pages: 256, route: 1),
            SeedBook(title: "The Second Machine Age", authors: ["Erik Brynjolfsson", "Andrew McAfee"], isbn: "9780393239355", year: 2014, pages: 320, route: 3),
            SeedBook(title: "Genius Makers", authors: ["Cade Metz"], isbn: "9781524742676", year: 2021, pages: 384, route: 0),
            SeedBook(title: "The Code Breaker", authors: ["Walter Isaacson"], isbn: "9781982115852", year: 2021, pages: 560, route: 3),
            SeedBook(title: "Structures", authors: ["J. E. Gordon"], isbn: "9780306812835", year: 2003, pages: 424, route: 0),
            SeedBook(title: "Foundation", authors: ["Isaac Asimov"], isbn: "9780553293357", year: 1991, pages: 296, route: 5),
            SeedBook(title: "The Hitchhiker's Guide to the Galaxy", authors: ["Douglas Adams"], isbn: "9780345391803", year: 1995, pages: 224, route: 5),

            // 中文版 · 同一套阅读路线
            SeedBook(title: "思考，快与慢", authors: ["丹尼尔·卡尼曼"], isbn: "9787508633558", year: 2012, pages: 418, route: 1, language: "zh"),
            SeedBook(title: "人类简史", authors: ["尤瓦尔·赫拉利"], isbn: "9787508647357", year: 2014, pages: 440, route: 5, language: "zh"),
            SeedBook(title: "未来简史", authors: ["尤瓦尔·赫拉利"], isbn: "9787508672069", year: 2017, pages: 416, route: 5, language: "zh"),
            SeedBook(title: "从0到1", authors: ["彼得·蒂尔", "布莱克·马斯特斯"], isbn: "9787508649719", year: 2015, pages: 224, route: 3, language: "zh"),
            SeedBook(title: "高效能人士的七个习惯", authors: ["史蒂芬·柯维"], isbn: "9787500649038", year: 2010, pages: 384, route: 4, language: "zh"),
            SeedBook(title: "穷查理宝典", authors: ["彼得·考夫曼"], isbn: "9787508671178", year: 2016, pages: 560, route: 3, language: "zh"),
            SeedBook(title: "卓有成效的管理者", authors: ["彼得·德鲁克"], isbn: "9787111280712", year: 2009, pages: 192, route: 4, language: "zh"),
            SeedBook(title: "被讨厌的勇气", authors: ["岸见一郎", "古贺史健"], isbn: "9787111495482", year: 2015, pages: 240, route: 6, language: "zh"),
            SeedBook(title: "管理的实践", authors: ["彼得·德鲁克"], isbn: "9787111280743", year: 2009, pages: 320, route: 4, language: "zh"),
            SeedBook(title: "基业长青", authors: ["吉姆·柯林斯", "杰里·波拉斯"], isbn: "9787508616803", year: 2009, pages: 320, route: 3, language: "zh"),
            SeedBook(title: "反脆弱", authors: ["纳西姆·尼古拉斯·塔勒布"], isbn: "9787508643335", year: 2014, pages: 480, route: 1, language: "zh"),
        ]

        for seed in seeds {
            let isbn = ISBN.isValid(seed.isbn) ? seed.isbn : nil
            let candidate = BookCandidate(
                title: seed.title, isbn: isbn, authors: seed.authors, language: seed.language,
                publishYear: seed.year,
                readingReason: "\(seed.language == "zh" ? "中文版 · " : "")蓝图种子路线：\(routes[seed.route].0) · 待人工核验后阅读",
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
