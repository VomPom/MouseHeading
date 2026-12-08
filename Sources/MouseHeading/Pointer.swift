import AppKit
import ApplicationServices
import CoreGraphics

enum DisplayReader {
    static func snapshot() -> [LayoutScreen] {
        NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            return LayoutScreen(
                id: number.uint32Value,
                frame: screen.frame,
                visibleFrame: screen.visibleFrame,
                name: screen.localizedName
            )
        }
    }
}

enum Pointer {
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
        if AXIsProcessTrusted(),
           let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: quartz, mouseButton: .left) {
            event.post(tap: .cghidEventTap)
        }
        return warped
    }

    static func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }
}
