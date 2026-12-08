import Foundation

enum HeadTuning {
    /// rad/s。低于这个值视为头已经停住。
    static let stillSpeed = 0.5
    /// 停稳这么久才跳屏，也是逐块校准的自动记下时间。
    static let dwell = 0.4
    /// 两次跳屏的最短间隔，避免左右来回甩头时连跳。
    static let hopInterval = 0.75
    /// 已经停在某块屏幕时，新方向要比它近出这么多度才离开。
    static let switchMargin = 6.0
    /// 比已记下的屏幕近于这个角度时，按钮也不让记，避免两块屏叠在同一个方向。
    static let forceSeparation = 2.0
    /// 自动记下要求转过的最小角度。比这小仍可按按钮确认。
    static let autoSeparation = 5.0
    static let smoothResponse = 0.38
}
