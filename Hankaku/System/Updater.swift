import Foundation
import Observation
import Sparkle
import os

/// Sparkleによる自動更新。
///
/// 通信するのはappcastの取得とDMGのダウンロードだけで、キー入力の経路とは関係がない。
/// 定期の確認で新しい版が見つかったときは、背後にウインドウを出さずにメニューで知らせる
/// （SparkleのGentle Update Reminders。Dockのないアプリにはこれが勧められている）。
@Observable
final class Updater: NSObject {
    /// 「アップデートを確認…」を押せるか。確認中などはSparkleがfalseにする。
    private(set) var canCheckForUpdates = false
    /// 定期の確認で見つかり、まだ利用者に見せていない版。メニューの先頭で知らせる。
    private(set) var pendingUpdateVersion: String?

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var canCheckObservation: NSKeyValueObservation?

    override init() {
        super.init()
        // Debugビルドでは起動しない。手元のビルドが配布版に置き換えられないようにするため。
        // テストとプレビューもDebugで動くので、これで起動しなくなる。
        #if DEBUG
            Log.app.info("Debugビルドなので、Sparkleを起動しない")
        #else
            let controller = SPUStandardUpdaterController(
                startingUpdater: true,
                updaterDelegate: nil,
                userDriverDelegate: self
            )
            self.controller = controller
            let updater = controller.updater
            let options: NSKeyValueObservingOptions = [.initial, .new]
            canCheckObservation = updater.observe(\.canCheckForUpdates, options: options) { [weak self] observed, _ in
                MainActor.assumeIsolated {
                    self?.canCheckForUpdates = observed.canCheckForUpdates
                }
            }
        #endif
    }

    /// Sparkleが動いているか。Debugビルドではfalse。
    var isActive: Bool {
        controller != nil
    }

    /// 自動で更新を確認するか。値の実体はSparkleが持つ（UserDefaultsのSU*キー）。
    var automaticallyChecksForUpdates: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }
}

extension Updater: SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool {
        true
    }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        // 起動直後など、すぐ目に入るときはSparkleに任せる。それ以外はメニューで知らせる。
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        // Sparkleが自分で見せる更新（利用者が自分で確認したときを含む）には印を出さない。
        guard !handleShowingUpdate else { return }
        pendingUpdateVersion = update.displayVersionString
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        pendingUpdateVersion = nil
    }

    func standardUserDriverWillFinishUpdateSession() {
        pendingUpdateVersion = nil
    }
}
