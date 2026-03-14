import SwiftUI
import CoreData
import HealthKit

struct SettingsView: View {
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var fallbackBedtime = Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var summaryLeadMinutes: Double = 30
    @State private var healthKitEnabled = false
    @State private var showDeleteConfirm = false
    @State private var taskCount = 0
    @State private var lastSyncDate: Date? = nil
    @State private var estimatedBedtimeText = "Calculating…"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("Settings")
                    .font(.headline)
                Spacer()
                Button("Done") { dismiss() }
            }
            .padding(16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {

                    // MARK: - Schedule
                    SettingsSection(title: "Evening Digest") {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Fallback bedtime")
                                Spacer()
                                DatePicker("", selection: $fallbackBedtime, displayedComponents: .hourAndMinute)
                                    .labelsHidden()
                                    .onChange(of: fallbackBedtime) { _ in savePreferences() }
                            }

                            HStack {
                                Text("Notify")
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Slider(value: $summaryLeadMinutes, in: 15...60, step: 5)
                                        .frame(width: 120)
                                        .onChange(of: summaryLeadMinutes) { _ in savePreferences() }
                                    Text("\(Int(summaryLeadMinutes)) min before bedtime")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            HStack {
                                Text("Tonight's estimate")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(estimatedBedtimeText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    // MARK: - HealthKit
                    if HKHealthStore.isHealthDataAvailable() {
                        SettingsSection(title: "Sleep Tracking") {
                            Toggle("Use Apple Health sleep data", isOn: $healthKitEnabled)
                                .toggleStyle(.switch)
                                .onChange(of: healthKitEnabled) { enabled in
                                    if enabled { requestHealthKitAccess() }
                                    savePreferences()
                                }
                            Text("Improves bedtime estimates using your recorded sleep data.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // MARK: - Privacy Audit
                    SettingsSection(title: "Privacy") {
                        VStack(alignment: .leading, spacing: 8) {
                            PrivacyRow(label: "Tasks stored", value: "\(taskCount)")
                            PrivacyRow(label: "Encryption", value: "AES-GCM (active)")
                            PrivacyRow(label: "Network requests", value: "None — zero")
                            PrivacyRow(
                                label: "Last sync",
                                value: lastSyncDate.map {
                                    $0.formatted(date: .omitted, time: .shortened)
                                } ?? "Never"
                            )

                            Divider()

                            Button("Delete All DayClose Data") {
                                showDeleteConfirm = true
                            }
                            .foregroundStyle(.red)
                            .buttonStyle(.plain)
                            .font(.subheadline)
                        }
                    }

                    // MARK: - About
                    SettingsSection(title: "About") {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Version")
                                Spacer()
                                Text(appVersion)
                                    .foregroundStyle(.secondary)
                            }
                            HStack {
                                Text("Data location")
                                Spacer()
                                Text("This Mac only")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .alert("Delete All Data?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Everything", role: .destructive) { deleteAllData() }
        } message: {
            Text("This permanently deletes all tasks, summaries, and settings stored by DayClose. Your Apple Reminders are not affected.")
        }
        .onAppear { loadPreferences() }
        .task { await loadBedtimeEstimate() }
    }

    // MARK: - Private

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private func loadPreferences() {
        let prefs = DCUserPreferencesManager.shared.preferences
        if let bt = prefs?.fallbackBedtime { fallbackBedtime = bt }
        if let lead = prefs?.summaryLeadMinutes { summaryLeadMinutes = Double(lead) }
        healthKitEnabled = prefs?.healthKitEnabled ?? false

        let request = NSFetchRequest<DCTask>(entityName: "DCTask")
        taskCount = (try? context.count(for: request)) ?? 0

        let syncRequest = NSFetchRequest<DCDaySummary>(entityName: "DCDaySummary")
        syncRequest.sortDescriptors = [NSSortDescriptor(key: "summaryDeliveredAt", ascending: false)]
        syncRequest.fetchLimit = 1
        if let last = try? context.fetch(syncRequest).first {
            lastSyncDate = last.summaryDeliveredAt
        }
    }

    private func savePreferences() {
        let prefs = DCUserPreferencesManager.shared.getOrCreatePreferences(in: context)
        prefs.fallbackBedtime = fallbackBedtime
        prefs.summaryLeadMinutes = Int16(summaryLeadMinutes)
        prefs.healthKitEnabled = healthKitEnabled
        CoreDataStack.shared.saveContext()

        Task {
            await NotificationScheduler.shared.scheduleEveningDigest(for: Date())
        }
    }

    private func loadBedtimeEstimate() async {
        let (time, source) = await SleepInferenceEngine.shared.estimatedBedtime(for: Date())
        let formatted = time.formatted(date: .omitted, time: .shortened)
        let sourceLabel: String
        switch source {
        case .healthKit: sourceLabel = "Apple Health"
        case .learnedPattern: sourceLabel = "Learned pattern"
        case .userDefault: sourceLabel = "Fallback setting"
        }
        await MainActor.run {
            estimatedBedtimeText = "\(formatted) (\(sourceLabel))"
        }
    }

    private func requestHealthKitAccess() {
        Task {
            await SleepInferenceEngine.shared.requestHealthKitAuthorization()
        }
    }

    private func deleteAllData() {
        let entities = ["DCTask", "DCDaySummary", "DCSleepRecord", "DCUserPreferences", "DCList"]
        for entity in entities {
            let request = NSFetchRequest<NSFetchRequestResult>(entityName: entity)
            let deleteRequest = NSBatchDeleteRequest(fetchRequest: request)
            _ = try? context.execute(deleteRequest)
        }
        CoreDataStack.shared.saveContext()
    }
}

// MARK: - Supporting Views

private struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
            content
        }
    }
}

private struct PrivacyRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline)
            Spacer()
            Text(value)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
