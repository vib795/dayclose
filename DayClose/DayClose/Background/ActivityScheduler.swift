import Foundation

final class ActivityScheduler {
    static let shared = ActivityScheduler()
    private var syncActivity: NSBackgroundActivityScheduler?
    private var nightlyActivity: NSBackgroundActivityScheduler?

    private init() {}

    func start() {
        scheduleHourlySync()
        scheduleNightlyProcessor()
    }

    // MARK: - Private

    private func scheduleHourlySync() {
        let activity = NSBackgroundActivityScheduler(identifier: "com.dayclose.sync.hourly")
        activity.repeats = true
        activity.interval = 60 * 60  // 1 hour
        activity.tolerance = 10 * 60 // ±10 minutes
        activity.qualityOfService = .utility

        activity.schedule { completion in
            Task {
                await EventKitSyncCoordinator.shared.incrementalSync()
                completion(.finished)
            }
        }
        syncActivity = activity
    }

    private func scheduleNightlyProcessor() {
        let activity = NSBackgroundActivityScheduler(identifier: "com.dayclose.nightly")
        activity.repeats = true
        activity.interval = 24 * 60 * 60  // daily
        activity.tolerance = 60 * 60       // ±1 hour
        activity.qualityOfService = .utility

        activity.schedule { completion in
            Task {
                await NightlyProcessor.shared.run()
                await NotificationScheduler.shared.scheduleEveningDigest(for: Date())
                completion(.finished)
            }
        }
        nightlyActivity = activity
    }
}
