import Foundation

enum PlaybackMode: Equatable, Codable, Hashable {
    case sequential
    case loopAll
    case loopOne
    case repeatTrackN(Int)

    var displayName: String {
        switch self {
        case .sequential:
            return "顺序播放"
        case .loopAll:
            return "列表循环"
        case .loopOne:
            return "单曲循环"
        case .repeatTrackN(let count):
            return "单曲连播 \(count) 遍"
        }
    }

    var shortLabel: String {
        switch self {
        case .sequential:
            return "顺序"
        case .loopAll:
            return "列表循环"
        case .loopOne:
            return "单曲循环"
        case .repeatTrackN(let count):
            return "连播\(count)遍"
        }
    }

    var systemImage: String {
        switch self {
        case .sequential:
            return "arrow.right"
        case .loopAll:
            return "repeat"
        case .loopOne:
            return "repeat.1"
        case .repeatTrackN:
            return "repeat.circle.fill"
        }
    }

    static let allPresets: [PlaybackMode] = [
        .loopAll,
        .sequential,
        .loopOne,
        .repeatTrackN(2),
        .repeatTrackN(3),
        .repeatTrackN(5)
    ]

    func nextPreset() -> PlaybackMode {
        guard let idx = Self.allPresets.firstIndex(of: self) else {
            return .loopAll
        }
        let nextIdx = (idx + 1) % Self.allPresets.count
        return Self.allPresets[nextIdx]
    }
}

enum SleepTimerOption: Equatable, Hashable, Identifiable {
    case off
    case minutes(Int)
    case endOfTrack
    case endOfQueue

    var id: String {
        switch self {
        case .off: return "off"
        case .minutes(let m): return "min_\(m)"
        case .endOfTrack: return "endOfTrack"
        case .endOfQueue: return "endOfQueue"
        }
    }

    var displayName: String {
        switch self {
        case .off: return "关闭定时"
        case .minutes(let m): return "\(m) 分钟后停止"
        case .endOfTrack: return "播完当前曲目"
        case .endOfQueue: return "播完当前列表"
        }
    }

    static let allOptions: [SleepTimerOption] = [
        .off,
        .minutes(10),
        .minutes(15),
        .minutes(30),
        .minutes(45),
        .minutes(60),
        .endOfTrack,
        .endOfQueue
    ]
}

enum AppPreferences {
    static let copyToLocalKey = "pref_copy_icloud_audio_locally"
    static let defaultSpeedKey = "pref_default_playback_speed"
    static let dailyGoalMinutesKey = "pref_daily_goal_minutes"

    static var copyToLocalOnImport: Bool {
        get { UserDefaults.standard.bool(forKey: copyToLocalKey) }
        set { UserDefaults.standard.set(newValue, forKey: copyToLocalKey) }
    }

    static var defaultSpeed: Float {
        get {
            let val = UserDefaults.standard.double(forKey: defaultSpeedKey)
            return val > 0 ? Float(val) : 1.0
        }
        set { UserDefaults.standard.set(Double(newValue), forKey: defaultSpeedKey) }
    }

    static var dailyGoalMinutes: Int {
        get {
            let val = UserDefaults.standard.integer(forKey: dailyGoalMinutesKey)
            return val > 0 ? val : 30
        }
        set { UserDefaults.standard.set(newValue, forKey: dailyGoalMinutesKey) }
    }
}
