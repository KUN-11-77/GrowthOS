import Foundation
import UserNotifications
import GrowthOSCore

/// 本地通知只用于用户显式设置了提醒的日程 occurrence。
/// 权限被拒绝时事件仍可正常保存；状态在设置页可见。
@MainActor
final class ReminderScheduler: ObservableObject {
    static let shared = ReminderScheduler()

    @Published private(set) var status: UNAuthorizationStatus = .notDetermined
    private let center = UNUserNotificationCenter.current()

    private init() {}

    func refreshStatus() async {
        let settings = await center.notificationSettings()
        status = settings.authorizationStatus
    }

    func requestPermission() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        await refreshStatus()
    }


    /// 每天固定时间提醒做「能力复盘」；默认 23:00，可在设置里关闭/改时间。
    func scheduleDailyReview() {
        Task {
            let pending = await center.pendingNotificationRequests()
            let ours = pending.map(\.identifier).filter { $0.hasPrefix("growthos-daily-review") }
            center.removePendingNotificationRequests(withIdentifiers: ours)

            let defaults = UserDefaults.standard
            let enabled = defaults.object(forKey: "daily_review_enabled") as? Bool ?? true
            guard enabled, status == .authorized || status == .provisional else { return }
            let time = defaults.string(forKey: "daily_review_time") ?? "23:00"
            let parts = time.split(separator: ":")
            let hour = Int(parts.first ?? "23") ?? 23
            let minute = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0

            let content = UNMutableNotificationContent()
            content.title = "今天的复盘还没有写"
            content.body = "用 3 分钟记录今天推进了什么，以及能力证据。"
            content.sound = .default
            content.userInfo = ["deep_link": "today"]
            var components = DateComponents()
            components.hour = hour
            components.minute = minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            try? await center.add(UNNotificationRequest(identifier: "growthos-daily-review", content: content, trigger: trigger))
        }
    }


    /// 每天 10:00 推一句本地语录；一次排未来 14 天，避免每天重复同一句。
    func scheduleDailyQuote() {
        Task {
            let pending = await center.pendingNotificationRequests()
            let ours = pending.map(\.identifier).filter { $0.hasPrefix("growthos-daily-quote-") }
            center.removePendingNotificationRequests(withIdentifiers: ours)

            let defaults = UserDefaults.standard
            let enabled = defaults.object(forKey: "daily_quote_enabled") as? Bool ?? true
            guard enabled, status == .authorized || status == .provisional else { return }
            let time = defaults.string(forKey: "daily_quote_time") ?? "10:00"
            let parts = time.split(separator: ":")
            let hour = Int(parts.first ?? "10") ?? 10
            let minute = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
            let cal = Calendar.current

            for dayOffset in 0..<14 {
                guard let day = cal.date(byAdding: .day, value: dayOffset, to: Date()),
                      let fire = cal.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                      fire > Date() else { continue }
                let quote = QuoteLibrary.quote(for: fire)
                let content = UNMutableNotificationContent()
                content.title = "今日一句"
                content.body = "\(quote.text)\n— \(quote.author)"
                content.sound = .default
                content.userInfo = ["deep_link": "today"]
                let components = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyyMMdd"
                let identifier = "growthos-daily-quote-\(formatter.string(from: fire))"
                try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
            }
        }
    }

    func reschedule(occurrences: [EventOccurrence], now: Date = Date()) {
        Task {
            let pending = await center.pendingNotificationRequests()
            let ours = pending.map(\.identifier).filter { $0.hasPrefix("growthos-event-") }
            center.removePendingNotificationRequests(withIdentifiers: ours)

            guard status == .authorized || status == .provisional else { return }
            let horizon = now.addingTimeInterval(14 * 86400)
            let upcoming = occurrences
                .filter { ($0.event.reminderMinutes ?? 0) > 0 }
                .filter { $0.start > now && $0.start < horizon }
                .sorted { $0.start < $1.start }
                .prefix(48)

            for occurrence in upcoming {
                let fire = occurrence.start.addingTimeInterval(-Double(occurrence.event.reminderMinutes ?? 0) * 60)
                guard fire > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = occurrence.event.title
                content.body = reminderBody(occurrence)
                content.sound = .default
                content.userInfo = ["event_id": occurrence.event.id]

                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = DateUtils.zone(occurrence.event.zoneID)
                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                let identifier = "growthos-event-\(occurrence.event.id)-\(DateUtils.millis(occurrence.start))"
                try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
            }
        }
    }

    private func reminderBody(_ occurrence: EventOccurrence) -> String {
        let zone = DateUtils.zone(occurrence.event.zoneID)
        let time = DateUtils.format(occurrence.start, format: "M月d日 HH:mm", zone: zone)
        let minutes = occurrence.event.reminderMinutes ?? 0
        return "\(time) · \(minutes) 分钟后开始"
    }
}
