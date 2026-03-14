import AppKit
import UserNotifications

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Register encrypted transformer before Core Data loads
        EncryptedStringTransformer.register()

        // Initialize Core Data
        _ = CoreDataStack.shared

        // Set up menu bar
        statusBarController = StatusBarController()

        // Set up notifications
        let center = UNUserNotificationCenter.current()
        center.delegate = NotificationDelegate.shared
        registerNotificationCategories()

        // Run nightly processor (idempotent)
        Task {
            await NightlyProcessor.shared.run()
        }

        // Schedule background activity
        ActivityScheduler.shared.start()

        // Request notification permission on first launch
        requestNotificationPermissionIfNeeded()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        CoreDataStack.shared.saveContext()
    }

    // MARK: - Private

    private func requestNotificationPermissionIfNeeded() {
        let prefs = DCUserPreferencesManager.shared.preferences
        guard prefs?.onboardingComplete == false else { return }

        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            if granted {
                Task { @MainActor in
                    await NotificationScheduler.shared.scheduleEveningDigest(for: Date())
                }
            }
        }
    }

    private func registerNotificationCategories() {
        let viewAction = UNNotificationAction(
            identifier: "VIEW_UNFINISHED",
            title: "View Tasks",
            options: .foreground
        )
        let category = UNNotificationCategory(
            identifier: "DAILY_SUMMARY",
            actions: [viewAction],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }
}
