import UserNotifications
import CoreData
import Foundation

@MainActor
final class NotificationScheduler {
    static let shared = NotificationScheduler()
    private init() {}

    func scheduleEveningDigest(for date: Date) async {
        // 1. Get bedtime estimate
        let (bedtime, _) = await SleepInferenceEngine.shared.estimatedBedtime(for: date)
        let prefs = DCUserPreferencesManager.shared.preferences
        let leadMinutes = Int(prefs?.summaryLeadMinutes ?? 30)
        let deliveryTime = bedtime.addingTimeInterval(-Double(leadMinutes * 60))

        // 2. Safety clamp: between 7 PM and 11:59 PM
        let today7PM = todayAt(hour: 19, minute: 0, relativeTo: date)
        let today1159PM = todayAt(hour: 23, minute: 59, relativeTo: date)
        let bounded = max(deliveryTime, today7PM).clamped(to: today7PM...today1159PM)

        // 3. Fetch unfinished tasks due today
        let unfinished = fetchUnfinishedToday()

        // 4. Build content
        let content = UNMutableNotificationContent()
        if unfinished.isEmpty {
            content.title = "DayClose — You closed today clean"
            content.body = "All tasks done. Great work."
        } else {
            content.title = "DayClose — \(unfinished.count) task\(unfinished.count == 1 ? "" : "s") unfinished"
            content.body = unfinished.prefix(3).compactMap { $0.title as String? }.joined(separator: "\n")
        }
        content.sound = .default
        content.categoryIdentifier = "DAILY_SUMMARY"

        // 5. Schedule
        let components = Calendar.current.dateComponents([.hour, .minute], from: bounded)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let identifier = "daily-summary-\(date.iso8601DateString)"
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)

        // Remove old request for same day before adding new one
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        try? await UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Private

    private func fetchUnfinishedToday() -> [DCTask] {
        let context = CoreDataStack.shared.viewContext
        let request = NSFetchRequest<DCTask>(entityName: "DCTask")
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        request.predicate = NSPredicate(
            format: "dueDate >= %@ AND dueDate < %@ AND isCompleted == false",
            start as NSDate, end as NSDate
        )
        return (try? context.fetch(request)) ?? []
    }

    private func todayAt(hour: Int, minute: Int, relativeTo date: Date) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: date) ?? date
    }
}

// MARK: - Comparable clamping

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
