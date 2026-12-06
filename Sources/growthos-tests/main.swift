import Foundation
import GrowthOSCore

struct TestFailure: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}

var passed = 0
var failed = 0
var failures: [String] = []

func expect(_ condition: Bool, _ message: String, line: Int = #line) throws {
    if !condition { throw TestFailure(message: "第 \(line) 行：\(message)") }
}

func expectThrows(_ message: String, line: Int = #line, _ body: () throws -> Void) throws {
    do {
        try body()
        throw TestFailure(message: "第 \(line) 行：期望抛出错误但成功：\(message)")
    } catch is TestFailure {
        throw TestFailure(message: "第 \(line) 行：\(message)")
    } catch {
        return
    }
}

func test(_ name: String, _ body: () throws -> Void) {
    do {
        try body()
        passed += 1
        print("PASS  \(name)")
    } catch {
        failed += 1
        failures.append(name)
        print("FAIL  \(name)")
        print("      \((error as? TestFailure)?.message ?? "\(error)")")
    }
}

func date(_ string: String, zone: TimeZone = .current) -> Date {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = zone
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f.date(from: string)!
}

func tempRoot() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("GrowthOS-tests-\(UUID().uuidString)", isDirectory: true)
}

func withApp(_ body: (AppServices) throws -> Void) throws {
    let root = tempRoot()
    let app = try AppServices(root: root)
    defer {
        app.close()
        try? FileManager.default.removeItem(at: root)
    }
    try body(app)
}

print("GrowthOS 验收测试\n")

// MARK: 基础工具

test("UUIDv7 同毫秒高并发唯一且有序") {
    var ids = Set<String>()
    var previous: String?
    for _ in 0..<5000 {
        let id = UUIDv7.generate()
        try expect(!ids.contains(id), "UUID 重复：\(id)")
        ids.insert(id)
        if let previous { try expect(previous < id, "同毫秒 UUID 未保持字典序") }
        previous = id
    }
    try expect(ids.count == 5000, "UUID 数量不正确")
    let millis = DateUtils.nowMillis()
    let id = UUIDv7.generate()
    let parsed = UUIDv7.timestampMillis(of: id)
    try expect(parsed != nil && abs(parsed! - millis) < 2000, "UUIDv7 时间戳不可读")
}

test("ISBN 校验与规范化") {
    try expect(ISBN.isValid("978-1-60358-055-7"), "合法 ISBN 被拒绝")
    try expect(!ISBN.isValid("9781603580558"), "错误校验位被接受")
    try expect(ISBN.normalize("978 1 60358 055 7") == "9781603580557", "规范化失败")
    try expect(!ISBN.isValid("12345"), "长度不足被接受")
    try expect(ISBN.completCheckDigit("978160358055") == "9781603580557", "校验位生成失败")
}

test("日期区间、周起点与 DST 日长") {
    let shanghai = TimeZone(identifier: "Asia/Shanghai")!
    let day = LocalDate("2026-03-08")!
    let interval = DateUtils.dayInterval(day, zone: shanghai)
    try expect(interval.end.timeIntervalSince(interval.start) == 86400, "普通日长度错误")
    let ny = TimeZone(identifier: "America/New_York")!
    let dst = DateUtils.dayInterval(LocalDate("2026-03-08")!, zone: ny)
    try expect(abs(dst.end.timeIntervalSince(dst.start) - 23 * 3600) < 1, "DST 春季跳变日不是 23 小时")
    let week = DateUtils.weekInterval(containing: date("2026-03-05 12:00"), zone: shanghai)
    try expect(DateUtils.localDateString(week.start, zone: shanghai) == "2026-03-02", "周起点不是周一")
    try expect(abs(week.end.timeIntervalSince(week.start) - 7 * 86400) < 1, "周区间长度错误")
}

test("数据库迁移到 v13、外键与完整性") {
    try withApp { app in
        let version = try app.pool.read { db in try db.schemaVersion() }
        try expect(version == 13, "schema 版本应为 13，实际 \(version)")
        let integrity = try app.pool.read { db in try db.integrityCheck() }
        try expect(integrity == "ok", "完整性检查失败：\(integrity)")
        let violations = try app.pool.read { db in try db.foreignKeyViolations() }
        try expect(violations == 0, "存在外键损坏")
    }
}

