import SwiftUI
import CoreData

struct UnfinishedView: View {
    @Environment(\.managedObjectContext) private var context

    @FetchRequest(
        sortDescriptors: [
            NSSortDescriptor(keyPath: \DCTask.carryForwardCount, ascending: false),
            NSSortDescriptor(keyPath: \DCTask.dueDate, ascending: true)
        ],
        predicate: NSPredicate(format: "carryForwardCount > 0 AND isCompleted == false"),
        animation: .default
    )
    private var unfinishedTasks: FetchedResults<DCTask>

    @State private var showClearConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("\(unfinishedTasks.count) carried forward")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                if !unfinishedTasks.isEmpty {
                    Button("Clear all") {
                        showClearConfirm = true
                    }
                    .font(.caption)
                    .foregroundStyle(.red)
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            if unfinishedTasks.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(unfinishedTasks) { task in
                            UnfinishedTaskRow(task: task)
                            Divider()
                                .padding(.leading, 40)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .alert("Clear All Unfinished?", isPresented: $showClearConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Clear All", role: .destructive) { clearAll() }
        } message: {
            Text("This will remove the carry-forward history for all \(unfinishedTasks.count) tasks. The tasks themselves are not deleted.")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text("No carried-forward tasks")
                .font(.headline)
            Text("Tasks you don't finish today appear here tomorrow")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private func clearAll() {
        for task in unfinishedTasks {
            task.carryForwardCount = 0
            task.isChronic = false
            task.lastCarryForwardDate = nil
        }
        CoreDataStack.shared.saveContext()
    }
}

private struct UnfinishedTaskRow: View {
    @ObservedObject var task: DCTask
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                completeTask()
            } label: {
                Image(systemName: "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text((task.title as String?) ?? "Untitled")
                        .font(.body)
                        .lineLimit(2)

                    if task.isChronic {
                        Circle()
                            .fill(.red)
                            .frame(width: 6, height: 6)
                    }
                }

                Text("Carried forward \(task.carryForwardCount) time\(task.carryForwardCount == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(task.isChronic ? .red : .secondary)

                if let lastDate = task.lastCarryForwardDate {
                    Text("Last: \(lastDate.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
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

    private func completeTask() {
        Task {
            await EventKitSyncCoordinator.shared.markComplete(task)
        }
    }

    private func deleteTask() {
        Task {
            await EventKitSyncCoordinator.shared.deleteTask(task)
        }
    }
}
