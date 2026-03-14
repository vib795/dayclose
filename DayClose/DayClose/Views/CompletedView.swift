import SwiftUI
import CoreData

struct CompletedView: View {
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \DCTask.completedDate, ascending: false)],
        predicate: NSPredicate(format: "isCompleted == true"),
        animation: .default
    )
    private var completedTasks: FetchedResults<DCTask>

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(completedTasks.count) completed")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            if completedTasks.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(completedTasks) { task in
                            CompletedTaskRow(task: task)
                            Divider()
                                .padding(.leading, 40)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text("No completed tasks")
                .font(.headline)
            Text("Tasks you complete will appear here")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

private struct CompletedTaskRow: View {
    @ObservedObject var task: DCTask
    @State private var isReopening = false
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // Undo button
            Button {
                reopenTask()
            } label: {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.green)
                    .opacity(isReopening ? 0.4 : 1)
            }
            .buttonStyle(.plain)
            .disabled(isReopening)
            .help("Mark as incomplete")

            VStack(alignment: .leading, spacing: 2) {
                Text((task.title as String?) ?? "Untitled")
                    .font(.body)
                    .strikethrough()
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    if let completed = task.completedDate {
                        Text("Done \(completed.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let list = task.listName, !list.isEmpty {
                        Text(list)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            Button {
                deleteTask()
            } label: {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(isHovered ? 1 : 0)
            .accessibilityLabel("Delete task")
            .help("Delete task")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }

    private func reopenTask() {
        isReopening = true
        Task {
            await EventKitSyncCoordinator.shared.markIncomplete(task)
            await MainActor.run { isReopening = false }
        }
    }

    private func deleteTask() {
        Task {
            await EventKitSyncCoordinator.shared.deleteTask(task)
        }
    }
}