test("种子：七能力、72 本中英候选书、七条阅读路线、来源人物") {
    try withApp { app in
        try expect(app.growth.capabilities().count == 7, "能力数量不是 7")
        try expect(app.library.books().count == 72, "种子书籍数量不是 72")
        try expect(app.library.books().first(where: { $0.isbn13 == "9781603580557" })?.titleZh == "系统之美", "英文书缺少中文译名")
        let languages = Set(app.library.books().map(\.language))
        try expect(languages == ["en", "zh"], "种子书籍未覆盖中英文")
        let collections = app.library.collections()
        try expect(collections.filter { !$0.isCurated }.count == 7, "阅读路线数量不是 7")
        try expect(collections.filter(\.isCurated).count == 12, "精选书单数量不是 12")
        try expect(collections.filter(\.isCurated).allSatisfy { !$0.curator.isEmpty && !$0.description.isEmpty }, "精选书单缺少策展信息")
        if let plan = collections.first(where: { $0.name.contains("3 个月") }) {
            let ordered = app.library.books(collectionID: plan.id)
            try expect(ordered.count == 12, "三个月计划不是 12 本")
            try expect(ordered.first?.title == "Thinking in Systems", "计划顺序没有按 position")
            try expect(ordered.contains { $0.language == "zh" }, "三个月计划缺少中文书")
            try expect(ordered.contains { $0.language == "en" }, "三个月计划缺少英文书")
        } else {
            throw TestFailure(message: "缺少三个月阅读计划")
        }
        try expect(app.library.people().count >= 10, "人物来源不足")
        try expect(app.library.sources().count >= 10, "内容来源不足")
    }
}

// MARK: 任务与 Focus

test("每日一句：本地曲库充足且每日轮换") {
    try expect(QuoteLibrary.all.count >= 100, "每日一句曲库不足 100 条")
    let a = QuoteLibrary.quote(for: Date(timeIntervalSince1970: 1_800_000_000))
    let b = QuoteLibrary.quote(for: Date(timeIntervalSince1970: 1_800_000_000 + 86400))
    try expect(a.id != b.id, "相邻两天没有轮换")
}

test("任务状态机与 Focus 3 上限") {
    try withApp { app in
        let task = try app.tasks.create(title: "完成系统思维笔记")
        try expect(task.status == .inbox, "新任务应处于 inbox")
        try app.tasks.plan(task.id)
        try app.tasks.start(task.id)
        try app.tasks.complete(task.id)
        try expect(try app.tasks.get(task.id).status == .done, "完成后状态不是 done")
        try app.tasks.reopen(task.id)
        try expect(try app.tasks.get(task.id).status == .planned, "重开后状态不是 planned")

        let today = LocalDate(date: Date(), zone: .current)
        var ids: [String] = [task.id]
        for index in 0..<3 {
            ids.append(try app.tasks.create(title: "候选任务 \(index)").id)
        }
        _ = try app.tasks.addFocus(taskID: ids[1], on: today)
        _ = try app.tasks.addFocus(taskID: ids[2], on: today)
        _ = try app.tasks.addFocus(taskID: ids[3], on: today)
        try expectThrows("第四项重点应被阻止") {
            _ = try app.tasks.addFocus(taskID: task.id, on: today)
        }
        try expect(app.tasks.focusItems(on: today).count == 3, "Focus 数量不正确")
        try app.tasks.removeFocus(taskID: ids[1], on: today)
        _ = try app.tasks.addFocus(taskID: task.id, on: today)

        try app.tasks.softDelete(task.id)
        try expect(!app.tasks.list(.all).contains(where: { $0.id == task.id }), "软删任务仍可见")
        try app.tasks.restore(task.id)
        try expect(app.tasks.list(.all).contains(where: { $0.id == task.id }), "恢复任务失败")
    }
}

// MARK: 日历

test("跨午夜事件在两天均出现") {
    try withApp { app in
        let zone = TimeZone(identifier: "Asia/Shanghai")!
        let start = date("2026-01-05 23:00", zone: zone)
        let end = date("2026-01-06 01:00", zone: zone)
        _ = try app.calendar.createEvent(title: "夜间写作", start: start, end: end, zoneID: zone.identifier)
        let day5 = app.calendar.occurrences(on: LocalDate("2026-01-05")!, zone: zone)
        let day6 = app.calendar.occurrences(on: LocalDate("2026-01-06")!, zone: zone)
        try expect(day5.count == 1, "1 月 5 日未显示跨日事件")
        try expect(day6.count == 1, "1 月 6 日未显示跨日事件")
    }
}

