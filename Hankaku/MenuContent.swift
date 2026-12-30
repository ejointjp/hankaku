import AppKit
import SwiftUI

/// メニューバーのメニュー。
///
/// プレビューで`AppModel`（タップと権限の要求）や`Updater`を動かさないよう、値とBindingと
/// クロージャだけを受け取る。
struct MenuContent: View {
    @Binding var isEnabled: Bool
    let status: AppModel.Status
    let canCheckForUpdates: Bool
    /// 定期の確認で見つかった新しい版。あればメニューの先頭で知らせる。
    let pendingUpdateVersion: String?
    let checkForUpdates: () -> Void
    let copyFullWidthSpace: () -> Void

    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if let pendingUpdateVersion {
            Button("新しい版があります（\(pendingUpdateVersion)）") {
                checkForUpdates()
            }
            Divider()
        }
        Toggle("スペースをいつも半角にする", isOn: $isEnabled)
        Text(statusText)
        if status == .needsPermission {
            // 許可の画面名はmacOS 14〜26では「アクセシビリティ」、27では「デバイスの制御と
            // データへのアクセス」。版によらず通じるように、画面名は出さない。
            Button("システム設定で許可…") {
                Permissions.requestAccessibility()
                Permissions.openAccessibilitySettings()
            }
        }
        Divider()
        Button("全角スペースをコピー") {
            copyFullWidthSpace()
        }
        Divider()
        Button("アップデートを確認…") {
            checkForUpdates()
        }
        .disabled(!canCheckForUpdates)
        Button("設定…") {
            // Dockアイコンのないアプリなので、アクティブにしないと設定ウインドウがほかのアプリの
            // 背面に出る。`NSApp.activate()`はmacOSに断られるため（27.0.1で確認）、廃止予定の
            // こちらを使う。開いたままのときも前に出るよう、SettingsLinkは使わない。
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
        }
        .keyboardShortcut(",")
        Button("Hankakuを終了") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    private var statusText: LocalizedStringKey {
        switch status {
        case .running:
            "動作中"
        case .paused:
            "停止中"
        case .needsPermission:
            "システム設定での許可が必要です"
        case .failed:
            "開始できませんでした"
        }
    }
}

#Preview {
    MenuContent(
        isEnabled: .constant(true),
        status: .needsPermission,
        canCheckForUpdates: true,
        pendingUpdateVersion: "1.0.1",
        checkForUpdates: {},
        copyFullWidthSpace: {}
    )
}
