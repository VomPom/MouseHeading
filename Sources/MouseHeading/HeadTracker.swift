import CoreMotion
import Foundation

/// 相对定零姿态的头部角度。yaw 向右为正，pitch 抬头为正，单位是度。
struct HeadSample: Equatable {
    var yaw: Double = 0
    var pitch: Double = 0
    var roll: Double = 0
    var rotationSpeed: Double = 0
    var timestamp: TimeInterval?
    var connected = false
    var calibrated = false
    var note = ""
}

/// 读取带头部追踪的耳机。定零调用 `calibrate()`，取停稳那一段里最接近平均值的一帧，之后的角度都相对它。
final class HeadTracker: NSObject, CMHeadphoneMotionManagerDelegate {
    var onSample: ((HeadSample) -> Void)?

    private let manager = CMHeadphoneMotionManager()
    private var reference: CMAttitude?
    /// 头停着的时候留下的姿态，只保留大约一个停稳时长。
    private var recent: [(time: TimeInterval, attitude: CMAttitude)] = []
    private var smoothYaw = 0.0
    private var smoothPitch = 0.0
    private var smoothRoll = 0.0
    private var connected = false

    private(set) var calibrated = false

    func start() {
        manager.delegate = self
        manager.startConnectionStatusUpdates()
        if manager.isDeviceMotionAvailable {
            connected = true
            startStreamIfAvailable()
        }
        emit(note: authorizationNote())
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        manager.stopConnectionStatusUpdates()
    }

    @discardableResult
    func calibrate() -> Bool {
        var attitudes = recent.map(\.attitude)
        if attitudes.isEmpty, let current = manager.deviceMotion?.attitude.copy() as? CMAttitude {
            attitudes = [current]
        }
        guard let attitude = representative(attitudes) else { return false }
        reference = attitude
        calibrated = true
        smoothYaw = 0
        smoothPitch = 0
        smoothRoll = 0
        recent.removeAll()
        if let motion = manager.deviceMotion {
            ingest(motion)
        } else {
            emit(note: "")
        }
        return true
    }

    func clearReference() {
        reference = nil
        calibrated = false
        smoothYaw = 0
        smoothPitch = 0
        smoothRoll = 0
        recent.removeAll()
        emit(note: "")
    }

    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        connected = true
        if manager.isDeviceMotionAvailable {
            startStreamIfAvailable()
            emit(note: authorizationNote())
        } else {
            emit(note: "连上的耳机没有头部追踪。需要 AirPods Pro、AirPods Max，或其他支持头部追踪的耳机。")
        }
    }

    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        connected = false
        calibrated = false
        reference = nil
        recent.removeAll()
        smoothYaw = 0
        smoothPitch = 0
        smoothRoll = 0
        emit(note: "耳机已断开。重连后看向正前方的屏幕，再定一次零点。")
    }

    private func startStreamIfAvailable() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            guard let self else { return }
            if let error {
                self.emit(note: error.localizedDescription)
                return
            }
            guard let motion else { return }
            self.connected = true
            self.ingest(motion)
        }
    }

    private func ingest(_ motion: CMDeviceMotion) {
        remember(motion)
        guard let relative = motion.attitude.copy() as? CMAttitude else { return }
        guard let reference else {
            emit(note: authorizationNote(), motion: motion)
            return
        }
        relative.multiply(byInverseOf: reference)
        // CoreMotion 的 yaw 向左转为正，这里翻成向右为正。
        let yaw = -relative.yaw * 180 / .pi
        let pitch = relative.pitch * 180 / .pi
        let roll = relative.roll * 180 / .pi
        let response = HeadTuning.smoothResponse
        smoothYaw += (yaw - smoothYaw) * response
        smoothPitch += (pitch - smoothPitch) * response
        smoothRoll += (roll - smoothRoll) * response
        emit(note: "", motion: motion)
    }

    private func emit(note: String, motion: CMDeviceMotion? = nil) {
        let rate = motion?.rotationRate
        let speed = hypot(hypot(rate?.x ?? 0, rate?.y ?? 0), rate?.z ?? 0)
        onSample?(HeadSample(
            yaw: smoothYaw,
            pitch: smoothPitch,
            roll: smoothRoll,
            rotationSpeed: speed,
            timestamp: motion?.timestamp,
            connected: connected,
            calibrated: calibrated,
            note: note
        ))
    }

    private func remember(_ motion: CMDeviceMotion) {
        let rate = motion.rotationRate
        let speed = hypot(hypot(rate.x, rate.y), rate.z)
        guard speed <= HeadTuning.stillSpeed, let copy = motion.attitude.copy() as? CMAttitude else {
            recent.removeAll()
            return
        }
        recent.append((motion.timestamp, copy))
        let cutoff = motion.timestamp - HeadTuning.dwell
        recent.removeAll { $0.time < cutoff }
    }

    /// 用各帧相对第一帧的角度找平均值，再挑离它最近的那一帧真实姿态。
    private func representative(_ attitudes: [CMAttitude]) -> CMAttitude? {
        guard let first = attitudes.first else { return nil }
        if attitudes.count == 1 { return first.copy() as? CMAttitude }
        var yaws: [Double] = []
        var pitches: [Double] = []
        var kept: [CMAttitude] = []
        for attitude in attitudes {
            guard let relative = attitude.copy() as? CMAttitude else { continue }
            relative.multiply(byInverseOf: first)
            yaws.append(relative.yaw)
            pitches.append(relative.pitch)
            kept.append(attitude)
        }
        guard let index = PoseAverage.indexClosestToMean(yaw: yaws, pitch: pitches),
              kept.indices.contains(index) else {
            return first.copy() as? CMAttitude
        }
        return kept[index].copy() as? CMAttitude
    }

    private func authorizationNote() -> String {
        switch CMHeadphoneMotionManager.authorizationStatus() {
        case .denied, .restricted:
            return "运动与健身权限已关闭。到系统设置 → 隐私与安全性 → 运动与健身里打开「转头跳屏」。"
        default:
            return ""
        }
    }
}