test("每周重复在 DST 前后保持墙钟 09:00") {
    try withApp { app in
        let zone = TimeZone(identifier: "America/New_York")!
        let start = date("2026-03-01 09:00", zone: zone)
        let event = try app.calendar.createEvent(title: "周日阅读", start: start,
                                                 end: start.addingTimeInterval(3600),
                                                 zoneID: zone.identifier,
                                                 recurrenceRule: "FREQ=WEEKLY;BYDAY=SU;COUNT=4")
        let occurrences = app.calendar.occurrences(from: date("2026-03-01 00:00", zone: zone),
                                                   to: date("2026-04-01 00:00", zone: zone))
        try expect(occurrences.count == 4, "每周重复数量错误：\(occurrences.count)")
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        for occurrence in occurrences {
            let hour = cal.component(.hour, from: occurrence.start)
            let minute = cal.component(.minute, from: occurrence.start)
            try expect(hour == 9 && minute == 0, "DST 后时间漂移：\(DateUtils.format(occurrence.start, format: "yyyy-MM-dd HH:mm", zone: zone))")
        }
        _ = event
    }
}

test("重复规则 COUNT / UNTIL / 月末 31 日") {
    try withApp { app in
        let zone = TimeZone(identifier: "Asia/Shanghai")!
        _ = try app.calendar.createEvent(title: "每日", start: date("2026-01-01 08:00", zone: zone),
                                         end: date("2026-01-01 08:30", zone: zone), zoneID: zone.identifier,
                                         recurrenceRule: "FREQ=DAILY;COUNT=3")
        let countOccurrences = app.calendar.occurrences(from: date("2026-01-01 00:00", zone: zone), to: date("2026-02-01 00:00", zone: zone))
        try expect(countOccurrences.filter { $0.event.title == "每日" }.count == 3, "COUNT 未生效")

        _ = try app.calendar.createEvent(title: "截至", start: date("2026-01-01 10:00", zone: zone),
                                         end: date("2026-01-01 10:30", zone: zone), zoneID: zone.identifier,
                                         recurrenceRule: "FREQ=DAILY;UNTIL=20260110T235959Z")
        let untilOccurrences = app.calendar.occurrences(from: date("2026-01-01 00:00", zone: zone), to: date("2026-02-01 00:00", zone: zone))
        try expect(untilOccurrences.filter { $0.event.title == "截至" }.count == 10, "UNTIL 未生效")

        _ = try app.calendar.createEvent(title: "月末", start: date("2026-01-31 12:00", zone: zone),
                                         end: date("2026-01-31 13:00", zone: zone), zoneID: zone.identifier,
                                         recurrenceRule: "FREQ=MONTHLY;BYMONTHDAY=31")
        let monthly = app.calendar.occurrences(from: date("2026-01-01 00:00", zone: zone), to: date("2026-05-01 00:00", zone: zone))
        let monthlyDates = monthly.filter { $0.event.title == "月末" }.map { DateUtils.localDateString($0.start, zone: zone) }
        try expect(monthlyDates == ["2026-01-31", "2026-03-31"], "月末规则错误：\(monthlyDates)")
    }
}

test("修改仅此项 / 此后，删除单个 occurrence") {
    try withApp { app in
        let zone = TimeZone(identifier: "Asia/Shanghai")!
        let event = try app.calendar.createEvent(title: "晨间", start: date("2026-01-05 09:00", zone: zone),
                                                 end: date("2026-01-05 10:00", zone: zone), zoneID: zone.identifier,
                                                 recurrenceRule: "FREQ=WEEKLY;BYDAY=MO")
        let occurrence = date("2026-01-19 09:00", zone: zone)
        try app.calendar.editOccurrence(eventID: event.id, occurrenceStart: occurrence, mode: .thisOnly,
                                        newStart: date("2026-01-19 11:00", zone: zone),
                                        newEnd: date("2026-01-19 12:00", zone: zone))
        var list = app.calendar.occurrences(from: date("2026-01-01 00:00", zone: zone), to: date("2026-02-01 00:00", zone: zone))
            .filter { $0.event.id == event.id }
        try expect(list.count == 4, "仅此项修改后数量错误")
        try expect(list.contains { DateUtils.format($0.start, format: "MM-dd HH:mm", zone: zone) == "01-19 11:00" }, "仅此项未移动")
        try expect(list.contains { DateUtils.format($0.start, format: "MM-dd HH:mm", zone: zone) == "01-26 09:00" }, "其他 occurrence 被误改")

        try app.calendar.deleteOccurrence(eventID: event.id, occurrenceStart: date("2026-01-26 09:00", zone: zone))
        list = app.calendar.occurrences(from: date("2026-01-01 00:00", zone: zone), to: date("2026-02-01 00:00", zone: zone))
            .filter { $0.event.id == event.id }
        try expect(list.count == 3, "删除单个 occurrence 失败")

        try app.calendar.editOccurrence(eventID: event.id, occurrenceStart: date("2026-02-02 09:00", zone: zone),
                                        mode: .thisAndFollowing,
                                        newStart: date("2026-02-02 14:00", zone: zone),
                                        newEnd: date("2026-02-02 15:00", zone: zone))
        let after = app.calendar.occurrences(from: date("2026-02-01 00:00", zone: zone), to: date("2026-03-01 00:00", zone: zone))
        try expect(after.contains { DateUtils.format($0.start, format: "MM-dd HH:mm", zone: zone) == "02-02 14:00" }, "此后修改未生成新序列")
        let old = after.filter { $0.event.id == event.id }
        try expect(old.isEmpty, "旧序列未在拆分点结束")
    }
}

