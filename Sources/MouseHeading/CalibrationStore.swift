import Foundation

struct StoredCalibration: Codable, Equatable {
    var zeroDisplayID: UInt32
    var poses: [ScreenPose]
}

enum CalibrationHealth {
    /// 零点那块屏幕还在就保留校准，并丢掉已经拔掉的屏幕。零点屏幕不在了就整份作废。
    static func usable(_ stored: StoredCalibration, screens: [LayoutScreen]) -> StoredCalibration? {
        let ids = Set(screens.map(\.id))
        guard ids.contains(stored.zeroDisplayID) else { return nil }
        let poses = stored.poses.filter { ids.contains($0.displayID) }
        guard poses.contains(where: { $0.displayID == stored.zeroDisplayID }) else { return nil }
        return StoredCalibration(zeroDisplayID: stored.zeroDisplayID, poses: poses)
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
