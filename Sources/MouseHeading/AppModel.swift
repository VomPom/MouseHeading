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
    /// 各块都记下了，但还没保存。这一步看着屏幕试跳，准了再写入。
    var verifying: Bool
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
    @Published private(set) var previewID: UInt32?

    private let tracker = HeadTracker()
    private var matcher = HopMatcher()
    private let store: CalibrationStore
    private let windows = CalibrationWindow()
    private let crosshair = CrosshairWindow()
    private let captureSound: NSSound? = NSSound(named: "Tink")
    private var started = false
    private var captureLock = false
    private var offeredSetup = false
    private var stillSince: TimeInterval?
    private var stillYaw: [Double] = []
    private var stillPitch: [Double] = []
    private var crosshairOn: UInt32?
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
        offeredSetup = true
        let zero = Geometry.defaultZeroID(screens: displays, cursor: NSEvent.mouseLocation) ?? displays[0].id
        wizard = Wizard(
            mode: .full,
            order: Geometry.wizardOrder(screens: displays, primary: zero).map(\.id),
            index: 0,
            captured: [],
            finished: false,
            verifying: false,
            instruction: "",
            hint: ""
        )
        previewID = nil
        resetStill()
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
            verifying: false,
            instruction: "",
            hint: ""
        )
        previewID = nil
        resetStill()
        updateWizardCopy()
        windows.show(model: self, on: zero.frame)
    }

    func chooseZero(_ id: UInt32) {
        guard var wizard, wizard.mode == .full, wizard.index == 0, !wizard.finished else { return }
        guard displays.contains(where: { $0.id == id }) else { return }
        wizard.order = Geometry.wizardOrder(screens: displays, primary: id).map(\.id)
        self.wizard = wizard
        updateWizardCopy()
        windows.show(model: self, on: frame(of: id))
    }

    func pickDiagram(_ id: UInt32) {
        if canChooseZero {
            chooseZero(id)
            return
        }
        rewind(to: id)
    }

    func redoPrevious() {
        guard let wizard, wizard.mode == .full, !wizard.finished else { return }
        if wizard.verifying {
            guard let id = wizard.order.last else { return }
            rewind(to: id)
            return
        }
        guard wizard.index > 0 else { return }
        rewind(to: wizard.order[wizard.index - 1])
    }

    func primaryAction() {
        guard let wizard else { return }
        if wizard.verifying {
            if !accessibilityTrusted {
                requestAccessibility()
                updateWizardCopy()
                return
            }
            saveVerified()
            return
        }
        if wizard.finished {
            finishWizard()
        } else {
            captureCurrent()
        }
    }

    func saveVerified() {
        guard let wizard, wizard.verifying, wizard.captured.count == wizard.order.count else { return }
        commit(wizard.captured, zero: wizard.order[0])
        finishWizard()
    }

    func cancelWizard() {
        guard wizard != nil else { return }
        wizard = nil
        previewID = nil
        resetStill()
        hideCrosshair()
        windows.close()
        refreshStatus()
    }

    func handleWindowClose() {
        guard wizard != nil else { return }
        wizard = nil
        previewID = nil
        resetStill()
        hideCrosshair()
        refreshStatus()
    }

    func clearCalibration() {
        calibration = nil
        store.clear()
        matcher.reset(active: nil)
        tracker.clearReference()
        lastHop = nil
        pointerFailed = false
        offeredSetup = false
        refreshStatus()
    }

    var phrases: [UInt32: String] {
        let zero = wizard?.order.first ?? calibration?.zeroDisplayID
        guard let zero else { return [:] }
        return Geometry.phrases(screens: displays, zeroID: zero)
    }

    var wizardTitle: String {
        guard let wizard else { return "校准屏幕" }
        if wizard.verifying { return "看一看准不准" }
        if wizard.finished { return wizard.mode == .rezero ? "零点已更新" : "校准完成" }
        if wizard.mode == .rezero { return "定零点" }
        return "第 \(wizard.index + 1) 块，共 \(wizard.order.count) 块"
    }

    var highlightedDisplay: UInt32? {
        guard let wizard, !wizard.finished else { return nil }
        if wizard.verifying { return previewID }
        guard wizard.order.indices.contains(wizard.index) else { return wizard.order.first }
        return wizard.order[wizard.index]
    }

    var canChooseZero: Bool {
        guard let wizard else { return false }
        return wizard.mode == .full && wizard.index == 0 && !wizard.finished && !wizard.verifying
    }

    var canRedo: Bool {
        guard let wizard, wizard.mode == .full, !wizard.finished else { return false }
        return wizard.verifying || wizard.index > 0
    }

    var showsVerifySave: Bool {
        guard let wizard else { return false }
        return wizard.verifying && !accessibilityTrusted
    }

    var redoIDs: Set<UInt32> {
        guard let wizard, wizard.mode == .full, !wizard.finished, !canChooseZero else { return [] }
        return Set(wizard.captured.map(\.displayID))
    }

    var crosshairTitle: String {
        guard let wizard, wizard.order.indices.contains(wizard.index) else { return "看着中心" }
        return phrases[wizard.order[wizard.index]] ?? "看着中心"
    }

    var showHoldProgress: Bool {
        guard let wizard else { return false }
        return wizard.mode == .full && !wizard.finished && !wizard.verifying
    }

    var primaryTitle: String {
        guard let wizard else { return "记下" }
        if wizard.verifying { return accessibilityTrusted ? "保存校准" : "允许辅助功能…" }
        if wizard.finished { return "完成" }
        if wizard.mode == .rezero || wizard.index == 0 { return "记下正前方" }
        return "记下这块屏幕"
    }

    var primaryEnabled: Bool {
        guard let wizard else { return false }
        if wizard.finished || wizard.verifying { return true }
        if wizard.mode == .full, displays.count < 2 { return false }
        return canCapture
    }

    var angleText: String? {
        guard sample.connected, sample.calibrated else { return nil }
        return "左右 \(AngleFormat.signed(sample.yaw))    上下 \(AngleFormat.signed(sample.pitch))"
    }

    private var canCapture: Bool {
        guard let wizard, !wizard.finished, !wizard.verifying else { return false }
        guard sample.connected, sample.timestamp != nil else { return false }
        let still = sample.rotationSpeed <= HeadTuning.stillSpeed
        if wizard.mode == .rezero {
            return still
        }
        if wizard.index == 0 {
            return CaptureGate.zeroReady(still: still, held: heldDuration, dwell: HeadTuning.dwell)
        }
        return CaptureGate.screenReady(
            still: still,
            separation: separation,
            directionOK: directionAgrees,
            minimumSeparation: HeadTuning.forceSeparation
        )
    }

    private var directionAgrees: Bool {
        guard let wizard,
              wizard.order.indices.contains(wizard.index),
              let screen = displays.first(where: { $0.id == wizard.order[wizard.index] }),
              let zero = displays.first(where: { $0.id == wizard.order[0] }) else { return false }
        return Geometry.directionAgrees(
            yaw: sample.yaw,
            pitch: sample.pitch,
            screen: screen.frame,
            zero: zero.frame
        )
    }

    private var heldDuration: Double {
        guard let stillSince, let time = sample.timestamp else { return 0 }
        return max(0, time - stillSince)
    }

    private var separation: Double {
        guard let wizard else { return .greatestFiniteMagnitude }
        return wizard.captured.map { $0.distance(yaw: sample.yaw, pitch: sample.pitch) }.min()
            ?? .greatestFiniteMagnitude
    }

    private func ingest(_ sample: HeadSample) {
        self.sample = sample
        if wizard?.verifying == true {
            accessibilityTrusted = AXIsProcessTrusted()
        }
        considerAutoCapture()
        considerHop()
        considerFirstCalibration()
        if wizard?.finished != true {
            updatePreview()
            updateWizardCopy()
        }
        refreshStatus()
    }

    private func considerFirstCalibration() {
        guard !offeredSetup, wizard == nil, calibration == nil else { return }
        guard sample.connected, sample.timestamp != nil, displays.count >= 2 else { return }
        beginFullWizard()
    }

    private func considerAutoCapture() {
        guard !captureLock else { return }
        guard let wizard, wizard.mode == .full, !wizard.finished, !wizard.verifying else {
            resetStill()
            return
        }
        guard let time = sample.timestamp else {
            resetStill()
            return
        }
        let still = sample.connected && sample.rotationSpeed <= HeadTuning.stillSpeed
        if wizard.index == 0 {
            guard still else {
                resetStill()
                return
            }
            if stillSince == nil { stillSince = time }
            holdProgress = CaptureGate.progress(held: time - (stillSince ?? time), dwell: HeadTuning.dwell)
            return
        }
        // 只把已经转到这块屏幕这一侧、并且离开已记方向够远的样本拿来平均。
        // 从零点转过去的中间角度不进这段，避免把半路停顿记进去。
        let holdingTarget = CaptureGate.screenReady(
            still: still,
            separation: separation,
            directionOK: directionAgrees,
            minimumSeparation: HeadTuning.autoSeparation
        )
        guard holdingTarget else {
            resetStill()
            return
        }
        if stillSince == nil { stillSince = time }
        stillYaw.append(sample.yaw)
        stillPitch.append(sample.pitch)
        if stillYaw.count > 64 {
            stillYaw.removeFirst(stillYaw.count - 64)
            stillPitch.removeFirst(stillPitch.count - 64)
        }
        let elapsed = time - (stillSince ?? time)
        holdProgress = CaptureGate.progress(held: elapsed, dwell: HeadTuning.dwell)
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
            resetStill()
            playCaptured()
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
            let averaged = PoseAverage.mean(yaw: stillYaw, pitch: stillPitch)
            let id = wizard.order[wizard.index]
            wizard.captured.append(
                ScreenPose(displayID: id, yaw: averaged?.yaw ?? sample.yaw, pitch: averaged?.pitch ?? sample.pitch)
            )
        }

        wizard.index += 1
        if wizard.index >= wizard.order.count {
            wizard.verifying = true
            matcher.reset(active: nil)
            previewID = nil
        }
        self.wizard = wizard
        resetStill()
        playCaptured()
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
        previewID = nil
        resetStill()
        hideCrosshair()
        if mode == .rezero {
            matcher.reset(active: calibration?.zeroDisplayID)
        } else {
            matcher.reset(active: nil)
        }
        windows.close()
        refreshStatus()
    }

    private func considerHop() {
        guard sample.calibrated, sample.connected, let time = sample.timestamp else { return }
        let poses: [ScreenPose]
        if let wizard {
            guard wizard.verifying, accessibilityTrusted else { return }
            poses = wizard.captured
        } else {
            guard hoppingEnabled, let calibration else { return }
            poses = calibration.poses.filter { pose in displays.contains { $0.id == pose.displayID } }
        }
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
        syncCrosshair()
    }

    private func instruction(for wizard: Wizard) -> String {
        if wizard.verifying {
            return "看向每块屏幕，停一下。图上会亮起匹配的屏幕，光标会跳到它的中心。准了就保存。"
        }
        if wizard.mode == .rezero {
            return "看着正前方的屏幕中心，头放稳后按下。这一下只更新零点，其他屏幕仍用上次记下的角度。"
        }
        if displays.count < 2 {
            return "现在只检测到一块屏幕。接上其他屏幕后，关掉这个窗口再打开校准。"
        }
        if wizard.index == 0 {
            return "坐在平时的位置，用头去看屏幕中心，不要只转眼睛。高亮的如果不是正前方那块，先在图里点一下。头放稳，进度满了再按下。这一下是零点，后面每块都相对它来记。"
        }
        guard wizard.order.indices.contains(wizard.index) else { return "" }
        let name = phrases[wizard.order[wizard.index]] ?? "下一块屏幕"
        return "看着「\(name)」中心的准星，用头转过去，不要只转眼睛。方向对了，停稳大约半秒会自动记下，也可以按准星或按钮。记错了按「重记上一块」。"
    }

    private func hint(for wizard: Wizard) -> String {
        if wizard.verifying {
            return verifyHint()
        }
        if !sample.connected {
            return sample.note.isEmpty ? "等待 AirPods 连接。" : sample.note
        }
        if sample.timestamp == nil {
            return "正在读取头部动作…"
        }
        if sample.rotationSpeed > HeadTuning.stillSpeed {
            return "头还在动，放稳后再记下。"
        }
        if wizard.mode == .full, wizard.index == 0 {
            return holdProgress >= 1 ? "头已经稳定，可以按下。" : "保持不动，进度满了再按下。"
        }
        if wizard.mode == .full, wizard.index > 0 {
            let name = phrases[wizard.order[wizard.index]] ?? "这块屏幕"
            if !directionAgrees {
                return "这个方向和「\(name)」对不上。看着那块屏幕中心的准星，用头转过去。"
            }
            let gap = separation
            if gap < HeadTuning.forceSeparation {
                return "这个方向和已经记下的屏幕几乎重合，再转向准星。"
            }
            if gap < HeadTuning.autoSeparation {
                return "可以按准星上的按钮记下，或再多转一点，停稳后会自动记下。"
            }
            return "保持不动，即将记下。"
        }
        return "头已经稳定，可以按下按钮。"
    }

    private func verifyHint() -> String {
        if !sample.connected {
            return sample.note.isEmpty ? "等待 AirPods 连接。" : sample.note
        }
        if !accessibilityTrusted {
            return "先允许辅助功能。不然光标不动，会像是校准偏了。"
        }
        if pointerFailed {
            return "没能移动光标。到系统设置 → 隐私与安全性 → 辅助功能，打开「转头跳屏」。"
        }
        if sample.rotationSpeed > HeadTuning.stillSpeed {
            return "头还在动。停住后，图上会亮起匹配的屏幕。"
        }
        if let previewID, let name = phrases[previewID] {
            return "现在匹配到「\(name)」。"
        }
        return "看着一块屏幕的中心，停住。"
    }

    private func updatePreview() {
        let next: UInt32?
        if let wizard, wizard.verifying {
            next = matcher.aimedID(
                yaw: sample.yaw,
                pitch: sample.pitch,
                speed: sample.rotationSpeed,
                poses: wizard.captured
            )
        } else {
            next = nil
        }
        if next != previewID { previewID = next }
    }

    private func rewind(to id: UInt32) {
        guard var wizard, wizard.mode == .full, !wizard.finished else { return }
        guard let target = wizard.order.firstIndex(of: id) else { return }
        let limit = wizard.verifying ? wizard.order.count : wizard.index
        guard target < limit else { return }
        wizard.verifying = false
        wizard.index = target
        wizard.captured = Array(wizard.captured.prefix(target))
        if target == 0 {
            tracker.clearReference()
        }
        self.wizard = wizard
        matcher.reset(active: nil)
        previewID = nil
        resetStill()
        updateWizardCopy()
    }

    private func resetStill() {
        stillSince = nil
        holdProgress = 0
        stillYaw.removeAll()
        stillPitch.removeAll()
    }

    private func playCaptured() {
        captureSound?.stop()
        captureSound?.currentTime = 0
        captureSound?.play()
    }

    private func syncCrosshair() {
        guard let wizard, wizard.mode == .full, !wizard.finished, !wizard.verifying,
              wizard.index > 0,
              wizard.order.indices.contains(wizard.index),
              let screenFrame = frame(of: wizard.order[wizard.index]) else {
            let wasShowing = crosshairOn != nil
            hideCrosshair()
            if wasShowing { windows.focus() }
            return
        }
        let id = wizard.order[wizard.index]
        crosshair.show(model: self, on: screenFrame, bringForward: crosshairOn != id)
        crosshairOn = id
    }

    private func hideCrosshair() {
        crosshairOn = nil
        crosshair.hide()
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
            window.setContentSize(NSSize(width: 540, height: 760))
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

    func focus() {
        guard let window, window.isVisible else { return }
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }
}

private final class CrosshairPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, !isKeyWindow {
            makeKey()
        }
        super.sendEvent(event)
    }
}

@MainActor
private final class CrosshairWindow {
    private var window: CrosshairPanel?

    func show(model: AppModel, on frame: CGRect, bringForward: Bool) {
        let panel = window ?? makePanel(model: model)
        let size = panel.frame.size
        let origin = NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2)
        if panel.frame.origin != origin {
            panel.setFrameOrigin(origin)
        }
        if bringForward || !panel.isVisible {
            panel.orderFront(nil)
        }
    }

    func hide() {
        window?.orderOut(nil)
    }

    private func makePanel(model: AppModel) -> CrosshairPanel {
        let host = NSHostingController(rootView: CrosshairView(model: model))
        let panel = CrosshairPanel(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 248),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentViewController = host
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovable = false
        host.view.wantsLayer = true
        host.view.layer?.backgroundColor = NSColor.clear.cgColor
        panel.setContentSize(NSSize(width: 200, height: 248))
        window = panel
        return panel
    }
}