test("时间块拖动、版本冲突与撤销") {
    try withApp { app in
        let task = try app.tasks.create(title: "写周报")
        let start = date("2026-01-05 14:00")
        let end = date("2026-01-05 15:00")
        let block = try app.calendar.createBlock(taskID: task.id, start: start, end: end)
        try expect(try app.tasks.get(task.id).status == .planned, "安排时间块后任务未变为 planned")
        let token = try app.calendar.moveBlock(block.id, newStart: start.addingTimeInterval(3600), newEnd: end.addingTimeInterval(3600), expectedVersion: block.version)
        try expectThrows("过期版本应冲突") {
            _ = try app.calendar.moveBlock(block.id, newStart: start, newEnd: end, expectedVersion: block.version)
        }
        try app.calendar.undo(token)
        let blocks = app.calendar.blocks(from: start.addingTimeInterval(-3600), to: end.addingTimeInterval(7200))
        try expect(blocks.contains { $0.id == block.id && abs($0.startAt.timeIntervalSince(start)) < 1 }, "撤销未恢复原时间")
    }
}

test("Activity 与 Task 分离：完成任务不自动生成实际耗时") {
    try withApp { app in
        let task = try app.tasks.create(title: "实验")
        try app.tasks.complete(task.id)
        let activities = app.calendar.activities(from: Date().addingTimeInterval(-86400), to: Date().addingTimeInterval(86400))
        try expect(activities.isEmpty, "完成任务自动生成了 Activity")
        let activity = try app.calendar.startActivity(kind: "实验", taskID: task.id)
        try app.calendar.stopActivity(activity.id)
        try expect(app.calendar.activities(from: Date().addingTimeInterval(-86400), to: Date().addingTimeInterval(86400)).count == 1, "手动 Activity 未记录")
    }
}

// MARK: 图书馆

test("书籍 ISBN 去重、离线手填、软删恢复") {
    try withApp { app in
        let candidate = BookCandidate(title: "测试书", isbn: "9780306406157", authors: ["作者 A"], totalUnits: 200)
        let book = try app.library.add(candidate)
        try expect(try app.library.book(book.id).authors == ["作者 A"], "作者未写入")
        try expectThrows("同 ISBN 未提示合并") {
            _ = try app.library.add(candidate, duplicateDecision: .prompt)
        }
        let merged = try app.library.add(candidate, duplicateDecision: .merge)
        try expect(merged.id == book.id, "合并后未返回原书")

        let noISBN = BookCandidate(title: "离线手填", isbn: nil, authors: ["作者 B"])
        let offline = try app.library.add(noISBN)
        try expect(offline.isbn13 == nil, "无 ISBN 书籍被错误赋值")
        try expectThrows("非法 ISBN 应拒绝") {
            _ = try app.library.add(BookCandidate(title: "坏 ISBN", isbn: "9780306406150"))
        }
        try app.library.softDelete(book.id)
        try expect(!app.library.books().contains { $0.id == book.id }, "软删书籍仍可见")
        try app.library.restore(book.id)
        try expect(app.library.books().contains { $0.id == book.id }, "恢复书籍失败")
    }
}

test("阅读记录、进度上限与重读周期") {
    try withApp { app in
        let book = try app.library.add(BookCandidate(title: "阅读测试", totalUnits: 100, progressUnit: .page))
        let start = Date()
        let end = start.addingTimeInterval(25 * 60)
        _ = try app.library.addSession(bookID: book.id, start: start, end: end, startProgress: 0, endProgress: 30)
        try expect(try app.library.book(book.id).progressValue == 30, "进度未更新")
        try expect(try app.library.book(book.id).status == .reading, "状态未变为在读")
        try expectThrows("页码超总页数应拒绝") {
            _ = try app.library.addSession(bookID: book.id, start: start, end: end, startProgress: 30, endProgress: 200)
        }
        try app.library.setStatus(book.id, .finished)
        try expect(app.library.cycles(for: book.id).contains { $0.status == "finished" }, "阅读周期未关闭")
        try app.library.setStatus(book.id, .reading)
        try expect(app.library.cycles(for: book.id).filter { $0.status == "active" }.count == 1, "重读未新建周期")
    }
}

