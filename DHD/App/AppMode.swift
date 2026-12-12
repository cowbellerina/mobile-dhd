import Foundation

/// What this phone is for now: the DHD (with the Cartouche) or the Stargate. Kept across launches, since a phone
/// usually keeps one role for a whole session.
enum AppMode: String {
    case dhd, stargate

    /// `UserDefaults` key, used with `@AppStorage`.
    static let storageKey = "appMode"

    /// UI tests start the app in a given mode with `DHD_MODE` (`dhd` or `stargate`).
    static func applyLaunchOverride(environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard let raw = environment["DHD_MODE"], AppMode(rawValue: raw) != nil else { return }
        UserDefaults.standard.set(raw, forKey: storageKey)
    }
}
