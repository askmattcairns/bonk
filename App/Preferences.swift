import BonkCore
import Foundation
import ServiceManagement

/// The app's live Settings. Every change is saved straight to the shared
/// preferences domain (which the CLI reads too) and handed to `onChange`, so it
/// takes effect without a restart.
@MainActor
@Observable
final class Preferences {
    var settings: BonkCore.Settings {
        didSet {
            guard settings != oldValue else { return }
            settings.save(to: defaults)
            if settings.launchAtLogin != oldValue.launchAtLogin { LaunchAtLogin.set(settings.launchAtLogin) }
            onChange(oldValue)
        }
    }

    /// Called with the previous Settings after each change.
    @ObservationIgnored var onChange: (BonkCore.Settings) -> Void = { _ in }
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = BonkCore.Settings.sharedPreferences) {
        self.defaults = defaults
        settings = BonkCore.Settings(preferences: defaults)
    }

    /// The data folder for the current Settings (`BONK_DIR` still wins). Every
    /// change is saved before anyone hears of it, so this reads what `settings` holds.
    var folder: DataFolder {
        DataFolder.configured(preferences: defaults)
    }

    /// Launch at login defaults to on: on launch, brings the login item in line
    /// with the setting. A login item the user switched off in System Settings
    /// (status "requires approval") is left alone.
    func applyLaunchAtLogin() {
        switch SMAppService.mainApp.status {
        case .notRegistered, .notFound:
            if settings.launchAtLogin { LaunchAtLogin.set(true) }
        case .requiresApproval:
            break
        case .enabled:
            if !settings.launchAtLogin { LaunchAtLogin.set(false) }
        @unknown default:
            break
        }
    }
}

enum LaunchAtLogin {
    static func set(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Bonk: couldn't \(on ? "enable" : "disable") launch at login: \(error)")
        }
    }
}
