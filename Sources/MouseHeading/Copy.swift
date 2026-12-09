import Foundation

/// 界面文案。菜单里可以指定语言；选跟随系统时，按系统语言在简体中文、繁体中文和英文之间选择，没有对应语言时用英文。
enum Copy {
    enum Language: Equatable {
        case simplified
        case traditional
        case english
    }

    enum Preference: String, CaseIterable, Equatable, Hashable {
        case system
        case simplified
        case traditional
        case english

        /// 语言名用这种语言自己的文字，界面语言不对时也能认出来。跟随系统则用当前界面语言。
        var title: String {
            switch self {
            case .system: return Copy.followSystem()
            case .simplified: return "简体中文"
            case .traditional: return "繁體中文"
            case .english: return "English"
            }
        }
    }

    private(set) static var preference: Preference = .system

    static func setPreference(_ preference: Preference) {
        self.preference = preference
    }

    static var resolved: Language {
        switch preference {
        case .system: return resolve(Locale.preferredLanguages)
        case .simplified: return .simplified
        case .traditional: return .traditional
        case .english: return .english
        }
    }

    static func resolve(_ preferred: [String]) -> Language {
        for raw in preferred {
            let id = raw.replacingOccurrences(of: "_", with: "-").lowercased()
            if id.hasPrefix("zh-hant") || id.hasPrefix("zh-tw") || id.hasPrefix("zh-hk") || id.hasPrefix("zh-mo") {
                return .traditional
            }
            if id.hasPrefix("zh") { return .simplified }
            if id.hasPrefix("en") { return .english }
        }
        return .english
    }

    static func appName(language: Language? = nil) -> String {
        pick(language, "转头跳屏", "轉頭跳屏", "MouseHeading")
    }

    static func calibrateWindow(language: Language? = nil) -> String {
        pick(language, "校准屏幕", "校準螢幕", "Calibrate displays")
    }

    static func hoppingToggle(language: Language? = nil) -> String {
        pick(language, "转头时跳转光标", "轉頭時跳轉游標", "Move the pointer when you turn")
    }

    static func calibrateDisplays(language: Language? = nil) -> String {
        pick(language, "校准各块屏幕…", "校準各塊螢幕…", "Calibrate displays…")
    }

    static func setFrontZero(language: Language? = nil) -> String {
        pick(language, "对正前方定零点", "對正前方定零點", "Set zero on the front display")
    }

    static func clearCalibration(language: Language? = nil) -> String {
        pick(language, "清除校准", "清除校準", "Clear calibration")
    }

    static func clearCalibrationTitle(language: Language? = nil) -> String {
        pick(language, "清除校准？", "清除校準？", "Clear calibration?")
    }

    static func clearCalibrationMessage(language: Language? = nil) -> String {
        pick(
            language,
            "各块屏幕的角度都会删掉，下次要重新逐块校准。",
            "各塊螢幕的角度都會刪掉，下次要重新逐塊校準。",
            "This deletes the angle saved for every display. You will calibrate them again."
        )
    }

    static func clear(language: Language? = nil) -> String {
        pick(language, "清除", "清除", "Clear")
    }

    static func cancel(language: Language? = nil) -> String {
        pick(language, "取消", "取消", "Cancel")
    }

    static func allowAccessibility(language: Language? = nil) -> String {
        pick(language, "允许辅助功能…", "允許輔助使用…", "Allow Accessibility…")
    }

    static func quit(language: Language? = nil) -> String {
        pick(language, "退出", "結束", "Quit")
    }

    static func language(language: Language? = nil) -> String {
        pick(language, "语言", "語言", "Language")
    }

    static func followSystem(language: Language? = nil) -> String {
        pick(language, "跟随系统", "跟隨系統", "Follow System")
    }

    static func waitingForHeadphones(language: Language? = nil) -> String {
        pick(language, "正在等待耳机", "正在等待耳機", "Waiting for headphones")
    }

    static func noDisplays(language: Language? = nil) -> String {
        pick(language, "没有检测到屏幕。", "沒有偵測到螢幕。", "No displays found.")
    }

    static func connectHeadphonesFirst(language: Language? = nil) -> String {
        pick(language, "先连上带头部追踪的耳机。", "先連上支援頭部追蹤的耳機。", "Connect headphones that support head tracking.")
    }

    static func displaysChanged(language: Language? = nil) -> String {
        pick(language, "屏幕有变化，请重新校准。", "螢幕有變化，請重新校準。", "Displays changed. Calibrate again.")
    }