test("候选接受保留来源并可追溯；推荐缺失证据不发布") {
    try withApp { app in
        let ranked = app.library.rank(candidates: [
            (title: "有证据", isbn: nil, hasVerifiedSource: true, topicMatch: 0.9, depth: 0.8, difficultyFit: 0.7, freshness: 0.5),
            (title: "无证据", isbn: nil, hasVerifiedSource: false, topicMatch: 0.9, depth: 0.8, difficultyFit: 0.7, freshness: 0.5),
        ])
        try expect(ranked.count == 1 && ranked[0].title == "有证据", "缺失来源证据仍发布了推荐")
        try expect(ranked[0].breakdown.count == 6, "推荐未展示分项")
    }
}

// MARK: 反思与写作

test("自动保存版本冲突、快照恢复与周复盘唯一") {
    try withApp { app in
        let note = try app.reflection.createNote(kind: .article, title: "草稿", body: "第一版")
        let v2 = try app.reflection.saveDraft(noteID: note.id, expectedVersion: note.version, body: "第二版")
        try expect(v2 == 2, "版本号未递增")
        try expectThrows("过期版本应冲突") {
            _ = try app.reflection.saveDraft(noteID: note.id, expectedVersion: note.version, body: "覆盖")
        }
        _ = try app.reflection.snapshot(noteID: note.id, reason: "manual")
        _ = try app.reflection.saveDraft(noteID: note.id, expectedVersion: nil, body: "第三版")
        let versions = app.reflection.versions(noteID: note.id)
        try expect(versions.count == 1, "快照数量错误")
        try app.reflection.restoreVersion(noteID: note.id, versionID: versions[0].id)
        try expect(try app.reflection.note(note.id).bodyMD == "第二版", "版本恢复内容错误")

        let day = LocalDate(date: Date(), zone: .current).value
        let entry1 = try app.reflection.journalEntry(kind: .weeklyReview, localDate: day)
        let entry2 = try app.reflection.journalEntry(kind: .weeklyReview, localDate: day)
        try expect(entry1.id == entry2.id, "同一周复盘被重复创建")
    }
}

test("决策复查只追加结果；原则修订保留 supersedes 链") {
    try withApp { app in
        let id = try app.reflection.createDecision(question: "是否选这个方向", context: "信息有限", options: ["A", "B"],
                                                   chosen: "A", expected: "三个月后验证", confidence: "60%",
                                                   assumptions: "A 的假设成立", disconfirming: "数据相反", reviewDate: nil)
        try app.reflection.reviewDecision(id, outcome: "结果部分符合预期")
        let decision = app.reflection.decisions().first { $0.id == id }
        try expect(decision?.question == "是否选这个方向", "复查覆盖了原问题")
        try expect(decision?.outcome == "结果部分符合预期", "结果未追加")

        let p1 = try app.reflection.createPrinciple(title: "先写再想", context: "写作", counterexamples: "纯记录", evidence: "多次验证", body: "初版")
        let p2 = try app.reflection.revisePrinciple(p1, title: "先写再想（修订）", context: "写作与决策", counterexamples: "纯记录", evidence: "更多案例", body: "修订版")
        let principles = app.reflection.principles()
        try expect(principles.contains { $0.id == p2 && $0.supersedesID == p1 }, "supersedes 链缺失")
        try expect(principles.first { $0.id == p2 }?.versionNo == 2, "原则版本号错误")
    }
}

// MARK: Inbox

test("收集 → 显式转换 → 撤销；批量逐条报告") {
    try withApp { app in
        let item = try app.inbox.capture("https://example.com/article?utm_source=x")
        try expect(item.kind == "url", "URL 未被识别为 url")
        let taskID = try app.inbox.convert(itemID: item.id, to: .task(title: "读这篇文章", due: nil))
        try expect(app.tasks.list(.all).contains { $0.id == taskID }, "转换后任务不存在")
        try expect(app.inbox.items(status: .new).isEmpty, "转换后收件项状态未更新")
        try app.inbox.undoConversion(itemID: item.id)
        try expect(app.tasks.list(.all).allSatisfy { $0.id != taskID }, "撤销后任务未软删")
        try expect(app.inbox.items(status: .new).contains { $0.id == item.id }, "撤销后收件项未恢复")

        let batch = (0..<3).map { _ in try! app.inbox.capture("批量") }
        let results = app.inbox.convertBatch(batch.map(\.id), to: .note(kind: .freeform, title: "批量笔记", body: "内容"))
        try expect(results.count == 3 && results.allSatisfy(\.success), "批量转换未逐条成功")
    }
}

// MARK: 健康与成长

