import SwiftUI

struct PopoverRootView: View {
    @Environment(\.managedObjectContext) private var context
    @State private var selectedTab: Tab = .today
    @State private var showSettings = false

    enum Tab {
        case today, unfinished, completed
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("DayClose")
                    .font(.headline)
                Spacer()
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Settings")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Divider()

            // Tab bar
            HStack(spacing: 0) {
                TabButton(title: "Today", isSelected: selectedTab == .today) {
                    selectedTab = .today
                }
                TabButton(title: "Unfinished", isSelected: selectedTab == .unfinished) {
                    selectedTab = .unfinished
                }
                TabButton(title: "Completed", isSelected: selectedTab == .completed) {
                    selectedTab = .completed
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            Divider()
                .padding(.top, 8)

            // Content
            switch selectedTab {
            case .today:
                TodayView()
            case .unfinished:
                UnfinishedView()
            case .completed:
                CompletedView()
            }
        }
        .frame(width: 340, height: 480)
        .onReceive(NotificationCenter.default.publisher(for: .showUnfinishedView)) { _ in
            selectedTab = .unfinished
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environment(\.managedObjectContext, context)
                .frame(width: 420, height: 520)
        }
    }
}

private struct TabButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? .primary : .secondary)
                .padding(.vertical, 4)
                .padding(.horizontal, 12)
                .background(
                    isSelected
                        ? RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.15))
                        : nil
                )
        }
        .buttonStyle(.plain)
    }
}
