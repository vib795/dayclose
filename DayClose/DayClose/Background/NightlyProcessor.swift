import CoreData
import Foundation

/// Runs once per day (idempotent via DCDaySummary.processed flag).
/// - Increments carryForwardCount on yesterday's unfinished tasks
/// - Creates DCDaySummary for yesterday
/// - Updates streaks in DCUserPreferences
@MainActor
final class NightlyProcessor {
    static let shared = NightlyProcessor()
    private init() {}

    func run() async {
        let ctx = CoreDataStack.shared.viewContext
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Calendar.current.startOfDay(for: Date()))!

        // Idempotency check
        let summaryRequest = NSFetchRequest<DCDaySummary>(entityName: "DCDaySummary")
        summaryRequest.predicate = NSPredicate(format: "date == %@ AND processed == true", yesterday as NSDate)
        if (try? ctx.count(for: summaryRequest)) ?? 0 > 0 { return }

        // Fetch yesterday's tasks
        let taskRequest = NSFetchRequest<DCTask>(entityName: "DCTask")
        let dayEnd = Calendar.current.date(byAdding: .day, value: 1, to: yesterday)!
        taskRequest.predicate = NSPredicate(
            format: "dueDate >= %@ AND dueDate < %@",
            yesterday as NSDate, dayEnd as NSDate
        )
        let allYesterdayTasks = (try? ctx.fetch(taskRequest)) ?? []
        let unfinished = allYesterdayTasks.filter { !$0.isCompleted }
        let completed = allYesterdayTasks.filter { $0.isCompleted }

        // 1. Increment carry-forward on unfinished tasks
        for task in unfinished {
            task.carryForwardCount += 1
            task.lastCarryForwardDate = Date()
            task.isChronic = task.carryForwardCount >= 3
        }

        // 2. Create DCDaySummary
        let summary = DCDaySummary(context: ctx)
        summary.id = UUID()
        summary.date = yesterday
        summary.totalTasksDue = Int16(allYesterdayTasks.count)
        summary.completedCount = Int16(completed.count)
        summary.unfinishedCount = Int16(unfinished.count)
        summary.completionRate = allYesterdayTasks.isEmpty
            ? 1.0
            : Double(completed.count) / Double(allYesterdayTasks.count)
        summary.processed = true

        // 3. Update streaks
        let prefs = DCUserPreferencesManager.shared.getOrCreatePreferences(in: ctx)
        if !allYesterdayTasks.isEmpty {
            if !completed.isEmpty {
                prefs.currentStreak += 1
                if prefs.currentStreak > prefs.longestStreak {
                    prefs.longestStreak = prefs.currentStreak
                }
            } else {
                // Had tasks but completed none — break streak
                prefs.currentStreak = 0
            }
        }
        prefs.lastStreakDate = yesterday

        CoreDataStack.shared.saveContext()
    }
}
