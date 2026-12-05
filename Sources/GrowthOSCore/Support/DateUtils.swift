import Foundation

public struct LocalDate: Hashable, Comparable, Codable, CustomStringConvertible, Sendable {
    public let value: String // yyyy-MM-dd

    public init?(_ value: String) {
        guard LocalDate.isValid(value) else { return nil }
        self.value = value
    }

    public init(date: Date, zone: TimeZone) {
        self.value = DateUtils.localDateString(date, zone: zone)
    }

    public var description: String { value }

    public static func < (lhs: LocalDate, rhs: LocalDate) -> Bool { lhs.value < rhs.value }

    public static func isValid(_ value: String) -> Bool {
        let parts = value.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1900...2200).contains(y), (1...12).contains(m), (1...31).contains(d) else { return false }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        guard let date = cal.date(from: DateComponents(year: y, month: m, day: d)) else { return false }
        let back = cal.dateComponents([.year, .month, .day], from: date)
        return back.year == y && back.month == m && back.day == d
    }

    public func adding(days: Int) -> LocalDate {
        let date = DateUtils.startOfDay(self, zone: TimeZone(identifier: "UTC")!)
        let next = Calendar(identifier: .gregorian).date(byAdding: .day, value: days, to: date) ?? date
        return LocalDate(date: next, zone: TimeZone(identifier: "UTC")!)
    }
}

public enum DateUtils {
    public static let utc = TimeZone(identifier: "UTC")!

    public static func millis(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    public static func date(millis: Int64) -> Date {
        Date(timeIntervalSince1970: Double(millis) / 1000.0)
    }

    public static func nowMillis() -> Int64 { millis(Date()) }

    /// 当前用户时区（IANA 标识符）。无法取得时退回 UTC。
    public static var currentZoneID: String { TimeZone.current.identifier }

    public static func zone(_ id: String?) -> TimeZone {
        guard let id, let tz = TimeZone(identifier: id) else { return .current }
        return tz
    }

    public static func localDateString(_ date: Date, zone: TimeZone) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    public static func startOfDay(_ localDate: LocalDate, zone: TimeZone) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let parts = localDate.value.split(separator: "-").map { Int($0)! }
        return cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 0, minute: 0, second: 0))!
    }

    /// 半开区间 [当地 00:00, 次日 00:00)。
    public static func dayInterval(_ localDate: LocalDate, zone: TimeZone) -> (start: Date, end: Date) {
        let start = startOfDay(localDate, zone: zone)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let next = cal.date(byAdding: .day, value: 1, to: start)!
        return (start, next)
    }

    public static func weekInterval(containing date: Date, zone: TimeZone, firstWeekday: Int = 2) -> (start: Date, end: Date) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        cal.firstWeekday = firstWeekday
        guard let weekStart = cal.dateInterval(of: .weekOfYear, for: date)?.start else {
            let today = cal.startOfDay(for: date)
            return (today, cal.date(byAdding: .day, value: 7, to: today)!)
        }
        let start = cal.startOfDay(for: weekStart)
        let end = cal.date(byAdding: .day, value: 7, to: start)!
        return (start, end)
    }

    public static func monthInterval(containing date: Date, zone: TimeZone) -> (start: Date, end: Date) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let comps = cal.dateComponents([.year, .month], from: date)
        let start = cal.date(from: comps)!
        let end = cal.date(byAdding: .month, value: 1, to: start)!
        return (start, end)
    }

    public static func quarterInterval(containing date: Date, zone: TimeZone) -> (start: Date, end: Date) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let comps = cal.dateComponents([.year, .month], from: date)
        let quarterStartMonth = ((comps.month! - 1) / 3) * 3 + 1
        let start = cal.date(from: DateComponents(year: comps.year, month: quarterStartMonth, day: 1))!
        let end = cal.date(byAdding: .month, value: 3, to: start)!
        return (start, end)
    }

    public static func format(_ date: Date, format: String = "yyyy-MM-dd HH:mm", zone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.timeZone = zone
        f.dateFormat = format
        return f.string(from: date)
    }

    public static func formatTime(_ date: Date, zone: TimeZone = .current) -> String {
        format(date, format: "HH:mm", zone: zone)
    }

    public static func iso8601(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = utc
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: date)
    }

    public static func parseISO8601(_ string: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: string) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: string)
    }

    public static func weekdayName(_ date: Date, zone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.timeZone = zone
        f.dateFormat = "EEEE"
        return f.string(from: date)
    }

    /// 判断两个时间区间是否重叠（半开）。
    public static func overlaps(_ aStart: Date, _ aEnd: Date, _ bStart: Date, _ bEnd: Date) -> Bool {
        aStart < bEnd && bStart < aEnd
    }

    /// 把时刻对齐到最近的分钟网格（用于日历拖拽）。
    public static func snap(_ date: Date, minutes: Int, zone: TimeZone) -> Date {
        let cal = Calendar(identifier: .gregorian)
        let comps = cal.dateComponents(in: zone, from: date)
        let minute = comps.minute ?? 0
        let snapped = Int((Double(minute) / Double(minutes)).rounded()) * minutes
        var adjusted = comps
        adjusted.second = 0
        adjusted.nanosecond = 0
        adjusted.minute = 0
        let base = cal.date(from: adjusted) ?? date
        return base.addingTimeInterval(TimeInterval(snapped * 60))
    }
}
