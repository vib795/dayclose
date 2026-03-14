import AppKit
import SwiftUI
import Combine

class StatusBarController {
    private var statusItem: NSStatusItem
    private var popover: NSPopover
    private var eventMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true

        let rootView = PopoverRootView()
            .environment(\.managedObjectContext, CoreDataStack.shared.viewContext)
        popover.contentViewController = NSHostingController(rootView: rootView)
        popover.contentSize = CGSize(width: 340, height: 480)

        configureStatusButton()
        setupEventMonitor()
        observePendingCount()
    }

    // MARK: - Public

    func showPopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func openUnfinishedView() {
        showPopover()
        NotificationCenter.default.post(name: .showUnfinishedView, object: nil)
    }

    // MARK: - Private

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "checkmark.circle", accessibilityDescription: "DayClose")
        button.image?.isTemplate = true
        button.action = #selector(togglePopover)
        button.target = self
    }

    private func setupEventMonitor() {
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.popover.isShown else { return }
            self.popover.performClose(nil)
        }
    }

    private func observePendingCount() {
        NotificationCenter.default.publisher(for: .pendingCountChanged)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let count = notification.object as? Int else { return }
                self?.updateStatusIcon(pendingCount: count)
            }
            .store(in: &cancellables)
    }

    func updateStatusIcon(pendingCount: Int) {
        guard let button = statusItem.button else { return }
        if pendingCount == 0 {
            button.image = NSImage(systemSymbolName: "checkmark.circle", accessibilityDescription: "DayClose — all done")
            button.image?.isTemplate = true
            button.title = ""
        } else {
            button.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: "DayClose — \(pendingCount) tasks pending")
            button.image?.isTemplate = true
            button.title = " \(pendingCount)"
        }
    }

    @objc private func togglePopover() {
        showPopover()
    }

    deinit {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }
}

extension Notification.Name {
    static let pendingCountChanged = Notification.Name("com.dayclose.pendingCountChanged")
    static let showUnfinishedView = Notification.Name("com.dayclose.showUnfinishedView")
}
