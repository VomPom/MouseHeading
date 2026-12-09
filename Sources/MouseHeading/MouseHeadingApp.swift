import AppKit
import SwiftUI

@main
enum MouseHeadingMain {
    private static var keepAlive: AppDelegate?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        keepAlive = delegate
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let model = AppModel()

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var closedPopoverAt = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        installStatusItem()
        model.onInterfaceChange = { [weak self] in
            self?.refreshStatusItemLabel()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func popoverWillShow(_ notification: Notification) {
        model.refreshAccessibility()
        guard let host = popover?.contentViewController as? NSHostingController<MenuPanel> else { return }
        // 弹出面板关掉时，SwiftUI 不会重画。每次打开都换一份视图，才能读到刚才的权限结果。
        host.rootView = MenuPanel(model: model)
    }

    func popoverDidShow(_ notification: Notification) {
        model.refreshAccessibility()
        fitPopover()
    }

    func popoverDidClose(_ notification: Notification) {
        closedPopoverAt = Date()
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.isVisible = true
        if let button = item.button {
            button.image = MenuBarIcon.makeImage()
            button.imagePosition = .imageOnly
            refreshStatusItemLabel(button)
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        statusItem = item

        let host = NSHostingController(rootView: MenuPanel(model: model))
        host.sizingOptions = .preferredContentSize
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        popover.contentViewController = host
        self.popover = popover
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
            return
        }
        // 点状态栏按钮时，系统会先把弹出面板关掉，再把这次点击交给按钮。刚关掉就不要马上再打开。
        if Date().timeIntervalSince(closedPopoverAt) < 0.25 { return }
        model.refreshAccessibility()
        fitPopover()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func refreshStatusItemLabel(_ button: NSStatusBarButton? = nil) {
        guard let button = button ?? statusItem?.button else { return }
        button.setAccessibilityLabel(Copy.appName())
        button.toolTip = Copy.appName()
    }

    private func fitPopover() {
        guard let host = popover?.contentViewController else { return }
        host.view.layoutSubtreeIfNeeded()
        let fitted = host.view.fittingSize
        let height = min(max(fitted.height, 220), 720)
        popover?.contentSize = NSSize(width: 360, height: height > 1 ? height : 420)
    }
}