test("睡眠跨午夜、中位数与缺失天数") {
    try withApp { app in
        let zone = TimeZone(identifier: "Asia/Shanghai")!
        let scored = try app.health.addSleep(sleepAt: date("2026-01-04 23:30", zone: zone), wakeAt: date("2026-01-05 07:30", zone: zone), quality: 4, energy: 4, score: 82)
        try expect(scored.score == 82, "睡眠评分未保存")
        try app.health.deleteSleep(scored.id)
        try expect(app.trash.items().contains { $0.id == scored.id && $0.kind == .sleep }, "睡眠记录未进入回收站")
        if let item = app.trash.items().first(where: { $0.id == scored.id }) {
            try app.trash.restore(item)
            try expect(app.health.sleepRecords().contains { $0.id == scored.id }, "睡眠记录未恢复")
        }
        _ = try app.health.addSleep(sleepAt: date("2026-01-05 23:00", zone: zone), wakeAt: date("2026-01-06 07:00", zone: zone), quality: 3, energy: 3)
        let stats = app.health.sleepStats(days: 7, endingAt: date("2026-01-06 12:00", zone: zone), zone: zone)
        try expect(abs((stats.median ?? 0) - 8) < 0.1, "睡眠中位数错误：\(String(describing: stats.median))")
        try expect(stats.nights == 2, "记录夜晚数错误")
        try expect(stats.missing == 5, "缺失天数错误：\(stats.missing)")
        try expectThrows("起床早于入睡应拒绝") {
            _ = try app.health.addSleep(sleepAt: date("2026-01-06 08:00", zone: zone), wakeAt: date("2026-01-06 07:00", zone: zone), quality: nil, energy: nil)
        }
    }
}

test("能力证据必须解释且链接真实对象；停用能力不丢证据") {
    try withApp { app in
        let capability = app.growth.capabilities()[0]
        let note = try app.reflection.createNote(kind: .thinkingNote, title: "一次复杂系统分析", body: "正文")
        try expectThrows("空解释应拒绝") {
            _ = try app.growth.addEvidence(capabilityID: capability.id, objectType: .note, objectID: note.id, explanation: "  ")
        }
        _ = try app.growth.addEvidence(capabilityID: capability.id, objectType: .note, objectID: note.id, explanation: "证明了能把系统拆成边界与反馈回路", confidence: "中等")
        try expect(app.growth.evidence(capabilityID: capability.id).count == 1, "证据未写入")
        try app.growth.setCapabilityActive(capability.id, active: false)
        try expect(app.growth.capabilities().allSatisfy { $0.id != capability.id }, "停用后仍出现在列表")
        try expect(app.growth.evidence(capabilityID: capability.id).count == 1, "停用能力导致证据丢失")
    }
}

// MARK: 搜索

test("本地全文搜索：中文、英文、无结果") {
    try withApp { app in
        _ = try app.reflection.createNote(kind: .thinkingNote, title: "系统思维与因果推断", body: "复杂系统存在反馈回路，不能只看相关性。")
        _ = try app.library.add(BookCandidate(title: "Thinking in Systems", authors: ["Donella Meadows"]))
        let chinese = app.search.search("系统思维")
        try expect(chinese.contains { $0.title.contains("系统思维") }, "中文子串搜索失败")
        let english = app.search.search("Thinking")
        try expect(english.contains { $0.kind == .book }, "英文搜索失败")
        try expect(app.search.search("完全不存在的词").isEmpty, "无结果搜索返回了内容")
    }
}

// MARK: 洞察

test("指标口径：零分母无百分比、阅读重叠去重、样本与缺失") {
    try withApp { app in
        let snapshot = app.insights.snapshot(range: .week)
        try expect(snapshot.taskCompletionRate == nil, "零分母仍给出完成率")
        try expect(snapshot.plannedTaskCount == 0, "零分母样本数不正确")
        try expect(snapshot.missingDays > 0, "未记录缺失天数")

        let book = try app.library.add(BookCandidate(title: "重叠测试"))
        let base = Date()
        _ = try app.library.addSession(bookID: book.id, start: base, end: base.addingTimeInterval(30 * 60))
        _ = try app.library.addSession(bookID: book.id, start: base.addingTimeInterval(15 * 60), end: base.addingTimeInterval(45 * 60))
        let after = app.insights.snapshot(range: .week)
        try expect(after.readingMinutes == 45, "重叠阅读未去重：\(after.readingMinutes)")
    }
}

// MARK: 备份 / 导出

