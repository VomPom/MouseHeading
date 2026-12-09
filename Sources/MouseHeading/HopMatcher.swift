import Foundation

struct ScreenPose: Codable, Equatable {
    var displayID: UInt32
    var yaw: Double
    var pitch: Double

    func distance(yaw: Double, pitch: Double) -> Double {
        hypot(self.yaw - yaw, self.pitch - pitch)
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
    func aimedID(yaw: Double, pitch: Double, speed: Double, poses: [ScreenPose]) -> UInt32? {
        guard speed <= HeadTuning.stillSpeed, !poses.isEmpty else { return nil }
        return chosenID(yaw: yaw, pitch: pitch, poses: poses)
    }

    /// 需要跳屏时返回目标屏幕；这一帧不该动光标时返回 nil。
    mutating func feed(yaw: Double, pitch: Double, speed: Double, time: TimeInterval, poses: [ScreenPose]) -> UInt32? {
        guard !poses.isEmpty else { return nil }
        guard speed <= HeadTuning.stillSpeed else {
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
