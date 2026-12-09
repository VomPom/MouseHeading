import Foundation

struct StoredCalibration: Codable, Equatable {
    var zeroDisplayID: UInt32
    var poses: [ScreenPose]
}

enum CalibrationHealth {
    /// 把还接着的屏幕对上已保存的角度。编号变了就按序列号，或按名字和尺寸认。认不出的先留着，不删。
    static func rebind(_ stored: StoredCalibration, screens: [LayoutScreen]) -> StoredCalibration {
        guard let zeroIndex = stored.poses.firstIndex(where: { $0.displayID == stored.zeroDisplayID }) else {
            return stored
        }
        var poses = stored.poses
        var claimed = Set<UInt32>()

        for index in poses.indices {
            guard let screen = screens.first(where: { $0.id == poses[index].displayID }) else { continue }
            poses[index] = poses[index].adopting(screen)
            claimed.insert(screen.id)
        }

        func takeUnique(matching: (ScreenPose, LayoutScreen) -> Bool) {
            let pending = poses.indices.filter { !claimed.contains(poses[$0].displayID) }
            for index in pending {
                let matches = screens.filter { !claimed.contains($0.id) && matching(poses[index], $0) }
                guard matches.count == 1, let screen = matches.first else { continue }
                poses[index] = poses[index].adopting(screen)
                claimed.insert(screen.id)
            }
        }

        takeUnique { $0.matchesSerial($1) }
        takeUnique { $0.matchesNameAndSize($1) }

        return StoredCalibration(zeroDisplayID: poses[zeroIndex].displayID, poses: poses)
    }

    /// 当前接上、而且正前方那块还在时，可以拿来跳屏的那一份。拔掉的屏幕不在这里，但也不会从存档里删掉。
    static func usable(_ stored: StoredCalibration, screens: [LayoutScreen]) -> StoredCalibration? {
        let rebound = rebind(stored, screens: screens)
        let ids = Set(screens.map(\.id))
        guard ids.contains(rebound.zeroDisplayID) else { return nil }
        let poses = rebound.poses.filter { ids.contains($0.displayID) }
        guard poses.contains(where: { $0.displayID == rebound.zeroDisplayID }) else { return nil }
        return StoredCalibration(zeroDisplayID: rebound.zeroDisplayID, poses: poses)
    }

    static func uncalibratedIDs(_ stored: StoredCalibration?, screens: [LayoutScreen]) -> [UInt32] {
        let known = Set(stored?.poses.map(\.displayID) ?? [])
        return screens.map(\.id).filter { !known.contains($0) }
    }
}

final class CalibrationStore {
    private let defaults: UserDefaults
    private let calibrationKey = "mouseheading.calibration.v1"
    private let hoppingKey = "mouseheading.hoppingEnabled"
    private let languageKey = "mouseheading.language"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> StoredCalibration? {
        guard let data = defaults.data(forKey: calibrationKey) else { return nil }
        return try? JSONDecoder().decode(StoredCalibration.self, from: data)
    }

    func save(_ value: StoredCalibration) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: calibrationKey)
    }

    func clear() {
        defaults.removeObject(forKey: calibrationKey)
    }

    var hoppingEnabled: Bool {
        get { (defaults.object(forKey: hoppingKey) as? Bool) ?? true }
        set { defaults.set(newValue, forKey: hoppingKey) }
    }

    var languagePreference: Copy.Preference {
        get {
            guard let raw = defaults.string(forKey: languageKey),
                  let preference = Copy.Preference(rawValue: raw) else { return .system }
            return preference
        }
        set { defaults.set(newValue.rawValue, forKey: languageKey) }
    }
}