test("备份快照验证、篡改检测与恢复") {
    try withApp { app in
        _ = try app.tasks.create(title: "备份前任务")
        let snapshot = try app.backup.createSnapshot()
        let manifest = try app.backup.verify(snapshot: snapshot.url)
        try expect(manifest.schemaVersion == 13, "快照 schema 版本错误")
        _ = try app.tasks.create(title: "备份后任务")
        try expect(app.tasks.list(.all).count == 2, "备份后任务未写入")
        try app.backup.restore(snapshot: snapshot.url)
        let titles = app.tasks.list(.all).map(\.title)
        try expect(titles == ["备份前任务"], "恢复后数据不一致：\(titles)")

        // 篡改检测
        let db = snapshot.url.appendingPathComponent("growthos.sqlite")
        var data = try Data(contentsOf: db)
        data.append(0)
        try data.write(to: db)
        try expectThrows("篡改后的快照未检出") {
            _ = try app.backup.verify(snapshot: snapshot.url)
        }
    }
}

test("完整导出：JSONL + Markdown + manifest + ICS") {
    try withApp { app in
        _ = try app.reflection.createNote(kind: .article, title: "导出测试", body: "# 标题\n正文")
        let result = try app.export.exportAll()
        let dataDir = result.url.appendingPathComponent("data")
        try expect(FileManager.default.fileExists(atPath: dataDir.appendingPathComponent("notes.jsonl").path), "缺少 notes.jsonl")
        try expect(FileManager.default.fileExists(atPath: result.url.appendingPathComponent("manifest.json").path), "缺少 manifest")
        try expect(FileManager.default.fileExists(atPath: result.url.appendingPathComponent("events.ics").path), "缺少 ICS")
        let notesDir = result.url.appendingPathComponent("notes")
        let noteFiles = try FileManager.default.contentsOfDirectory(atPath: notesDir.path)
        try expect(noteFiles.contains { $0.hasPrefix("导出测试") }, "缺少 Markdown 笔记")
        try? FileManager.default.removeItem(at: result.url)
    }
}

// MARK: AI

test("AI 默认关闭；授权后只生成建议，不写入业务记录") {
    try withApp { app in
        try expectThrows("AI 关闭时仍可调用") {
            _ = try app.ai.preview(task: .writingReview, input: "这是一段论证。")
        }
        try app.settings.setBool("ai_enabled", true)
        try expectThrows("未授权时仍可调用") {
            _ = try app.ai.preview(task: .writingReview, input: "这是一段论证。")
        }
        try app.ai.grantConsent(purpose: "写作审阅", scope: ["note": ["demo"]])
        let before = app.reflection.notes().count
        let suggestion = try app.ai.preview(task: .writingReview, input: "这是一段论证。因为证据不足，所以需要补充来源。")
        try expect(suggestion.status == "proposed", "建议初始状态错误")
        try expect(suggestion.content.contains("本地规则审阅"), "未标注本地规则")
        try app.ai.accept(suggestion.id)
        try expect(app.reflection.notes().count == before, "AI 建议直接写入了业务记录")
    }
}


test("封面附件按哈希去重并写入书籍") {
    try withApp { app in
        let book = try app.library.add(BookCandidate(title: "带封面的书"))
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=")!
        let first = try app.attachments.save(data: png, mime: "image/png")
        let second = try app.attachments.save(data: png, mime: "image/png")
        try expect(first.id == second.id, "相同内容未按哈希去重")
        try app.library.setCover(book.id, attachmentID: first.id)
        let updated = try app.library.book(book.id)
        try expect(updated.coverAttachmentID == first.id, "封面未写入")
        try expect(FileManager.default.fileExists(atPath: app.attachments.fileURL(for: first).path), "封面文件不存在")
        try app.library.setCover(book.id, attachmentID: nil)
        try expect(try app.library.book(book.id).coverAttachmentID == nil, "封面未移除")
    }
}

test("回收站：软删对象可恢复") {
    try withApp { app in
        let book = try app.library.add(BookCandidate(title: "删除测试"))
        let note = try app.reflection.createNote(kind: .freeform, title: "删除笔记", body: "内容")
        let task = try app.tasks.create(title: "删除任务")
        let event = try app.calendar.createEvent(title: "删除日程", start: Date(), end: Date().addingTimeInterval(3600))
        try app.library.softDelete(book.id)
        try app.reflection.softDelete(note.id)
        try app.tasks.softDelete(task.id)
        try app.calendar.deleteEvent(event.id)
        let items = app.trash.items()
        try expect(items.count == 4, "回收站数量错误：\(items.count)")
        for item in items { try app.trash.restore(item) }
        try expect(app.trash.items().isEmpty, "恢复后回收站未清空")
        try expect(try app.library.book(book.id).title == "删除测试", "书籍未恢复")
        try expect(try app.reflection.note(note.id).title == "删除笔记", "笔记未恢复")
        try expect(try app.tasks.get(task.id).title == "删除任务", "任务未恢复")
        try expect(try app.calendar.event(event.id).title == "删除日程", "日程未恢复")
    }
}


