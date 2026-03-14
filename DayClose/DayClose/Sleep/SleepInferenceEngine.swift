import Foundation
import HealthKit
import CoreData

enum SleepSource: Int16 {
    case healthKit = 0
    case learnedPattern = 1
    case userDefault = 2
}

@MainActor
final class SleepInferenceEngine {
    static let shared = SleepInferenceEngine()

    private let healthStore = HKHealthStore()
    private var isAuthorized = false

    private init() {}

    // MARK: - Public

    var isHealthKitAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    func requestHealthKitAuthorization() async {
        guard isHealthKitAvailable else { return }
        let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
        do {
            try await healthStore.requestAuthorization(toShare: [], read: [sleepType])
            isAuthorized = true
        } catch {
            isAuthorized = false
        }
    }

    func estimatedBedtime(for date: Date) async -> (time: Date, source: SleepSource) {
        let prefs = DCUserPreferencesManager.shared.preferences

        // 1. Try HealthKit
        if isHealthKitAvailable && (prefs?.healthKitEnabled ?? false) {
            if let hkBedtime = await fetchHealthKitBedtime(for: date) {
                saveSleepRecord(date: date, bedtime: hkBedtime, source: .healthKit, confidence: 0.9)
                return (hkBedtime, .healthKit)
            }
        }

        // 2. Try learned EWMA pattern
        if let learned = learnedBedtimeEstimate(for: date) {
            return (learned, .learnedPattern)
        }

        // 3. Fallback to user preference
        let fallback = fallbackBedtime(on: date, prefs: prefs)
        return (fallback, .userDefault)
    }

    // MARK: - HealthKit fetch

    private func fetchHealthKitBedtime(for date: Date) async -> Date? {
        guard isHealthKitAvailable else { return nil }
        let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!

        // Search window: 7 PM to 2 AM the following day
        let windowStart = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: date)!
        let windowEnd = Calendar.current.date(byAdding: .hour, value: 7, to: windowStart)!

        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: windowEnd, options: .strictStartDate)
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: 1,
                sortDescriptors: [sortDescriptor]
            ) { _, samples, _ in
                if let first = samples?.first as? HKCategorySample,
                   first.value == HKCategoryValueSleepAnalysis.inBed.rawValue ||
                   first.value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue {
                    continuation.resume(returning: first.startDate)
                } else {
                    continuation.resume(returning: nil)
                }
            }
            healthStore.execute(query)
        }
    }

    // MARK: - EWMA learned pattern

    private func learnedBedtimeEstimate(for date: Date) -> Date? {
        let context = CoreDataStack.shared.viewContext
        let request = NSFetchRequest<DCSleepRecord>(entityName: "DCSleepRecord")
        request.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false)]
        request.fetchLimit = 14

        guard let records = try? context.fetch(request), records.count >= 5 else { return nil }

        // Extract minutes-since-midnight for each record
        let minuteValues: [Double] = records.compactMap { record in
            let comps = Calendar.current.dateComponents([.hour, .minute], from: record.estimatedBedtime ?? Date())
            guard let h = comps.hour, let m = comps.minute else { return nil }
            return Double(h * 60 + m)
        }

        // EWMA: weight recent nights more heavily (alpha = 0.3)
        let alpha = 0.3
        var estimate = minuteValues.last!
        for value in minuteValues.dropLast().reversed() {
            estimate = alpha * value + (1 - alpha) * estimate
        }

        // Day-of-week offset: weekends ~45 min later
        let weekday = Calendar.current.component(.weekday, from: date)
        let isWeekend = weekday == 1 || weekday == 7
        if isWeekend { estimate += 45 }

        // Clamp to reasonable range (7 PM – 2 AM = 1140 – 1560 in min, wrapping midnight)
        estimate = min(max(estimate, 19 * 60), 26 * 60)  // allow up to 2 AM (26:00)

        let h = Int(estimate) / 60 % 24
        let m = Int(estimate) % 60
        return Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: date)
    }

    // MARK: - Fallback

    private func fallbackBedtime(on date: Date, prefs: DCUserPreferences?) -> Date {
        guard let pref = prefs?.fallbackBedtime else {
            return Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: date) ?? date
        }
        let comps = Calendar.current.dateComponents([.hour, .minute], from: pref)
        return Calendar.current.date(bySettingHour: comps.hour ?? 22, minute: comps.minute ?? 0, second: 0, of: date) ?? date
    }

    // MARK: - Save sleep record

    private func saveSleepRecord(date: Date, bedtime: Date, source: SleepSource, confidence: Double) {
        let ctx = CoreDataStack.shared.viewContext
        let record = DCSleepRecord(context: ctx)
        record.id = UUID()
        record.date = Calendar.current.startOfDay(for: date)
        record.estimatedBedtime = bedtime
        record.source = source.rawValue
        record.confidence = confidence
        CoreDataStack.shared.saveContext()
    }
}
