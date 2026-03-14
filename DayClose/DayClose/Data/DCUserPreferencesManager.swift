import CoreData
import Foundation

/// Singleton accessor for the DCUserPreferences record (always exactly 1).
final class DCUserPreferencesManager {
    static let shared = DCUserPreferencesManager()
    private init() {}

    var preferences: DCUserPreferences? {
        let request = NSFetchRequest<DCUserPreferences>(entityName: "DCUserPreferences")
        request.fetchLimit = 1
        return try? CoreDataStack.shared.viewContext.fetch(request).first
    }

    func getOrCreatePreferences(in context: NSManagedObjectContext) -> DCUserPreferences {
        let request = NSFetchRequest<DCUserPreferences>(entityName: "DCUserPreferences")
        request.fetchLimit = 1
        if let existing = (try? context.fetch(request))?.first {
            return existing
        }
        let prefs = DCUserPreferences(context: context)
        prefs.fallbackBedtime = Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: Date())
        prefs.summaryLeadMinutes = 30
        prefs.healthKitEnabled = false
        prefs.onboardingComplete = false
        prefs.currentStreak = 0
        prefs.longestStreak = 0
        return prefs
    }
}
