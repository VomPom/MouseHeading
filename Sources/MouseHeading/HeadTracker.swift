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

/// 读取带头部追踪的耳机。定零只调用一次 `calibrate()`，之后的角度都相对那一帧。
final class HeadTracker: NSObject, CMHeadphoneMotionManagerDelegate {
    var onSample: ((HeadSample) -> Void)?

    private let manager = CMHeadphoneMotionManager()
    private var reference: CMAttitude?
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
        guard let attitude = manager.deviceMotion?.attitude.copy() as? CMAttitude else { return false }
        reference = attitude
        calibrated = true
        smoothYaw = 0
        smoothPitch = 0
        smoothRoll = 0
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

    private func authorizationNote() -> String {
        switch CMHeadphoneMotionManager.authorizationStatus() {
        case .denied, .restricted:
            return "运动与健身权限已关闭。到系统设置 → 隐私与安全性 → 运动与健身里打开「转头跳屏」。"
        default:
            return ""
        }
    }
}