    static func pointerFailedMenu(language: Language? = nil) -> String {
        let language = language ?? resolved
        let allow = allowAccessibility(language: language)
        let app = appName(language: language)
        switch language {
        case .simplified:
            return "没能移动光标。点「\(allow)」，再到系统设置里打开「\(app)」。"
        case .traditional:
            return "沒能移動游標。點「\(allow)」，再到系統設定裡打開「\(app)」。"
        case .english:
            return "The pointer did not move. Choose “\(allow)”, then turn on \(app) in System Settings."
        }
    }

    static func waitingForTrackingHeadphones(language: Language? = nil) -> String {
        pick(language, "等待带头部追踪的 AirPods。", "等待支援頭部追蹤的 AirPods。", "Waiting for AirPods that support head tracking.")
    }

    static func connectedCalibrate(language: Language? = nil) -> String {
        pick(language, "耳机已连接。先逐块校准屏幕。", "耳機已連線。先逐塊校準螢幕。", "Headphones connected. Calibrate each display.")
    }

    static func connectedSetZero(language: Language? = nil) -> String {
        pick(
            language,
            "耳机已连接。看向正前方的屏幕，然后定零点。",
            "耳機已連線。看向正前方的螢幕，然後定零點。",
            "Headphones connected. Look at the front display, then set zero."
        )
    }

    static func hoppingPaused(language: Language? = nil) -> String {
        pick(language, "跳屏已暂停。", "跳屏已暫停。", "Hopping is paused.")
    }

    static func hoppingMissing(_ count: Int, language: Language? = nil) -> String {
        let language = language ?? resolved
        switch language {
        case .simplified:
            return "跳屏开着。还有 \(count) 块屏幕没校准。"
        case .traditional:
            return "跳屏開著。還有 \(count) 塊螢幕沒校準。"
        case .english:
            if count == 1 { return "Hopping is on. 1 display is not calibrated yet." }
            return "Hopping is on. \(count) displays are not calibrated yet."
        }
    }

    static func hoppingLast(_ name: String, language: Language? = nil) -> String {
        let language = language ?? resolved
        switch language {
        case .simplified: return "跳屏开着。上次到\(name)。"
        case .traditional: return "跳屏開著。上次到\(name)。"
        case .english: return "Hopping is on. Last move: \(name)."
        }
    }

    static func hoppingReady(language: Language? = nil) -> String {
        pick(
            language,
            "跳屏开着。看向一块屏幕，停大约半秒。",
            "跳屏開著。看向一塊螢幕，停大約半秒。",
            "Hopping is on. Look at a display and hold still for about half a second."
        )
    }

    static func hoppingHandsBusy(language: Language? = nil) -> String {
        pick(
            language,
            "跳屏开着。正在使用键盘或鼠标，先不跳。",
            "跳屏開著。正在使用鍵盤或滑鼠，先不跳。",
            "Hopping is on. The keyboard or mouse is in use, so the pointer stays."
        )
    }

    static func yaw(_ value: String, language: Language? = nil) -> String {
        pick(language, "左右 \(value)", "左右 \(value)", "Left/right \(value)")
    }

    static func pitch(_ value: String, language: Language? = nil) -> String {
        pick(language, "上下 \(value)", "上下 \(value)", "Up/down \(value)")
    }

    static func yawPitch(_ yaw: String, _ pitch: String, language: Language? = nil) -> String {
        let language = language ?? resolved
        return "\(self.yaw(yaw, language: language))    \(self.pitch(pitch, language: language))"
    }

    static func headphonesConnected(language: Language? = nil) -> String {
        pick(language, "已连上耳机", "已連上耳機", "Headphones connected")
    }

    static func noHeadData(language: Language? = nil) -> String {
        pick(language, "没有头部数据", "沒有頭部資料", "No head data")
    }

    static func waiting(language: Language? = nil) -> String {
        pick(language, "等待", "等待", "Waiting")
    }

    static func steady(language: Language? = nil) -> String {
        pick(language, "稳定", "穩定", "Steady")
    }

    static func turning(language: Language? = nil) -> String {
        pick(language, "转动中", "轉動中", "Turning")
    }

    static func checkCalibration(language: Language? = nil) -> String {
        pick(language, "看一看准不准", "看一看準不準", "Check the calibration")
    }

    static func zeroUpdated(language: Language? = nil) -> String {
        pick(language, "零点已更新", "零點已更新", "Zero updated")
    }

    static func calibrationComplete(language: Language? = nil) -> String {
        pick(language, "校准完成", "校準完成", "Calibration complete")
    }

