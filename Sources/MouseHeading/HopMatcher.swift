import Foundation

struct ScreenPose: Codable, Equatable {
    var displayID: UInt32
    var yaw: Double
    var pitch: Double
    /// 拔掉再接上后，系统常会换掉 displayID。这几项用来把原来的角度认回来。
    var name: String?
    var width: Double?
    var height: Double?
    var vendor: UInt32?
    var model: UInt32?
    var serial: UInt32?

    func distance(yaw: Double, pitch: Double) -> Double {
        hypot(self.yaw - yaw, self.pitch - pitch)
    }

    func adopting(_ screen: LayoutScreen) -> ScreenPose {
        var copy = self
        copy.displayID = screen.id
        if !screen.name.isEmpty { copy.name = screen.name }
        copy.width = Double(screen.frame.width)
        copy.height = Double(screen.frame.height)
        if screen.vendor != 0 { copy.vendor = screen.vendor }
        if screen.model != 0 { copy.model = screen.model }
        if screen.serial != 0 { copy.serial = screen.serial }
        return copy
    }

    func matchesSerial(_ screen: LayoutScreen) -> Bool {
        guard let vendor, let model, let serial, serial != 0, screen.serial != 0 else { return false }
        return vendor == screen.vendor && model == screen.model && serial == screen.serial
    }

    func matchesNameAndSize(_ screen: LayoutScreen) -> Bool {
        guard let name, !name.isEmpty, name == screen.name else { return false }
        guard let width, let height else { return true }
        return abs(width - Double(screen.frame.width)) <= 2 && abs(height - Double(screen.frame.height)) <= 2
    }
}

enum InputQuiet {
    /// 最近有键盘或鼠标操作时返回 true。调用方要让停稳重新计时，而不是松手立刻跳。
    static func isBusy(lastInput: TimeInterval?, now: TimeInterval, quiet: TimeInterval = HeadTuning.inputQuiet) -> Bool {
        guard let lastInput else { return false }
        return now - lastInput < quiet
    }
}

/// 把当前头部角度收成「该跳向哪块屏」。转头过程中不跳，停稳后才跳；已经在某块屏上时要明显更靠近另一块才离开。
struct HopMatcher {
    private(set) var activeID: UInt32?
    private var pendingID: UInt32?
    private var pendingSince: TimeInterval?
    private var lastHopTime: TimeInterval = -.infinity

    mutating func reset(active: UInt32?) {
        activeID = active
        pendingID = nil
        pendingSince = nil
        lastHopTime = -.infinity
    }

    /// 头已经停住时，返回按滞回规则会认定的那块屏幕。转头过程中返回 nil。
    func aimedID(yaw: Double, pitch: Double, speed: Double, poses: [ScreenPose], handsBusy: Bool = false) -> UInt32? {
        guard !handsBusy, speed <= HeadTuning.stillSpeed, !poses.isEmpty else { return nil }
        return chosenID(yaw: yaw, pitch: pitch, poses: poses)
    }

    /// 需要跳屏时返回目标屏幕；这一帧不该动光标时返回 nil。
    /// `handsBusy` 时停稳作废，当前屏幕保持不变，松手后要重新停稳。
    mutating func feed(
        yaw: Double,
        pitch: Double,
        speed: Double,
        time: TimeInterval,
        poses: [ScreenPose],
        handsBusy: Bool = false
    ) -> UInt32? {
        guard !poses.isEmpty else { return nil }
        guard speed <= HeadTuning.stillSpeed, !handsBusy else {
            pendingID = nil
            pendingSince = nil
            return nil
        }

        let target = chosenID(yaw: yaw, pitch: pitch, poses: poses)
        if target == activeID {
            pendingID = nil
            pendingSince = nil
            return nil
        }
        if pendingID != target {
            pendingID = target
            pendingSince = time
            return nil
        }
        guard let since = pendingSince,
              time - since >= HeadTuning.dwell,
              time - lastHopTime >= HeadTuning.hopInterval else { return nil }
        activeID = target
        pendingID = nil
        pendingSince = nil
        lastHopTime = time
        return target
    }

    private func chosenID(yaw: Double, pitch: Double, poses: [ScreenPose]) -> UInt32 {
        let ranked = poses
            .map { (id: $0.displayID, distance: $0.distance(yaw: yaw, pitch: pitch)) }
            .sorted { $0.distance < $1.distance }
        let nearest = ranked[0]
        guard let activeID,
              let activeDistance = ranked.first(where: { $0.id == activeID })?.distance,
              nearest.id != activeID else { return nearest.id }
        if nearest.distance + HeadTuning.switchMargin < activeDistance {
            return nearest.id
        }
        return activeID
    }
}
