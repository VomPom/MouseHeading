import AppKit
import ApplicationServices
import Combine
import SwiftUI

struct Wizard: Equatable {
    enum Mode: Equatable {
        case full
        case rezero
    }

    var mode: Mode
    var order: [UInt32]
    var index: Int
    var captured: [ScreenPose]
    var finished: Bool
    var instruction: String
    var hint: String
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var sample = HeadSample()
    @Published private(set) var displays: [LayoutScreen] = []
    @Published private(set) var calibration: StoredCalibration?
    @Published private(set) var hoppingEnabled = true
    @Published private(set) var wizard: Wizard?
    @Published private(set) var status = "正在等待耳机"
    @Published private(set) var lastHop: String?
    @Published private(set) var holdProgress: Double = 0
    @Published private(set) var accessibilityTrusted = false

    private let tracker = HeadTracker()
    private var matcher = HopMatcher()
    private let store: CalibrationStore
    private let windows = CalibrationWindow()
    private var started = false
    private var captureLock = false
    private var stillSince: TimeInterval?
    private var pointerFailed = false
    private var screenObserver: NSObjectProtocol?

    init(store: CalibrationStore = CalibrationStore()) {
        self.store = store
    }

    func start() {
        guard !started else { return }
        started = true
        hoppingEnabled = store.hoppingEnabled
        accessibilityTrusted = AXIsProcessTrusted()
        displays = DisplayReader.snapshot()
        if let loaded = store.load() {
            applyLoaded(loaded)
        }
        tracker.onSample = { [weak self] sample in
            Task { @MainActor in
                self?.ingest(sample)
            }
        }
        tracker.start()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.reloadDisplays()
            }
        }
        refreshStatus()
    }

    func setHopping(_ enabled: Bool) {
        hoppingEnabled = enabled
        store.hoppingEnabled = enabled
        refreshStatus()
    }

    func requestAccessibility() {
        Pointer.requestAccessibility()
        accessibilityTrusted = AXIsProcessTrusted()
    }

    func refreshAccessibility() {
        accessibilityTrusted = AXIsProcessTrusted()
    }

    func beginFullWizard() {
        reloadDisplaysKeepingWizard()
        guard !displays.isEmpty else {
            status = "没有检测到屏幕。"
            return
        }
        let zero = Geometry.defaultZeroID(screens: displays, cursor: NSEvent.mouseLocation) ?? displays[0].id
        wizard = Wizard(
            mode: .full,
            order: Geometry.wizardOrder(screens: displays, primary: zero).map(\.id),
            index: 0,
            captured: [],
            finished: false,
            instruction: "",
            hint: ""
        )
        stillSince = nil
        holdProgress = 0
        updateWizardCopy()
        windows.show(model: self, on: frame(of: zero))
    }

    func beginRezero() {
        reloadDisplaysKeepingWizard()
        guard sample.connected else {
            status = "先连上带头部追踪的耳机。"
            return
        }
        guard let calibration, let zero = displays.first(where: { $0.id == calibration.zeroDisplayID }) else {
            beginFullWizard()
            return
        }
        wizard = Wizard(
            mode: .rezero,
            order: [zero.id],
            index: 0,
            captured: [],
            finished: false,
            instruction: "",
            hint: ""
        )
        stillSince = nil
        holdProgress = 0
        updateWizardCopy()
        windows.show(model: self, on: zero.frame)
    }

    func chooseZero(_ id: UInt32) {
        guard var wizard, wizard.mode == .full, wizard.index == 0, !wizard.finished else { return }
        guard displays.contains(where: { $0.id == id }) else { return }
        wizard.order = Geometry.wizardOrder(screens: displays, primary: id).map(\.id)
        self.wizard = wizard
        updateWizardCopy()
    }

    func primaryAction() {
        guard let wizard else { return }
        if wizard.finished {
            finishWizard()
        } else {
            captureCurrent()
        }
    }

    func cancelWizard() {
        guard wizard != nil else { return }
        wizard = nil
        stillSince = nil
        holdProgress = 0
        windows.close()
        refreshStatus()
    }

    func handleWindowClose() {
        guard wizard != nil else { return }
        wizard = nil
        stillSince = nil
        holdProgress = 0
        refreshStatus()
    }

    func clearCalibration() {
        calibration = nil
        store.clear()
        matcher.reset(active: nil)
        tracker.clearReference()
        lastHop = nil
        pointerFailed = false
        refreshStatus()
    }

    var phrases: [UInt32: String] {
        let zero = wizard?.order.first ?? calibration?.zeroDisplayID
        guard let zero else { return [:] }
        return Geometry.phrases(screens: displays, zeroID: zero)
    }

    var wizardTitle: String {
        guard let wizard else { return "校准屏幕" }
        if wizard.finished { return wizard.mode == .rezero ? "零点已更新" : "校准完成" }
        if wizard.mode == .rezero { return "定零点" }
        return "第 \(wizard.index + 1) 块，共 \(wizard.order.count) 块"
    }

    var highlightedDisplay: UInt32? {
        guard let wizard else { return nil }
        guard wizard.order.indices.contains(wizard.index) else { return wizard.order.first }
        return wizard.finished ? nil : wizard.order[wizard.index]
    }

    var canChooseZero: Bool {
        guard let wizard else { return false }
        return wizard.mode == .full && wizard.index == 0 && !wizard.finished
    }

    var showHoldProgress: Bool {
        guard let wizard else { return false }
        return wizard.mode == .full && wizard.index > 0 && !wizard.finished
    }

    var primaryTitle: String {
        guard let wizard else { return "记下" }
        if wizard.finished { return "完成" }
        if wizard.mode == .rezero || wizard.index == 0 { return "记下正前方" }
        return "记下这块屏幕"
    }

    var primaryEnabled: Bool {
        guard let wizard else { return false }
        if wizard.finished { return true }
        if wizard.mode == .full, displays.count < 2 { return false }
        return canCapture
    }

    var angleText: String? {
        guard sample.connected, sample.calibrated else { return nil }
        return "左右 \(AngleFormat.signed(sample.yaw))    上下 \(AngleFormat.signed(sample.pitch))"
    }

    private var canCapture: Bool {
        guard let wizard, !wizard.finished else { return false }
        guard sample.connected, sample.timestamp != nil, sample.rotationSpeed <= HeadTuning.stillSpeed else {
            return false
        }
        if wizard.index == 0 { return true }
        return separation >= HeadTuning.forceSeparation
    }

    private var separation: Double {
        guard let wizard else { return .greatestFiniteMagnitude }
        return wizard.captured.map { $0.distance(yaw: sample.yaw, pitch: sample.pitch) }.min()
            ?? .greatestFiniteMagnitude
    }

    private func ingest(_ sample: HeadSample) {
        self.sample = sample
        considerAutoCapture()
        if wizard?.finished != true {
            updateWizardCopy()
        }
        considerHop()
        refreshStatus()
    }

    private func considerAutoCapture() {
        guard !captureLock, let wizard, wizard.mode == .full, !wizard.finished, wizard.index > 0 else {
            if wizard == nil || wizard?.index == 0 || wizard?.finished == true {
                stillSince = nil
                holdProgress = 0
            }
            return
        }
        guard let time = sample.timestamp else { return }
        let ready = sample.connected
            && sample.rotationSpeed <= HeadTuning.stillSpeed
            && separation >= HeadTuning.autoSeparation
        guard ready else {
            stillSince = nil
            holdProgress = 0
            return
        }
        if stillSince == nil { stillSince = time }
        let elapsed = time - (stillSince ?? time)
        holdProgress = min(1, elapsed / HeadTuning.dwell)
        if elapsed >= HeadTuning.dwell {
            captureCurrent()
        }
    }

    private func captureCurrent() {
        guard !captureLock, var wizard, !wizard.finished, canCapture else { return }
        captureLock = true
        defer { captureLock = false }

        if wizard.mode == .rezero {
            guard tracker.calibrate() else {
                wizard.hint = "还没有头部数据，稍等一下再试。"
                self.wizard = wizard
                return
            }
            matcher.reset(active: calibration?.zeroDisplayID)
            wizard.finished = true
            wizard.instruction = "零点已更新。"
            wizard.hint = "其他屏幕仍用上次记下的角度。按下完成后就可以转头跳屏。"
            self.wizard = wizard
            return
        }

        if wizard.index == 0 {
            guard tracker.calibrate() else {
                wizard.hint = "还没有头部数据，稍等一下再试。"
                self.wizard = wizard
                return
            }
            wizard.captured = [ScreenPose(displayID: wizard.order[0], yaw: 0, pitch: 0)]
        } else {
            let id = wizard.order[wizard.index]
            wizard.captured.append(ScreenPose(displayID: id, yaw: sample.yaw, pitch: sample.pitch))
        }

        wizard.index += 1
        stillSince = nil
        holdProgress = 0
        if wizard.index >= wizard.order.count {
            commit(wizard.captured, zero: wizard.order[0])
            wizard.finished = true
            wizard.instruction = "各块屏幕都记下了。"
            wizard.hint = "按下完成。之后看向一块屏幕，停大约半秒，光标会跳到那块屏幕的中心。耳机断开后，只需对正前方再定一次零点。"
        }
        self.wizard = wizard
        updateWizardCopy()
    }

    private func commit(_ poses: [ScreenPose], zero: UInt32) {
        let stored = StoredCalibration(zeroDisplayID: zero, poses: poses)
        calibration = stored
        store.save(stored)
        hoppingEnabled = true
        store.hoppingEnabled = true
        matcher.reset(active: nil)
    }

    private func finishWizard() {
        let mode = wizard?.mode
        wizard = nil
        stillSince = nil
        holdProgress = 0
        if mode == .rezero {
            matcher.reset(active: calibration?.zeroDisplayID)
        } else {
            matcher.reset(active: nil)
        }
        windows.close()
        refreshStatus()
    }

    private func considerHop() {
        guard wizard == nil, hoppingEnabled, sample.calibrated, sample.connected, let calibration else { return }
        guard let time = sample.timestamp else { return }
        let poses = calibration.poses.filter { pose in displays.contains { $0.id == pose.displayID } }
        guard let hopID = matcher.feed(
            yaw: sample.yaw,
            pitch: sample.pitch,
            speed: sample.rotationSpeed,
            time: time,
            poses: poses
        ) else { return }
        guard let screen = displays.first(where: { $0.id == hopID }) else { return }
        if Geometry.displayID(at: NSEvent.mouseLocation, screens: displays) == hopID {
            pointerFailed = false
            return
        }
        pointerFailed = !Pointer.jump(to: screen, among: displays)
        if !pointerFailed {
            lastHop = phrases[hopID] ?? "一块屏幕"
        }
    }

    private func updateWizardCopy() {
        guard var wizard, !wizard.finished else { return }
        wizard.instruction = instruction(for: wizard)
        wizard.hint = hint(for: wizard)
        self.wizard = wizard
    }

    private func instruction(for wizard: Wizard) -> String {
        if wizard.mode == .rezero {
            return "看着正前方的屏幕中心，头放稳后按下。这一下只更新零点，其他屏幕仍用上次记下的角度。"
        }
        if displays.count < 2 {
            return "现在只检测到一块屏幕。接上其他屏幕后，关掉这个窗口再打开校准。"
        }
        if wizard.index == 0 {
            return "坐在平时的位置。高亮的如果不是你正前方的屏幕，先在图里点一下它。然后看着它的中心，头放稳，按下按钮。这一下是零点，后面每块屏幕都相对它来记。"
        }
        guard wizard.order.indices.contains(wizard.index) else { return "" }
        let name = phrases[wizard.order[wizard.index]] ?? "下一块屏幕"
        return "看着「\(name)」的中心。停稳大约半秒会自动记下，也可以按按钮。"
    }

    private func hint(for wizard: Wizard) -> String {
        if !sample.connected {
            return sample.note.isEmpty ? "等待 AirPods 连接。" : sample.note
        }
        if sample.timestamp == nil {
            return "正在读取头部动作…"
        }
        if sample.rotationSpeed > HeadTuning.stillSpeed {
            return "头还在动，放稳后再记下。"
        }
        if wizard.mode == .full, wizard.index > 0 {
            let gap = separation
            if gap < HeadTuning.forceSeparation {
                return "这个方向和已经记下的屏幕几乎重合，再转向图里高亮的那块。"
            }
            if gap < HeadTuning.autoSeparation {
                return "转过的角度还比较小。可以再转向这块屏幕，或直接按下按钮记下。"
            }
            return "保持不动，即将记下。"
        }
        return "头已经稳定，可以按下按钮。"
    }

    private func reloadDisplays() {
        let hadWizard = wizard != nil
        displays = DisplayReader.snapshot()
        reconcileCalibration()
        if hadWizard {
            cancelWizard()
            status = "屏幕有变化，请重新校准。"
            return
        }
        refreshStatus()
    }

    private func reloadDisplaysKeepingWizard() {
        displays = DisplayReader.snapshot()
        reconcileCalibration()
    }

    private func reconcileCalibration() {
        guard let calibration else { return }
        if let usable = CalibrationHealth.usable(calibration, screens: displays) {
            if usable != calibration {
                self.calibration = usable
                store.save(usable)
            }
        } else {
            self.calibration = nil
            store.clear()
            matcher.reset(active: nil)
        }
    }

    private func applyLoaded(_ loaded: StoredCalibration) {
        if let usable = CalibrationHealth.usable(loaded, screens: displays) {
            calibration = usable
            if usable != loaded { store.save(usable) }
        } else {
            calibration = nil
            store.clear()
        }
    }

    private func refreshStatus() {
        if wizard != nil { return }
        if pointerFailed && sample.connected {
            status = "没能移动光标。点「允许辅助功能…」，再到系统设置里打开「转头跳屏」。"
            return
        }
        if !sample.note.isEmpty, !sample.connected {
            status = sample.note
            return
        }
        if !sample.connected {
            status = "等待带头部追踪的 AirPods。"
            return
        }
        guard calibration != nil else {
            status = "耳机已连接。先逐块校准屏幕。"
            return
        }
        guard sample.calibrated else {
            status = "耳机已连接。看向正前方的屏幕，然后定零点。"
            return
        }
        guard hoppingEnabled else {
            status = "跳屏已暂停。"
            return
        }
        let missing = CalibrationHealth.uncalibratedIDs(calibration, screens: displays)
        if !missing.isEmpty {
            status = "跳屏开着。还有 \(missing.count) 块屏幕没校准。"
            return
        }
        if let lastHop {
            status = "跳屏开着。上次到\(lastHop)。"
        } else {
            status = "跳屏开着。看向一块屏幕，停大约半秒。"
        }
    }

    private func frame(of id: UInt32) -> CGRect? {
        displays.first { $0.id == id }?.frame
    }
}

private final class CloseProxy: NSObject, NSWindowDelegate {
    var onClose: () -> Void
    init(onClose: @escaping () -> Void) { self.onClose = onClose }
    func windowWillClose(_ notification: Notification) { onClose() }
}

@MainActor
final class CalibrationWindow {
    private var window: NSWindow?
    private var proxy: CloseProxy?

    func show(model: AppModel, on frame: CGRect?) {
        if window == nil {
            let host = NSHostingController(rootView: CalibrationView(model: model))
            let window = NSWindow(contentViewController: host)
            window.title = "校准屏幕"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.setContentSize(NSSize(width: 480, height: 700))
            let proxy = CloseProxy { [weak model] in
                Task { @MainActor in model?.handleWindowClose() }
            }
            window.delegate = proxy
            self.proxy = proxy
            self.window = window
        }
        if let window {
            let size = window.frame.size
            if let frame {
                window.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
            } else {
                window.center()
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }
}
