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

    /// -1 是左或下，1 是右或上，0 是和零点差不多叠在一起。
    static func offsetSign(delta: CGFloat, span: CGFloat) -> Int {
        if delta <= -span * 0.2 { return -1 }
        if delta >= span * 0.2 { return 1 }
        return 0
    }

    static func phrase(screen: CGRect, zero: CGRect) -> String {
        let horizontal = offsetSign(delta: screen.midX - zero.midX, span: zero.width)
        let vertical = offsetSign(delta: screen.midY - zero.midY, span: zero.height)
        switch (horizontal, vertical) {
        case (0, 0): return "正前方的屏幕"
        case (-1, 0): return "左边的屏幕"
        case (1, 0): return "右边的屏幕"
        case (0, 1): return "上面的屏幕"
        case (0, -1): return "下面的屏幕"
        case (-1, 1): return "左上方的屏幕"
        case (1, 1): return "右上方的屏幕"
        case (-1, -1): return "左下方的屏幕"
        case (1, -1): return "右下方的屏幕"
        default: return "旁边的屏幕"
        }
    }

    /// 左右角向右为正，上下角抬头为正。屏幕在零点左侧时，角度也要在左侧，其余方向同理。
    static func directionAgrees(yaw: Double, pitch: Double, screen: CGRect, zero: CGRect) -> Bool {
        let horizontal = offsetSign(delta: screen.midX - zero.midX, span: zero.width)
        let vertical = offsetSign(delta: screen.midY - zero.midY, span: zero.height)
        let yawOK: Bool
        switch horizontal {
        case -1: yawOK = yaw < -HeadTuning.forceSeparation
        case 1: yawOK = yaw > HeadTuning.forceSeparation
        default: yawOK = true
        }
        let pitchOK: Bool
        switch vertical {
        case -1: pitchOK = pitch < -HeadTuning.forceSeparation
        case 1: pitchOK = pitch > HeadTuning.forceSeparation
        default: pitchOK = true
        }
        return yawOK && pitchOK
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
