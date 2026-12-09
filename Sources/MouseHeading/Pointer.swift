import AppKit
import ApplicationServices
import CoreGraphics

enum DisplayReader {
    static func snapshot() -> [LayoutScreen] {
        NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            let id = number.uint32Value
            return LayoutScreen(
                id: id,
                frame: screen.frame,
                visibleFrame: screen.visibleFrame,
                name: screen.localizedName,
                vendor: CGDisplayVendorNumber(id),
                model: CGDisplayModelNumber(id),
                serial: CGDisplaySerialNumber(id)
            )
        }
    }
}

enum Pointer {
    private static var trustCache: (value: Bool, at: TimeInterval)?

    /// `AXIsProcessTrusted()` 会把启动时的「未授权」一直留着。这里每次都重新问，并用一次实际读取核对。
    static func isTrusted(fresh: Bool = false) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        if !fresh, let trustCache, now - trustCache.at < 0.5 {
            return trustCache.value
        }
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: false] as CFDictionary
        var trusted = AXIsProcessTrustedWithOptions(options)
        if !trusted {
            trusted = canReadFocusedApplication()
        }
        trustCache = (trusted, now)
        return trusted
    }

    /// 能读到当前焦点，说明辅助功能已经对本进程生效。
    private static func canReadFocusedApplication() -> Bool {
        let system = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(system, kAXFocusedApplicationAttribute as CFString, &value)
        return error == .success || error == .noValue
    }

    /// 把光标送到这块屏幕可见区域的中心。没授权辅助功能时仍会尝试直接跳转。
    @discardableResult
    static func jump(to screen: LayoutScreen, among screens: [LayoutScreen]) -> Bool {
        let height = Geometry.primaryHeight(screens: screens)
        guard height > 0 else { return false }
        let appKit = CGPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)
        let quartz = Geometry.quartzPoint(appKit: appKit, primaryHeight: height)
        CGAssociateMouseAndMouseCursorPosition(0)
        let warped = CGWarpMouseCursorPosition(quartz) == .success
        CGAssociateMouseAndMouseCursorPosition(1)
        if isTrusted(),
           let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: quartz, mouseButton: .left) {
            event.post(tap: .cghidEventTap)
        }
        return warped
    }

    static func requestAccessibility() {
        trustCache = nil
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }
}