    static func setZero(language: Language? = nil) -> String {
        pick(language, "定零点", "定零點", "Set zero")
    }

    static func step(_ index: Int, of count: Int, language: Language? = nil) -> String {
        let language = language ?? resolved
        switch language {
        case .simplified: return "第 \(index) 块，共 \(count) 块"
        case .traditional: return "第 \(index) 塊，共 \(count) 塊"
        case .english: return "Display \(index) of \(count)"
        }
    }

    static func lookAtCenter(language: Language? = nil) -> String {
        pick(language, "看着中心", "看著中心", "Look at the center")
    }

    static func record(language: Language? = nil) -> String {
        pick(language, "记下", "記下", "Save")
    }

    static func saveCalibration(language: Language? = nil) -> String {
        pick(language, "保存校准", "儲存校準", "Save calibration")
    }

    static func done(language: Language? = nil) -> String {
        pick(language, "完成", "完成", "Done")
    }

    static func recordFront(language: Language? = nil) -> String {
        pick(language, "记下正前方", "記下正前方", "Save the front display")
    }

    static func recordThisDisplay(language: Language? = nil) -> String {
        pick(language, "记下这块屏幕", "記下這塊螢幕", "Save this display")
    }

    static func redoPrevious(language: Language? = nil) -> String {
        pick(language, "重记上一块", "重記上一塊", "Redo previous")
    }

    static func holdProgress(language: Language? = nil) -> String {
        pick(language, "停稳进度", "停穩進度", "Hold still")
    }

    static func screenWord(language: Language? = nil) -> String {
        pick(language, "屏幕", "螢幕", "Display")
    }

    static func someScreen(language: Language? = nil) -> String {
        pick(language, "一块屏幕", "一塊螢幕", "a display")
    }

    static func nextScreen(language: Language? = nil) -> String {
        pick(language, "下一块屏幕", "下一塊螢幕", "the next display")
    }

    static func thisScreen(language: Language? = nil) -> String {
        pick(language, "这块屏幕", "這塊螢幕", "this display")
    }

    static func screen(_ place: ScreenPlace, displayName: String? = nil, language: Language? = nil) -> String {
        let language = language ?? resolved
        let base: String
        switch place {
        case .front:
            base = pick(language, "正前方的屏幕", "正前方的螢幕", "Front display")
        case .left:
            base = pick(language, "左边的屏幕", "左邊的螢幕", "Display on the left")
        case .right:
            base = pick(language, "右边的屏幕", "右邊的螢幕", "Display on the right")
        case .above:
            base = pick(language, "上面的屏幕", "上面的螢幕", "Display above")
        case .below:
            base = pick(language, "下面的屏幕", "下面的螢幕", "Display below")
        case .aboveLeft:
            base = pick(language, "左上方的屏幕", "左上方的螢幕", "Display above on the left")
        case .aboveRight:
            base = pick(language, "右上方的屏幕", "右上方的螢幕", "Display above on the right")
        case .belowLeft:
            base = pick(language, "左下方的屏幕", "左下方的螢幕", "Display below on the left")
        case .belowRight:
            base = pick(language, "右下方的屏幕", "右下方的螢幕", "Display below on the right")
        case .beside:
            base = pick(language, "旁边的屏幕", "旁邊的螢幕", "Nearby display")
        }
        guard let displayName, !displayName.isEmpty else { return base }
        if language == .english { return "\(base) (\(displayName))" }
        return "\(base)（\(displayName)）"
    }

    static func setAsFront(_ title: String, language: Language? = nil) -> String {
        let language = language ?? resolved
        switch language {
        case .simplified: return "把\(title)设为正前方"
        case .traditional: return "把\(title)設為正前方"
        case .english: return "Set \(title) as the front display"
        }
    }

    static func redoDisplay(_ title: String, language: Language? = nil) -> String {
        let language = language ?? resolved
        switch language {
        case .simplified: return "重记\(title)"
        case .traditional: return "重記\(title)"
        case .english: return "Recalibrate \(title)"
        }
    }

    static func noHeadDataYet(language: Language? = nil) -> String {
        pick(language, "还没有头部数据，稍等一下再试。", "還沒有頭部資料，稍等一下再試。", "No head data yet. Wait a moment and try again.")
    }

    static func zeroUpdatedDetail(language: Language? = nil) -> String {
        pick(
            language,
            "其他屏幕仍用上次记下的角度。按下完成后就可以转头跳屏。",
            "其他螢幕仍用上次記下的角度。按下完成後就可以轉頭跳屏。",
            "The other displays keep their saved angles. Press Done, then turn your head to hop."
        )
    }

