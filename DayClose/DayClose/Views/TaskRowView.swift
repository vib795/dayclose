import SwiftUI

struct TaskRowView: View {
    @ObservedObject var task: DCTask
    @State private var isCompleting = false
    @State private var showEditSheet = false
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // Checkbox
            Button {
                completeTask()
            } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(task.isCompleted ? .green : .secondary)
                    .opacity(isCompleting ? 0.5 : 1)
            }
            .buttonStyle(.plain)
            .disabled(isCompleting)
            .accessibilityLabel(task.isCompleted ? "Mark incomplete" : "Mark complete")

            // Task info
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text((task.title as String?) ?? "Untitled")
                        .font(.body)
                        .strikethrough(task.isCompleted)
                        .foregroundStyle(task.isCompleted ? .secondary : .primary)
                        .lineLimit(2)

                    if task.isChronic {
                        Circle()
                            .fill(.red)
                            .frame(width: 6, height: 6)
                            .help("Unfinished 3+ times")
                    }
                }

                HStack(spacing: 8) {
                    if let due = task.dueDate, !Calendar.current.isDateInToday(due) == false {
                        Text(timeString(due))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let list = task.listName, !list.isEmpty {
                        Text(list)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if task.isChronic {
                    Text("Unfinished \(task.carryForwardCount) times")
                        .font(.caption2)
                        .foregroundStyle(.red.opacity(0.8))
                }
            }

            Spacer()

            HStack(spacing: 6) {
                // Priority indicator
                if task.priority == 1 {
                    Image(systemName: "exclamationmark")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityLabel("High priority")
                }

                // Delete button (visible on hover)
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
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Edit") { showEditSheet = true }
            Button("Delete", role: .destructive) { deleteTask() }
        }
        .sheet(isPresented: $showEditSheet) {
            AddTaskView(existingTask: task)
                .environment(\.managedObjectContext, task.managedObjectContext!)
        }
    }

    private func completeTask() {
        isCompleting = true
        Task {
            await EventKitSyncCoordinator.shared.markComplete(task)
            await MainActor.run { isCompleting = false }
        }
    }

    private func deleteTask() {
        Task {
            await EventKitSyncCoordinator.shared.deleteTask(task)
        }
    }

    private func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
