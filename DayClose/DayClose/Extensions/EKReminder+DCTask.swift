import EventKit
import CoreData

extension EKReminder {
    /// Returns a date from dueDateComponents if available.
    var resolvedDueDate: Date? {
        guard let comps = dueDateComponents else { return nil }
        return Calendar.current.date(from: comps)
    }
}

extension DCTask {
    /// Returns a brief display-friendly title, truncated if necessary.
    var displayTitle: String {
        ((title as String?) ?? "Untitled").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// True if the task was due in the past and is still incomplete.
    var isOverdue: Bool {
        guard let due = dueDate else { return false }
        return !isCompleted && due < Date()
    }
}
