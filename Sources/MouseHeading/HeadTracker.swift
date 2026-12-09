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
    var situation: HeadSituation = .none
}

enum HeadSituation: Equatable {
    case none
    case motionDenied
    case noTracking
    case disconnected
    case message(String)

    var text: String {
        switch self {
        case .none: return ""
        case .motionDenied: return Copy.motionDenied()
        case .noTracking: return Copy.headphonesLackTracking()
        case .disconnected: return Copy.headphonesDisconnected()
        case .message(let text): return text
        }
    }
}

/// 读取带头部追踪的耳机。定零调用 `calibrate()`，取停稳那一段里最接近平均值的一帧，之后的角度都相对它。
final class HeadTracker: NSObject, CMHeadphoneMotionManagerDelegate {
    var onSample: ((HeadSample) -> Void)?

    private var manager = CMHeadphoneMotionManager()
    private var reference: CMAttitude?
    /// 头停着的时候留下的姿态，只保留大约一个停稳时长。
    private var recent: [(time: TimeInterval, attitude: CMAttitude)] = []
    private var smoothYaw = 0.0
    private var smoothPitch = 0.0
    private var smoothRoll = 0.0
    private var connected = false
    /// 断开或重新开流时加一，用来作废还没执行的重试。
    private var streamAttempt = 0
    /// 自己调用 stop 也会触发断开回调。这段时间内的断开不当成用户摘了耳机。
    private var ignoreDisconnectUntil = Date.distantPast
    private var lastMotionTime: Date?
    private var recoveries = 0

    private(set) var calibrated = false

    func start() {
        manager.delegate = self
        manager.startConnectionStatusUpdates()
        if manager.isDeviceMotionAvailable {
            connected = true
            beginStream()
        }
        emit(situation: authorizationSituation())
    }

    func stop() {
        streamAttempt += 1
        stopMotionUpdates()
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
            emit(situation: .none)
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
        emit(situation: .none)
    }

    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async { [weak self] in
            self?.handleConnect()
        }
    }

    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async { [weak self] in
            self?.handleDisconnect()
        }
    }

    private func handleConnect() {
        connected = true
        recoveries = 0
        // 会话还在就不要停掉再开。停掉会换掉姿态坐标系，原来的零点就对不上。
        if manager.isDeviceMotionActive {
            emit(situation: authorizationSituation())
            scheduleRecovery(attempt: streamAttempt)
            return
        }
        beginStream()
    }

    private func handleDisconnect() {
        // 摘下耳机只暂停。零点留着，戴上后不用再定一次。
        guard Date() >= ignoreDisconnectUntil else { return }
        streamAttempt += 1
        connected = false
        recent.removeAll()
        lastMotionTime = nil
        emit(situation: .disconnected)
    }

    /// 刚连上时头部追踪可能还没就绪，隔一小段再试。断开会换掉 attempt，这些重试就作废。
    private func beginStream() {
        streamAttempt += 1
        openStream(attempt: streamAttempt, remaining: 8)
        scheduleRecovery(attempt: streamAttempt)
    }

    private func openStream(attempt: Int, remaining: Int) {
        guard attempt == streamAttempt, connected else { return }
        if manager.isDeviceMotionAvailable {
            restartMotionUpdates()
            emit(situation: authorizationSituation())
            return
        }
        guard remaining > 0 else {
            emit(situation: .noTracking)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.openStream(attempt: attempt, remaining: remaining - 1)
        }
    }

    private func scheduleRecovery(attempt: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, attempt == self.streamAttempt, self.connected else { return }
            let quiet = self.lastMotionTime.map { Date().timeIntervalSince($0) > 1 } ?? true
            guard quiet, self.recoveries < 2 else { return }
            self.recoveries += 1
            self.replaceManager()
        }
    }

    /// 同一个管理器停掉再开会收不到数据。换一个新的，相当于重新打开应用时的那次启动。
    private func replaceManager() {
        ignoreDisconnectUntil = Date().addingTimeInterval(1.5)
        manager.delegate = nil
        manager.stopDeviceMotionUpdates()
        manager.stopConnectionStatusUpdates()
        let fresh = CMHeadphoneMotionManager()
        manager = fresh
        fresh.delegate = self
        fresh.startConnectionStatusUpdates()
        beginStream()
    }

    private func stopMotionUpdates() {
        ignoreDisconnectUntil = Date().addingTimeInterval(1.5)
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
        }
    }

    private func restartMotionUpdates() {
        stopMotionUpdates()
        guard manager.isDeviceMotionAvailable else { return }
        lastMotionTime = nil
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            guard let self else { return }
            if let error {
                self.emit(situation: .message(error.localizedDescription))
                return
            }
            guard let motion else { return }
            self.lastMotionTime = Date()
            self.connected = true
            self.recoveries = 0
            self.ingest(motion)
        }
    }

    private func ingest(_ motion: CMDeviceMotion) {
        remember(motion)
        guard let relative = motion.attitude.copy() as? CMAttitude else { return }
        guard let reference else {
            emit(situation: authorizationSituation(), motion: motion)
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
        emit(situation: .none, motion: motion)
    }

    private func emit(situation: HeadSituation = .none, motion: CMDeviceMotion? = nil) {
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
            note: situation.text,
            situation: situation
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

    private func authorizationSituation() -> HeadSituation {
        switch CMHeadphoneMotionManager.authorizationStatus() {
        case .denied, .restricted:
            return .motionDenied
        default:
            return .none
        }
    }
}
