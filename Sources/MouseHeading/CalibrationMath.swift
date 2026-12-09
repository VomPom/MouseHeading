import Foundation

/// 停稳那一小段里的头部角度。记下时用平均，不用其中单独一帧。
enum PoseAverage {
    static func mean(yaw: [Double], pitch: [Double]) -> (yaw: Double, pitch: Double)? {
        guard !yaw.isEmpty, yaw.count == pitch.count else { return nil }
        let count = Double(yaw.count)
        return (yaw.reduce(0, +) / count, pitch.reduce(0, +) / count)
    }

    /// 挑离平均值最近的那一帧。定零时拿得到的是姿态样本，不能直接合成一帧平均姿态。
    static func indexClosestToMean(yaw: [Double], pitch: [Double]) -> Int? {
        guard let mean = mean(yaw: yaw, pitch: pitch) else { return nil }
        return zip(yaw, pitch).enumerated().min { lhs, rhs in
            hypot(lhs.element.0 - mean.yaw, lhs.element.1 - mean.pitch)
                < hypot(rhs.element.0 - mean.yaw, rhs.element.1 - mean.pitch)
        }?.offset
    }
}

/// 第一次校准何时允许按下、何时自动记下。
enum CaptureGate {
    static func progress(held: Double, dwell: Double) -> Double {
        guard dwell > 0, held > 0 else { return 0 }
        return min(1, held / dwell)
    }

    static func zeroReady(still: Bool, held: Double, dwell: Double) -> Bool {
        still && held >= dwell
    }

    static func screenReady(still: Bool, separation: Double, directionOK: Bool, minimumSeparation: Double) -> Bool {
        still && directionOK && separation >= minimumSeparation
    }

    static func shouldAutoCapture(
        still: Bool,
        separation: Double,
        directionOK: Bool,
        held: Double,
        autoSeparation: Double,
        dwell: Double
    ) -> Bool {
        screenReady(
            still: still,
            separation: separation,
            directionOK: directionOK,
            minimumSeparation: autoSeparation
        ) && held >= dwell
    }
}
