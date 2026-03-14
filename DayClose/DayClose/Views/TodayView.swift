import SwiftUI
import CoreData

struct TodayView: View {
    @Environment(\.managedObjectContext) private var context

    @FetchRequest(
        sortDescriptors: [
            NSSortDescriptor(keyPath: \DCTask.priority, ascending: true),
            NSSortDescriptor(keyPath: \DCTask.dueDate, ascending: true)
        ],
        predicate: NSPredicate(
            format: "dueDate >= %@ AND dueDate < %@ AND isCompleted == false",
            Calendar.current.startOfDay(for: Date()) as NSDate,
            Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))! as NSDate
        ),
        animation: .default
    )
    private var todayTasks: FetchedResults<DCTask>

    @State private var showAddTask = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(headerTitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            if todayTasks.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(todayTasks) { task in
                            TaskRowView(task: task)
                            Divider()
                                .padding(.leading, 40)
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            Divider()

            // Footer
            HStack {
                Button {
                    showAddTask = true
                } label: {
                    Label("Add Reminder", systemImage: "plus")
                        .font(.subheadline)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)

                Spacer()

                if hasUnfinishedFromPast {
                    NavigationLink {
                        UnfinishedView()
                    } label: {
                        Text("Unfinished (\(unfinishedCount))")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .sheet(isPresented: $showAddTask) {
            AddTaskView()
                .environment(\.managedObjectContext, context)
        }
        .onChange(of: todayTasks.count) { _ in
            postPendingCountUpdate()
        }
        .onAppear {
            postPendingCountUpdate()
        }
    }

    private var headerTitle: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: Date())
    }

    private var hasUnfinishedFromPast: Bool {
        unfinishedCount > 0
    }

    private var unfinishedCount: Int {
        let request = NSFetchRequest<DCTask>(entityName: "DCTask")
        request.predicate = NSPredicate(format: "carryForwardCount > 0 AND isCompleted == false")
        return (try? context.count(for: request)) ?? 0
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(.green)
            Text("No tasks due today")
                .font(.headline)
            Text("Tap + Add Reminder to create one")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private func postPendingCountUpdate() {
        NotificationCenter.default.post(name: .pendingCountChanged, object: todayTasks.count)
    }
}
