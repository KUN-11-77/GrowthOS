import Foundation

public enum RecurrenceFrequency: String, Sendable {
    case daily = "DAILY"
    case weekly = "WEEKLY"
    case monthly = "MONTHLY"
    case yearly = "YEARLY"
}

public struct RecurrenceDay: Hashable, Sendable {
    public var ordinal: Int?
    public var weekday: Int // Calendar 约定：1=周日 … 7=周六

    public init(ordinal: Int?, weekday: Int) {
        self.ordinal = ordinal
        self.weekday = weekday
    }

    static let symbols: [String: Int] = ["SU": 1, "MO": 2, "TU": 3, "WE": 4, "TH": 5, "FR": 6, "SA": 7]
}

public struct RecurrenceRule: Hashable, Sendable {
    public var frequency: RecurrenceFrequency
    public var interval: Int
    public var count: Int?
    public var until: Date?
    public var byDay: [RecurrenceDay]
    public var byMonthDay: [Int]

    /// 解析 RRULE 子集；无法识别的键会被忽略，非法 FREQ 返回 nil（导入时作为只读事件保留原文）。
    public static func parse(_ raw: String?) -> RecurrenceRule? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        if text.uppercased().hasPrefix("RRULE:") { text = String(text.dropFirst(6)) }
        var freq: RecurrenceFrequency?
        var interval = 1
        var count: Int?
        var until: Date?
        var byDay: [RecurrenceDay] = []
        var byMonthDay: [Int] = []