    static func onlyOneDisplay(language: Language? = nil) -> String {
        pick(
            language,
            "现在只检测到一块屏幕。接上其他屏幕后，关掉这个窗口再打开校准。",
            "現在只偵測到一塊螢幕。接上其他螢幕後，關掉這個視窗再打開校準。",
            "Only one display is connected. Connect the others, close this window, and calibrate again."
        )
    }

    static func zeroInstruction(language: Language? = nil) -> String {
        pick(
            language,
            "坐在平时的位置，用头去看屏幕中心，不要只转眼睛。高亮的如果不是正前方那块，先在图里点一下。头放稳，进度满了再按下。这一下是零点，后面每块都相对它来记。",
            "坐在平時的位置，用頭去看螢幕中心，不要只轉眼睛。如果醒目的不是正前方那塊，先在圖裡點一下。頭放穩，進度滿了再按下。這一下是零點，後面每塊都相對它來記。",
            "Sit where you usually sit and turn your head to the center of the display. Don't just move your eyes. If the highlighted display is not the one in front of you, click it in the diagram. Hold still until the progress finishes, then press the button. This sets zero. Every other display is measured from it."
        )
    }

    static func crosshairInstruction(_ name: String, language: Language? = nil) -> String {
        let language = language ?? resolved
        let redo = redoPrevious(language: language)
        switch language {
        case .simplified:
            return "看着「\(name)」中心的准星，用头转过去，不要只转眼睛。方向对了，停稳大约半秒会自动记下，也可以按准星或按钮。记错了按「\(redo)」。"
        case .traditional:
            return "看著「\(name)」中心的準星，用頭轉過去，不要只轉眼睛。方向對了，停穩大約半秒會自動記下，也可以按準星或按鈕。記錯了按「\(redo)」。"
        case .english:
            return "Look at the crosshair in the center of “\(name)”. Turn your head, not just your eyes. When the direction matches, holding still for about half a second saves it. You can also press the crosshair or the button. If it is wrong, press “\(redo)”."
        }
    }

    static func rezeroInstruction(language: Language? = nil) -> String {
        pick(
            language,
            "看着正前方的屏幕中心，头放稳后按下。这一下只更新零点，其他屏幕仍用上次记下的角度。",
            "看著正前方的螢幕中心，頭放穩後按下。這一下只更新零點，其他螢幕仍用上次記下的角度。",
            "Look at the center of the front display and hold still, then press the button. This only updates zero. The other displays keep their saved angles."
        )
    }

    static func verifyInstruction(language: Language? = nil) -> String {
        pick(
            language,
            "看向每块屏幕，停一下。图上会亮起匹配的屏幕，光标会跳到它的中心。准了就保存。",
            "看向每塊螢幕，停一下。圖上會亮起符合的螢幕，游標會跳到它的中心。準了就儲存。",
            "Look at each display and hold still. The diagram highlights the match, and the pointer jumps to its center. Save when it looks right."
        )
    }

    static func waitingForAirPods(language: Language? = nil) -> String {
        pick(language, "等待 AirPods 连接。", "等待 AirPods 連線。", "Waiting for AirPods.")
    }

    static func readingHead(language: Language? = nil) -> String {
        pick(language, "正在读取头部动作…", "正在讀取頭部動作…", "Reading head motion…")
    }

    static func headStillMoving(language: Language? = nil) -> String {
        pick(language, "头还在动，放稳后再记下。", "頭還在動，放穩後再記下。", "Your head is still moving. Hold still, then save.")
    }

    static func zeroHold(language: Language? = nil) -> String {
        pick(language, "保持不动，进度满了再按下。", "保持不動，進度滿了再按下。", "Hold still. Press the button when the progress finishes.")
    }

    static func zeroReadyToSave(language: Language? = nil) -> String {
        pick(language, "头已经稳定，可以按下。", "頭已經穩定，可以按下。", "Your head is steady. You can press the button.")
    }

    static func directionMismatch(_ name: String, language: Language? = nil) -> String {
        let language = language ?? resolved
        switch language {
        case .simplified:
            return "这个方向和「\(name)」对不上。看着那块屏幕中心的准星，用头转过去。"
        case .traditional:
            return "這個方向和「\(name)」對不上。看著那塊螢幕中心的準星，用頭轉過去。"
        case .english:
            return "This direction does not match “\(name)”. Look at the crosshair in the center of that display and turn your head there."
        }
    }

