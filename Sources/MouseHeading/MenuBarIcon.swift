import AppKit

enum MenuBarIcon {
    static func makeImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 17), flipped: false) { _ in
            NSColor.black.set()
            drawAirPod()
            drawDisplay()
            drawCursor()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func drawAirPod() {
        let earbud = NSBezierPath()
        earbud.move(to: NSPoint(x: 3.3, y: 13.5))
        earbud.curve(to: NSPoint(x: 6.25, y: 10.5),
                     controlPoint1: NSPoint(x: 5.25, y: 13.5),
                     controlPoint2: NSPoint(x: 6.6, y: 12.2))
        earbud.line(to: NSPoint(x: 5.15, y: 4.5))
        earbud.curve(to: NSPoint(x: 3.05, y: 4.85),
                     controlPoint1: NSPoint(x: 4.9, y: 3.2),
                     controlPoint2: NSPoint(x: 2.8, y: 3.55))
        earbud.line(to: NSPoint(x: 3.7, y: 8.55))
        earbud.curve(to: NSPoint(x: 0.65, y: 10.85),
                     controlPoint1: NSPoint(x: 2, y: 8.2),
                     controlPoint2: NSPoint(x: 0.65, y: 9.15))
        earbud.curve(to: NSPoint(x: 3.3, y: 13.5),
                     controlPoint1: NSPoint(x: 0.65, y: 12.4),
                     controlPoint2: NSPoint(x: 1.75, y: 13.5))
        earbud.close()
        earbud.windingRule = .evenOdd
        earbud.appendOval(in: NSRect(x: 1.65, y: 10.3, width: 1.65, height: 1.15))
        earbud.fill()
    }

    private static func drawDisplay() {
        // Leave the lower-right corner open for the pointer.
        let display = NSBezierPath()
        display.lineWidth = 1.4
        display.lineCapStyle = .round
        display.move(to: NSPoint(x: 14.65, y: 5.9))
        display.line(to: NSPoint(x: 9.6, y: 5.9))
        display.curve(to: NSPoint(x: 8, y: 7.5),
                      controlPoint1: NSPoint(x: 8.7, y: 5.9),
                      controlPoint2: NSPoint(x: 8, y: 6.6))
        display.line(to: NSPoint(x: 8, y: 13.6))
        display.curve(to: NSPoint(x: 9.6, y: 15.2),
                      controlPoint1: NSPoint(x: 8, y: 14.5),
                      controlPoint2: NSPoint(x: 8.7, y: 15.2))
        display.line(to: NSPoint(x: 17.8, y: 15.2))
        display.curve(to: NSPoint(x: 19.4, y: 13.6),
                      controlPoint1: NSPoint(x: 18.7, y: 15.2),
                      controlPoint2: NSPoint(x: 19.4, y: 14.5))
        display.line(to: NSPoint(x: 19.4, y: 10.7))
        display.move(to: NSPoint(x: 12.8, y: 5.9))
        display.line(to: NSPoint(x: 12.8, y: 3.3))
        display.move(to: NSPoint(x: 10.65, y: 3.3))
        display.line(to: NSPoint(x: 14.95, y: 3.3))
        display.stroke()
    }

    private static func drawCursor() {
        let cursor = NSBezierPath()
        cursor.move(to: NSPoint(x: 16.4, y: 10))
        cursor.line(to: NSPoint(x: 21.75, y: 5.1))
        cursor.line(to: NSPoint(x: 19.35, y: 4.85))
        cursor.line(to: NSPoint(x: 20.45, y: 2.05))
        cursor.line(to: NSPoint(x: 19, y: 1.45))
        cursor.line(to: NSPoint(x: 17.9, y: 4.2))
        cursor.line(to: NSPoint(x: 16.4, y: 2.8))
        cursor.close()
        cursor.fill()
    }
}
