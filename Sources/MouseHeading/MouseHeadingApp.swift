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
        if let directory = ProcessInfo.processInfo.environment["MOUSEHEADING_SHOT"] {
            installStatusItem()
            DispatchQueue.main.async {
                self.exportDocumentationShots(URL(fileURLWithPath: directory, isDirectory: true))
                NSApp.terminate(nil)
            }
            return
        }
        model.start()
        installStatusItem()
        model.onInterfaceChange = { [weak self] in
            self?.refreshStatusItemLabel()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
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
        let size = hostSize()
        popover.contentSize = size
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func refreshStatusItemLabel(_ button: NSStatusBarButton? = nil) {
        guard let button = button ?? statusItem?.button else { return }
        button.setAccessibilityLabel(Copy.appName())
        button.toolTip = Copy.appName()
    }

    private func exportDocumentationShots(_ directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scenes = ["menu", "front", "next", "verify"]
        for scene in scenes {
            model.prepareDocumentation(scene)
            if scene == "menu" {
                togglePopover(nil)
            }
            pump(0.6)
            let windows = model.documentationWindows()
            switch scene {
            case "menu":
                if let window = popover?.contentViewController?.view.window {
                    capture(window, to: directory.appendingPathComponent("calibrate-menu.png"), chrome: true)
                }
                popover?.performClose(nil)
            case "front":
                if let window = windows.calibration {
                    capture(window, to: directory.appendingPathComponent("calibrate-front.png"), chrome: true)
                }
            case "next":
                if let window = windows.calibration {
                    capture(window, to: directory.appendingPathComponent("calibrate-next.png"), chrome: true)
                }
                if let window = windows.crosshair {
                    capture(window, to: directory.appendingPathComponent("calibrate-crosshair.png"), chrome: false)
                }
            case "verify":
                if let window = windows.calibration {
                    capture(window, to: directory.appendingPathComponent("calibrate-verify.png"), chrome: true)
                }
            default:
                break
            }
        }
    }

    private func pump(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func capture(_ window: NSWindow, to url: URL, chrome: Bool) {
        window.orderFrontRegardless()
        pump(0.15)
        if chrome, captureWindowImage(window, to: url) { return }
        guard let view = chrome ? window.contentView?.superview : window.contentView else { return }
        view.layoutSubtreeIfNeeded()
        let bounds = view.bounds
        guard bounds.width > 2, bounds.height > 2,
              let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        view.cacheDisplay(in: bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url)
        print("wrote \(url.lastPathComponent) \(data.count) bytes")
    }

    private func captureWindowImage(_ window: NSWindow, to url: URL) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-l", "\(window.windowNumber)", "-o", "-x", url.path]
        do {
            try task.run()
            task.waitUntilExit()
        } catch {
            return false
        }
        guard task.terminationStatus == 0,
              let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int),
              size > 2000 else { return false }
        print("captured \(url.lastPathComponent) \(size) bytes")
        return true
    }

    private func hostSize() -> NSSize {
        guard let host = popover?.contentViewController else {
            return NSSize(width: 360, height: 420)
        }
        let fitted = host.view.fittingSize
        let height = min(max(fitted.height, 220), 720)
        return NSSize(width: 360, height: height > 1 ? height : 420)
    }
}