        for part in text.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
            guard kv.count == 2 else { continue }
            let key = kv[0].uppercased()
            let value = kv[1].uppercased()
            switch key {
            case "FREQ":
                freq = RecurrenceFrequency(rawValue: value)
            case "INTERVAL":
                interval = max(1, Int(value) ?? 1)
            case "COUNT":
                count = Int(value).flatMap { $0 > 0 ? $0 : nil }
            case "UNTIL":
                until = RecurrenceRule.parseUntil(kv[1])
            case "BYDAY":
                for token in value.split(separator: ",") {
                    var t = String(token)
                    var ordinal: Int?
                    while let first = t.first, first == "-" || first.isNumber {
                        if let o = Int(String(t.prefix(while: { $0 == "-" || $0.isNumber }))) {
                            ordinal = o
                            t = String(t.dropFirst(String(o).count))
                        } else { break }
                    }
                    if let weekday = RecurrenceDay.symbols[t] {
                        byDay.append(RecurrenceDay(ordinal: ordinal, weekday: weekday))
                    }
                }
            case "BYMONTHDAY":
                byMonthDay = value.split(separator: ",").compactMap { Int($0) }.filter { $0 != 0 }
            default:
                continue
            }
        }
        guard let frequency = freq else { return nil }
        return RecurrenceRule(frequency: frequency, interval: interval, count: count, until: until, byDay: byDay, byMonthDay: byMonthDay)
    }

    private static func parseUntil(_ raw: String) -> Date? {
        let value = raw.trimmingCharacters(in: .whitespaces)
        if value.count == 8, let d = Int(value) {
            let y = d / 10000, m = (d / 100) % 100, day = d % 100
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = DateUtils.utc
            return cal.date(from: DateComponents(year: y, month: m, day: day, hour: 23, minute: 59, second: 59))
        }
        if let iso = DateUtils.parseISO8601(value) { return iso }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = DateUtils.utc
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        if let date = f.date(from: value) { return date }
        f.dateFormat = "yyyyMMdd'T'HHmmss"
        if let date = f.date(from: value) { return date }
        f.dateFormat = "yyyyMMdd"
        return f.date(from: value)
    }

    public var canonicalText: String {
        var parts = ["FREQ=\(frequency.rawValue)"]
        if interval > 1 { parts.append("INTERVAL=\(interval)") }
        if let count { parts.append("COUNT=\(count)") }
        if let until {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = DateUtils.utc
            f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            parts.append("UNTIL=\(f.string(from: until))")
        }
        if !byDay.isEmpty {
            let symbolFor: [Int: String] = [1: "SU", 2: "MO", 3: "TU", 4: "WE", 5: "TH", 6: "FR", 7: "SA"]
            parts.append("BYDAY=" + byDay.map { "\($0.ordinal.map(String.init) ?? "")\(symbolFor[$0.weekday] ?? "MO")" }.joined(separator: ","))
        }
        if !byMonthDay.isEmpty {
            parts.append("BYMONTHDAY=" + byMonthDay.map(String.init).joined(separator: ","))
        }
        return parts.joined(separator: ";")
    }

    /// 展开 [rangeStart, rangeEnd) 内的 occurrence。最多一年，防无限序列。
    public func expand(start: Date, end: Date, zone: TimeZone, rangeStart: Date, rangeEnd: Date) -> [(start: Date, end: Date)] {
        var output: [(start: Date, end: Date)] = []
        let duration = max(0, end.timeIntervalSince(start))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        cal.firstWeekday = 2

        let anchorComps = cal.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: start)
        let timeComps = DateComponents(hour: anchorComps.hour, minute: anchorComps.minute, second: anchorComps.second)

        func makeDate(year: Int, month: Int, day: Int) -> Date? {
            var comps = DateComponents(year: year, month: month, day: day)
            comps.hour = timeComps.hour
            comps.minute = timeComps.minute
            comps.second = timeComps.second
            guard let date = cal.date(from: comps) else { return nil }
            let back = cal.dateComponents([.year, .month, .day], from: date)
            guard back.year == year, back.month == month, back.day == day else { return nil }
            return date
        }

        func consider(_ candidate: Date) -> Bool {
            if let until, candidate > until { return true } // stop
            if candidate >= rangeEnd { return true }
            if candidate >= rangeStart {
                output.append((candidate, candidate.addingTimeInterval(duration)))
            }
            return false
        }

        let anchorDay = cal.startOfDay(for: start)
        var emitted = 0
        var iterations = 0
        let maxIterations = 20000

        switch frequency {
        case .daily:
            var dayIndex = 0
            while iterations < maxIterations {
                iterations += 1
                guard let day = cal.date(byAdding: .day, value: dayIndex * interval, to: anchorDay) else { break }
                guard let candidate = makeDate(year: cal.component(.year, from: day), month: cal.component(.month, from: day), day: cal.component(.day, from: day)) else { dayIndex += 1; continue }
                if let count, emitted >= count { break }
                if consider(candidate) { break }
                emitted += 1
                dayIndex += 1
            }

        case .weekly:
            guard let weekStart = cal.dateInterval(of: .weekOfYear, for: start)?.start else { return output }
            let offsets: [Int]
            if byDay.isEmpty {
                offsets = [((anchorComps.weekday ?? 2) - 2 + 7) % 7]
            } else {
                offsets = byDay.map { ((($0.weekday) - 2 + 7) % 7) }.sorted()
            }
            var weekIndex = 0
            while iterations < maxIterations {
                iterations += 1
                guard let week = cal.date(byAdding: .weekOfYear, value: weekIndex * interval, to: weekStart) else { break }
                if week >= rangeEnd { break }
                for offset in offsets {
                    guard let day = cal.date(byAdding: .day, value: offset, to: week) else { continue }
                    guard let candidate = makeDate(year: cal.component(.year, from: day), month: cal.component(.month, from: day), day: cal.component(.day, from: day)) else { continue }
                    guard candidate >= start else { continue }
                    if let count, emitted >= count { return output }
                    if consider(candidate) { return output }
                    emitted += 1
                }
                weekIndex += 1
            }

        case .monthly:
            var monthIndex = 0
            while iterations < maxIterations {
                iterations += 1
                guard let monthDate = cal.date(byAdding: .month, value: monthIndex * interval, to: cal.date(from: DateComponents(year: anchorComps.year, month: anchorComps.month, day: 1))!) else { break }
                if monthDate >= rangeEnd { break }
                let y = cal.component(.year, from: monthDate)
                let m = cal.component(.month, from: monthDate)
                var days: [Int] = []
                if !byMonthDay.isEmpty {
                    let daysInMonth = cal.range(of: .day, in: .month, for: monthDate)?.count ?? 31
                    days = byMonthDay.map { $0 > 0 ? $0 : daysInMonth + $0 + 1 }.filter { $0 >= 1 && $0 <= daysInMonth }
                } else if !byDay.isEmpty {
                    let daysInMonth = cal.range(of: .day, in: .month, for: monthDate)?.count ?? 31
                    for rule in byDay {
                        let matching = (1...daysInMonth).filter { day -> Bool in
                            guard let d = makeDate(year: y, month: m, day: day) else { return false }
                            return cal.component(.weekday, from: d) == rule.weekday
                        }
                        if let ordinal = rule.ordinal {
                            if ordinal > 0, ordinal <= matching.count { days.append(matching[ordinal - 1]) }
                            if ordinal < 0, -ordinal <= matching.count { days.append(matching[matching.count + ordinal]) }
                        } else {
                            days.append(contentsOf: matching)
                        }
                    }
                } else {
                    days = [anchorComps.day ?? 1]
                }
                for day in Set(days).sorted() {
                    guard let candidate = makeDate(year: y, month: m, day: day), candidate >= start else { continue }
                    if let count, emitted >= count { return output }
                    if consider(candidate) { return output }
                    emitted += 1
                }
                monthIndex += 1
            }

        case .yearly:
            var yearIndex = 0
            while iterations < maxIterations {
                iterations += 1
                let y = (anchorComps.year ?? 2000) + yearIndex * interval
                guard let yearDate = cal.date(from: DateComponents(year: y, month: 1, day: 1)), yearDate < rangeEnd else { break }
                var days: [Int] = []
                if !byMonthDay.isEmpty {
                    days = byMonthDay.filter { $0 >= 1 && $0 <= 31 }
                } else {
                    days = [anchorComps.day ?? 1]
                }
                for day in days {
                    guard let candidate = makeDate(year: y, month: anchorComps.month ?? 1, day: day), candidate >= start else { continue }
                    if let count, emitted >= count { return output }
                    if consider(candidate) { return output }
                    emitted += 1
                }
                yearIndex += 1
            }
        }
        return output
    }
}
