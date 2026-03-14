import SwiftUI
import AppKit

@main
struct DayCloseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
                .environment(\.managedObjectContext, CoreDataStack.shared.viewContext)
        }
    }
}
