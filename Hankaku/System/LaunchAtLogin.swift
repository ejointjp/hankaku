import Foundation
import ServiceManagement
import os

/// ログイン時に起動するかどうか。登録の実体はSMAppServiceが持つ。
enum LaunchAtLogin {
    /// 登録し直しを待っているか（`LoginItemRepair`の記録）。
    private static let repairPendingKey = "launchAtLoginRepairPending"

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    /// 起動時に呼ぶ。別の場所のコピーを起動したことで書き換わった登録先を、
    /// アプリケーションフォルダのこのアプリに戻す（判定は`LoginItemRepair`）。
    static func repairIfNeeded() {
        let defaults = UserDefaults.standard
        let decision = LoginItemRepair.decide(
            isEnabled: isEnabled,
            isInApplicationsFolder: InstallLocation.isInApplicationsFolder(
                bundleURL: Bundle.main.bundleURL,
                homeDirectory: FileManager.default.homeDirectoryForCurrentUser
            ),
            isPending: defaults.bool(forKey: repairPendingKey)
        )
        defaults.set(decision.isPending, forKey: repairPendingKey)
        guard decision.reregister else { return }
        do {
            try SMAppService.mainApp.unregister()
            try SMAppService.mainApp.register()
            Log.app.info("ログイン時の起動を登録し直した")
        } catch {
            Log.app.error("ログイン時の起動を登録し直せない: \(String(describing: error), privacy: .public)")
        }
    }
}