    static func tooClose(language: Language? = nil) -> String {
        pick(
            language,
            "这个方向和已经记下的屏幕几乎重合，再转向准星。",
            "這個方向和已經記下的螢幕幾乎重疊，再轉向準星。",
            "This direction is almost the same as a display you already saved. Turn toward the crosshair."
        )
    }

    static func pressOrTurnMore(language: Language? = nil) -> String {
        pick(
            language,
            "可以按准星上的按钮记下，或再多转一点，停稳后会自动记下。",
            "可以按準星上的按鈕記下，或再多轉一點，停穩後會自動記下。",
            "Press the button on the crosshair to save, or turn a little farther and hold still to save automatically."
        )
    }

    static func aboutToSave(language: Language? = nil) -> String {
        pick(language, "保持不动，即将记下。", "保持不動，即將記下。", "Hold still. Saving in a moment.")
    }

    static func headSteadyPress(language: Language? = nil) -> String {
        pick(language, "头已经稳定，可以按下按钮。", "頭已經穩定，可以按下按鈕。", "Your head is steady. You can press the button.")
    }

    static func allowAccessibilityFirst(language: Language? = nil) -> String {
        pick(
            language,
            "先允许辅助功能。不然光标不动，会像是校准偏了。",
            "先允許輔助使用。不然游標不動，會像是校準偏了。",
            "Allow Accessibility first. Otherwise the pointer stays put, and the calibration looks wrong."
        )
    }

    static func pointerFailedSettings(language: Language? = nil) -> String {
        let language = language ?? resolved
        let app = appName(language: language)
        switch language {
        case .simplified:
            return "没能移动光标。到系统设置 → 隐私与安全性 → 辅助功能，打开「\(app)」。"
        case .traditional:
            return "沒能移動游標。到系統設定 → 隱私權與安全性 → 輔助使用，打開「\(app)」。"
        case .english:
            return "The pointer did not move. In System Settings → Privacy & Security → Accessibility, turn on \(app)."
        }
    }

    static func stillThenHighlight(language: Language? = nil) -> String {
        pick(
            language,
            "头还在动。停住后，图上会亮起匹配的屏幕。",
            "頭還在動。停住後，圖上會亮起符合的螢幕。",
            "Your head is still moving. When you hold still, the diagram highlights the matching display."
        )
    }

    static func matched(_ name: String, language: Language? = nil) -> String {
        let language = language ?? resolved
        switch language {
        case .simplified: return "现在匹配到「\(name)」。"
        case .traditional: return "現在符合「\(name)」。"
        case .english: return "Matched “\(name)”."
        }
    }

    static func lookAtADisplay(language: Language? = nil) -> String {
        pick(language, "看着一块屏幕的中心，停住。", "看著一塊螢幕的中心，停住。", "Look at the center of a display and hold still.")
    }

    static func headphonesLackTracking(language: Language? = nil) -> String {
        pick(
            language,
            "连上的耳机没有头部追踪。需要 AirPods Pro、AirPods Max，或其他支持头部追踪的耳机。",
            "連上的耳機沒有頭部追蹤。需要 AirPods Pro、AirPods Max，或其他支援頭部追蹤的耳機。",
            "These headphones do not track head motion. Use AirPods Pro, AirPods Max, or another pair that supports head tracking."
        )
    }

    static func headphonesDisconnected(language: Language? = nil) -> String {
        pick(
            language,
            "耳机已断开。戴上后会按原来的零点继续。",
            "耳機已斷線。戴上後會按原來的零點繼續。",
            "Headphones disconnected. They keep the previous zero when you put them back on."
        )
    }

    static func motionDenied(language: Language? = nil) -> String {
        let language = language ?? resolved
        let app = appName(language: language)
        switch language {
        case .simplified:
            return "运动与健身权限已关闭。到系统设置 → 隐私与安全性 → 运动与健身里打开「\(app)」。"
        case .traditional:
            return "動作與健身權限已關閉。到系統設定 → 隱私權與安全性 → 動作與健身裡打開「\(app)」。"
        case .english:
            return "Motion & Fitness is turned off. In System Settings → Privacy & Security → Motion & Fitness, turn on \(app)."
        }
    }

    private static func pick(_ language: Language?, _ simplified: String, _ traditional: String, _ english: String) -> String {
        switch language ?? resolved {
        case .simplified: return simplified
        case .traditional: return traditional
        case .english: return english
        }
    }
}
