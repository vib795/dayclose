import EventKit
import CoreData
import AppKit
import Foundation

@MainActor
final class EventKitSyncCoordinator {
    static let shared = EventKitSyncCoordinator()

    private let eventStore = EKEventStore()
    private var hasAccess = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: eventStore,
            queue: .main
        ) { _ in
            Task {
                await EventKitSyncCoordinator.shared.incrementalSync()
            }
        }
    }

    // MARK: - Authorization

    func requestAccess() async -> Bool {
        do {
            if #available(macOS 14.0, *) {
                hasAccess = try await eventStore.requestFullAccessToReminders()
            } else {
                hasAccess = try await eventStore.requestAccess(to: .reminder)
            }
        } catch {
            hasAccess = false
        }
        return hasAccess
    }

    var authorizationStatus: EKAuthorizationStatus {
        EKEventStore.authorizationStatus(for: .reminder)
    }

    private var isAuthorized: Bool {
        if #available(macOS 14.0, *) {
            return authorizationStatus == .fullAccess
        } else {
            return authorizationStatus == .authorized
        }
    }

    // MARK: - Full Sync

    func fullSync() async {
        guard await ensureAccess() else { return }
        let ctx = CoreDataStack.shared.viewContext

        // Sync calendars → DCList (main actor, no ctx.perform needed)
        let calendars = eventStore.calendars(for: .reminder)
        for cal in calendars {
            upsertList(calendar: cal, in: ctx)
        }

        // Fetch reminders via callback → async continuation
        let predicate = eventStore.predicateForReminders(in: calendars)
        let reminders: [EKReminder] = await withCheckedContinuation { continuation in
            eventStore.fetchReminders(matching: predicate) { result in
                continuation.resume(returning: result ?? [])
            }
        }

        for reminder in reminders {
            upsertTask(from: reminder, in: ctx)
        }

        CoreDataStack.shared.saveContext()
    }

    // MARK: - Incremental Sync

    func incrementalSync() async {
        guard hasAccess || isAuthorized else { return }
        await fullSync()
    }

    // MARK: - Write-back: Complete

    func markComplete(_ task: DCTask) async {
        task.isCompleted = true
        task.completedDate = Date()
        task.modifiedAt = Date()
        CoreDataStack.shared.saveContext()

        guard let ekID = task.ekIdentifier else { return }
        guard await ensureAccess() else { return }

        if let reminder = eventStore.calendarItem(withIdentifier: ekID) as? EKReminder {
            reminder.isCompleted = true
            try? eventStore.save(reminder, commit: true)
        }
    }

    // MARK: - Write-back: Reopen

    func markIncomplete(_ task: DCTask) async {
        task.isCompleted = false
        task.completedDate = nil
        task.modifiedAt = Date()
        CoreDataStack.shared.saveContext()

        guard let ekID = task.ekIdentifier else { return }
        guard await ensureAccess() else { return }

        if let reminder = eventStore.calendarItem(withIdentifier: ekID) as? EKReminder {
            reminder.isCompleted = false
            try? eventStore.save(reminder, commit: true)
        }
    }

    // MARK: - Write-back: Delete

    func deleteTask(_ task: DCTask) async {
        if let ekID = task.ekIdentifier, await ensureAccess() {
            if let reminder = eventStore.calendarItem(withIdentifier: ekID) as? EKReminder {
                try? eventStore.remove(reminder, commit: true)
            }
        }
        CoreDataStack.shared.viewContext.delete(task)
        CoreDataStack.shared.saveContext()
    }

    // MARK: - Create

    func createTask(title: String, dueDate: Date?, listIdentifier: String?) async throws {
        guard await ensureAccess() else {
            throw SyncError.accessDenied
        }

        let reminder = EKReminder(eventStore: eventStore)
        reminder.title = title
        if let due = dueDate {
            reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
        }

        if let listID = listIdentifier,
           let calendar = eventStore.calendar(withIdentifier: listID) {
            reminder.calendar = calendar
        } else {
            reminder.calendar = eventStore.defaultCalendarForNewReminders()
        }

        try eventStore.save(reminder, commit: true)

        let ctx = CoreDataStack.shared.viewContext
        upsertTask(from: reminder, in: ctx)
        CoreDataStack.shared.saveContext()
    }

    // MARK: - Update

    func updateTask(_ task: DCTask, title: String, dueDate: Date?, listIdentifier: String?) async throws {
        task.title = title as NSString
        task.dueDate = dueDate
        task.modifiedAt = Date()
        if let listID = listIdentifier {
            task.listIdentifier = listID
        }
        CoreDataStack.shared.saveContext()

        guard let ekID = task.ekIdentifier, await ensureAccess() else { return }
        if let reminder = eventStore.calendarItem(withIdentifier: ekID) as? EKReminder {
            reminder.title = title
            if let due = dueDate {
                reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
            } else {
                reminder.dueDateComponents = nil
            }
            try eventStore.save(reminder, commit: true)
        }
    }

    // MARK: - Private helpers

    private func ensureAccess() async -> Bool {
        if hasAccess { return true }
        return await requestAccess()
    }

    private func upsertList(calendar: EKCalendar, in ctx: NSManagedObjectContext) {
        let request = NSFetchRequest<DCList>(entityName: "DCList")
        request.predicate = NSPredicate(format: "ekCalendarIdentifier == %@", calendar.calendarIdentifier)
        let existing = (try? ctx.fetch(request))?.first ?? DCList(context: ctx)
        existing.ekCalendarIdentifier = calendar.calendarIdentifier
        existing.name = calendar.title
        existing.colorHex = calendar.color.hexString
        existing.isDefault = calendar == eventStore.defaultCalendarForNewReminders()
        if existing.id == nil { existing.id = UUID() }
    }

    private func upsertTask(from reminder: EKReminder, in ctx: NSManagedObjectContext) {
        let request = NSFetchRequest<DCTask>(entityName: "DCTask")
        request.predicate = NSPredicate(format: "ekIdentifier == %@", reminder.calendarItemIdentifier)
        let task = (try? ctx.fetch(request))?.first ?? DCTask(context: ctx)

        // Conflict resolution: skip if local version is newer
        if let localModified = task.modifiedAt,
           let ekModified = reminder.lastModifiedDate,
           localModified > ekModified {
            return
        }

        task.ekIdentifier = reminder.calendarItemIdentifier
        task.title = reminder.title as NSString?
        task.notes = reminder.notes as NSString?
        task.isCompleted = reminder.isCompleted
        task.completedDate = reminder.completionDate
        task.priority = Int16(reminder.priority)
        task.listIdentifier = reminder.calendar.calendarIdentifier
        task.listName = reminder.calendar.title
        task.modifiedAt = reminder.lastModifiedDate ?? Date()

        if let dc = reminder.dueDateComponents {
            task.dueDate = Calendar.current.date(from: dc)
        }

        if task.id == nil { task.id = UUID() }
        if task.createdAt == nil { task.createdAt = Date() }
    }

    enum SyncError: Error, LocalizedError {
        case accessDenied

        var errorDescription: String? {
            "Reminders access denied. Please grant access in System Settings → Privacy & Security → Reminders."
        }
    }
}

// MARK: - NSColor hex helper

private extension NSColor {
    var hexString: String {
        guard let color = usingColorSpace(.sRGB) else { return "#000000" }
        let r = Int(color.redComponent * 255)
        let g = Int(color.greenComponent * 255)
        let b = Int(color.blueComponent * 255)
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