test("Obsidian 导出：frontmatter、书目与冲突文件名") {
    try withApp { app in
        let book = try app.library.add(BookCandidate(title: "导出书目", isbn: "9780306406157", authors: ["作者"]))
        let note = try app.reflection.createNote(kind: .readingNote, title: "读书/笔记:测试", body: "## 观点\n内容")
        let vault = tempRoot()
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: vault) }

        let url = try ObsidianExporter.export(note: note, book: book, vaultURL: vault, folder: "GrowthOS")
        try expect(url.path.contains("Reading Notes"), "阅读笔记目录错误")
        try expect(!url.lastPathComponent.contains("/"), "文件名未清理非法字符")
        let text = try String(contentsOf: url, encoding: .utf8)
        try expect(text.contains("growthos_id: \"\(note.id)\""), "缺少 growthos_id")
        try expect(text.contains("book: \"导出书目\""), "缺少书目 frontmatter")
        try expect(text.contains(note.bodyMD), "正文未导出")

        let note2 = try app.reflection.createNote(kind: .readingNote, title: "读书/笔记:测试", body: "另一篇")
        let url2 = try ObsidianExporter.export(note: note2, book: nil, vaultURL: vault, folder: "GrowthOS")
        try expect(url2 != url, "同名笔记覆盖了已有文件")
        try expect(url2.lastPathComponent.contains(note2.id.prefix(8)), "冲突文件未追加 ID")
    }
}

test("外部 AI 建议仍只以 Suggestion 保存") {
    try withApp { app in
        try app.settings.setBool("ai_enabled", true)
        try app.ai.grantConsent(purpose: "测试", scope: ["note": ["demo"]])
        let suggestion = try app.ai.recordSuggestion(
            kind: .writingReview, model: "deepseek-chat", promptVersion: "deepseek-reading-note-v1",
            input: "原始记录", content: "## 一句话概括\n测试", objectRefs: ["note": ["demo"]]
        )
        try expect(suggestion.status == "proposed", "外部建议状态错误")
        try expect(suggestion.content.contains("一句话概括"), "建议内容未保存")
        try expect(app.ai.suggestions().contains { $0.id == suggestion.id }, "建议未进入列表")
        let before = app.reflection.notes().count
        try app.ai.accept(suggestion.id)
        try expect(app.reflection.notes().count == before, "接受建议不应直接写入笔记")
    }
}


test("日程分类：本地智能识别与持久化") {
    try withApp { app in
        try expect(EventCategory.infer("项目会议") == .work, "会议未识别为工作")
        try expect(EventCategory.infer("健身训练") == .health, "训练未识别为健康")
        try expect(EventCategory.infer("阅读论文") == .research, "论文未识别为科研")
        try expect(EventCategory.infer("复习考试") == .study, "课程未识别为学习")
        let start = Date().addingTimeInterval(3600)
        let event = try app.calendar.createEvent(title: "项目会议", start: start, end: start.addingTimeInterval(1800),
                                                 category: EventCategory.work.rawValue)
        let loaded = try app.calendar.event(event.id)
        try expect(loaded.category == "work", "日程分类未持久化")
    }
}


test("目标可关联任务，任务可安排时间块") {
    try withApp { app in
        let goalID = try app.growth.createGoal(title: "成为具备技术视野的人", direction: "系统思维", outcome: "完成独立研究", startDate: "2026-01-01", endDate: "2028-12-31", reviewDate: "2027-01-01")
        let task = try app.tasks.create(title: "阅读 Transformer 论文", goalID: goalID)
        try expect(app.growth.linkedTaskCount(goalID: goalID) == 1, "目标未统计关联任务")
        try app.tasks.setGoal(task.id, nil)
        try expect(app.growth.linkedTaskCount(goalID: goalID) == 0, "移除任务关联失败")
        try app.tasks.setGoal(task.id, goalID)
        try expect(app.growth.linkedTaskCount(goalID: goalID) == 1, "恢复任务关联失败")
        let start = Date().addingTimeInterval(3600)
        let block = try app.calendar.createBlock(taskID: task.id, start: start, end: start.addingTimeInterval(1800))
        try expect(block.taskID == task.id, "时间块未关联任务")
        let loaded = app.tasks.list(.all).first { $0.id == task.id }
        try expect(loaded?.status == .planned, "安排时间后任务未进入 planned")
    }
}

// MARK: 汇总

print("\n结果：\(passed) 通过，\(failed) 失败")
if failed > 0 {
    print("失败项：")
    for name in failures { print(" - \(name)") }
    exit(1)
}
exit(0)
