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
