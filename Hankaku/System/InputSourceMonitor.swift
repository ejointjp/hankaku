import Carbon
import Foundation
import os

/// 現在の入力ソースを見張る。
///
/// イベントタップのコールバックの中でTISを問い合わせないように、値をここで持っておく。
/// 変更は分散通知で受け取る（Phase 0のG2で、英数・かなキーでの切り替えでも届くことを確認済み）。
///
/// 通知はIDが変わらなくても、修飾キーの押し離し・クリック・アプリの切り替えのたびに届く。
/// `onChange`はIDが変わったときだけ呼ぶ（`InputSourceChangeDetector`）。
final class InputSourceMonitor: NSObject {
    private(set) var current: InputSourceKind = .other
    /// 日本語入力の設定。変えるにはシステム設定の操作（クリックやアプリの切り替え）が要り、
    /// そのときにも通知が届くので、通知のたびに読み直せば追従できる
    private(set) var settings = JapaneseInputSettings()
    /// 入力ソースのIDが変わったときに呼ぶ。入力ソースを切り替えると未確定文字は確定する。
    var onChange: (() -> Void)?
    private var detector = InputSourceChangeDetector()

    override init() {
        super.init()
        refresh()
        // NSApplicationのアプリは、非アクティブな間は分散通知の配送を止める
        // （NSDistributedNotificationCenter.hの`suspended`の説明）。メニューバー常駐の
        // このアプリはほぼ常に非アクティブなので、既定（Coalesce）では通知が届かない。
        // Phase 0のG2はAppKitを使わないCLIで確かめたので、この保留は起きていなかった。
        //
        // アプリと同じ寿命なので、オブザーバは外さない。macOS 10.11以降の通知センターは
        // 解放済みのオブザーバに通知を送らない。
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(selectedInputSourceChanged(_:)),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    /// 分散通知はメインスレッドに届く（NSDistributedNotificationCenter.hの説明）。
    @objc nonisolated private func selectedInputSourceChanged(_ notification: Notification) {
        MainActor.assumeIsolated {
            refresh()
        }
    }

    private func refresh() {
        settings = Self.readSettings()
        guard let identity = Self.readIdentity() else {
            // 取れないときは対象外として素通しする。IDが変わったかは分からないので、
            // 変換状態には触らない。
            current = .other
            return
        }
        // IDが変わっていなければ分類も同じ。取得に失敗したあとで戻すために毎回入れる。
        current = InputSourceKind.classify(sourceID: identity.sourceID, modeID: identity.modeID)
        guard detector.update(identity) else {
            Log.inputSource.debug("入力ソースの通知（IDの変化なし）")
            return
        }
        let sourceID = identity.sourceID ?? "nil"
        let modeID = identity.modeID ?? "nil"
        Log.inputSource.debug("入力ソース: \(sourceID, privacy: .public) / \(modeID, privacy: .public)")
        onChange?()
    }

    private static func readSettings() -> JapaneseInputSettings {
        let domain = "com.apple.inputmethod.Kotoeri" as CFString
        CFPreferencesAppSynchronize(domain)
        return JapaneseInputSettings { CFPreferencesCopyAppValue($0 as CFString, domain) }
    }

    private static func readIdentity() -> InputSourceIdentity? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else {
            Log.inputSource.error("現在の入力ソースを取得できない。対象外として扱う")
            return nil
        }
        return InputSourceIdentity(
            sourceID: stringProperty(source, kTISPropertyInputSourceID),
            modeID: stringProperty(source, kTISPropertyInputModeID)
        )
    }

    private static func stringProperty(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }
}
