import CoreGraphics
import Foundation

struct LayoutScreen: Equatable, Identifiable {
    var id: UInt32
    var frame: CGRect
    var visibleFrame: CGRect
    var name: String
}

struct DiagramRect: Equatable, Identifiable {
    var id: UInt32
    var rect: CGRect
}

enum AngleFormat {
    static func signed(_ degrees: Double) -> String {
        String(format: "%+.0f°", degrees)
    }
}

enum Geometry {
    static func defaultZeroID(screens: [LayoutScreen], cursor: CGPoint?) -> UInt32? {
        if let cursor, let hit = screens.first(where: { $0.frame.contains(cursor) }) {
            return hit.id
        }
        return screens.first { $0.frame.origin == .zero }?.id ?? screens.first?.id
    }

    static func displayID(at point: CGPoint, screens: [LayoutScreen]) -> UInt32? {
        screens.first { $0.frame.contains(point) }?.id
    }

    /// 正前方那块放在第一步，其余按从左到右、再从下到上。
    static func wizardOrder(screens: [LayoutScreen], primary: UInt32) -> [LayoutScreen] {
        guard let first = screens.first(where: { $0.id == primary }) else { return screens }
        let rest = screens.filter { $0.id != primary }.sorted { a, b in
            if abs(a.frame.midX - b.frame.midX) > 80 {
                return a.frame.midX < b.frame.midX
            }
            return a.frame.midY < b.frame.midY
        }
        return [first] + rest
    }

    static func phrase(screen: CGRect, zero: CGRect) -> String {
        let dx = screen.midX - zero.midX
        let dy = screen.midY - zero.midY
        let horizontal: String
        if dx <= -zero.width * 0.2 {
            horizontal = "左"
        } else if dx >= zero.width * 0.2 {
            horizontal = "右"
        } else {
            horizontal = ""
        }
        let vertical: String
        if dy >= zero.height * 0.2 {
            vertical = "上"
        } else if dy <= -zero.height * 0.2 {
            vertical = "下"
        } else {
            vertical = ""
        }
        switch (horizontal, vertical) {
        case ("", ""): return "正前方的屏幕"
        case ("左", ""): return "左边的屏幕"
        case ("右", ""): return "右边的屏幕"
        case ("", "上"): return "上面的屏幕"
        case ("", "下"): return "下面的屏幕"
        case ("左", "上"): return "左上方的屏幕"
        case ("右", "上"): return "右上方的屏幕"
        case ("左", "下"): return "左下方的屏幕"
        case ("右", "下"): return "右下方的屏幕"
        default: return "旁边的屏幕"
        }
    }

    static func phrases(screens: [LayoutScreen], zeroID: UInt32) -> [UInt32: String] {
        guard let zero = screens.first(where: { $0.id == zeroID }) else { return [:] }
        let bases = screens.map { phrase(screen: $0.frame, zero: zero.frame) }
        var baseCounts: [String: Int] = [:]
        for base in bases { baseCounts[base, default: 0] += 1 }

        var result: [UInt32: String] = [:]
        var seen: [String: Int] = [:]
        for (screen, base) in zip(screens, bases) {
            var text = base
            if baseCounts[base, default: 0] > 1 {
                text = screen.name.isEmpty ? base : "\(base)（\(screen.name)）"
            }
            let prior = seen[text, default: 0]
            seen[text] = prior + 1
            if prior > 0 {
                text += " \(prior + 1)"
            }
            result[screen.id] = text
        }
        return result
    }

    static func primaryHeight(screens: [LayoutScreen]) -> CGFloat {
        screens.first { $0.frame.origin == .zero }?.frame.height ?? 0
    }

    /// AppKit 坐标原点在主屏左下，Quartz 光标坐标原点在主屏左上。
    static func quartzPoint(appKit point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }

    /// 把屏幕排进示意图。物理上更高的屏幕画在视图更上方。
    static func diagramRects(screens: [LayoutScreen], in size: CGSize, padding: CGFloat = 12) -> [DiagramRect] {
        guard !screens.isEmpty, size.width > padding * 2, size.height > padding * 2,
              let minX = screens.map(\.frame.minX).min(),
              let minY = screens.map(\.frame.minY).min(),
              let maxX = screens.map(\.frame.maxX).max(),
              let maxY = screens.map(\.frame.maxY).max(),
              maxX > minX, maxY > minY else { return [] }
        let boundsW = maxX - minX
        let boundsH = maxY - minY
        let scale = min((size.width - padding * 2) / boundsW, (size.height - padding * 2) / boundsH)
        let usedW = boundsW * scale
        let usedH = boundsH * scale
        let originX = (size.width - usedW) / 2
        let originY = (size.height - usedH) / 2
        return screens.map { screen in
            DiagramRect(
                id: screen.id,
                rect: CGRect(
                    x: originX + (screen.frame.minX - minX) * scale,
                    y: originY + (maxY - screen.frame.maxY) * scale,
                    width: screen.frame.width * scale,
                    height: screen.frame.height * scale
                )
            )
        }
    }
}
