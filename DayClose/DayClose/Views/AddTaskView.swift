import SwiftUI
import CoreData

struct AddTaskView: View {
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss

    var existingTask: DCTask?

    @State private var title = ""
    @State private var hasDueDate = false
    @State private var dueDate = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var selectedListID: String = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \DCList.name, ascending: true)],
        animation: .none
    )
    private var lists: FetchedResults<DCList>

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text(existingTask == nil ? "New Reminder" : "Edit Reminder")
                    .font(.headline)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Title
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Title")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("Task name", text: $title)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { if canSave { saveTask() } }
                    }

                    // Due date
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("Due date", isOn: $hasDueDate)
                            .toggleStyle(.switch)
                        if hasDueDate {
                            DatePicker("", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                        }
                    }

                    // List picker
                    if !lists.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("List")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Picker("List", selection: $selectedListID) {
                                ForEach(lists) { list in
                                    Text(list.name ?? "Unnamed")
                                        .tag(list.ekCalendarIdentifier ?? "")
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }
                    }

                    if let error = errorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                .padding(16)
            }

            Divider()

            // Save button
            HStack {
                Spacer()
                Button {
                    saveTask()
                } label: {
                    if isSaving {
                        ProgressView().scaleEffect(0.7)
                    } else {
                        Text(existingTask == nil ? "Add Reminder" : "Save Changes")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSave || isSaving)
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding(16)
        }
        .frame(minWidth: 340)
        .onAppear { populateFromExisting() }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func populateFromExisting() {
        guard let task = existingTask else {
            selectedListID = lists.first?.ekCalendarIdentifier ?? ""
            return
        }
        title = (task.title as String?) ?? ""
        if let date = task.dueDate {
            hasDueDate = true
            dueDate = date
        }
        selectedListID = task.listIdentifier ?? ""
    }

    private func saveTask() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSaving = true
        errorMessage = nil

        Task {
            do {
                if let existing = existingTask {
                    try await EventKitSyncCoordinator.shared.updateTask(
                        existing,
                        title: trimmed,
                        dueDate: hasDueDate ? dueDate : nil,
                        listIdentifier: selectedListID.isEmpty ? nil : selectedListID
                    )
                } else {
                    try await EventKitSyncCoordinator.shared.createTask(
                        title: trimmed,
                        dueDate: hasDueDate ? dueDate : nil,
                        listIdentifier: selectedListID.isEmpty ? nil : selectedListID
                    )
                }
                await MainActor.run { dismiss() }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isSaving = false
                }
            }
        }
    }
}
