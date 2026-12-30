import SwiftUI

@main
struct HankakuApp: App {
    @State private var model = AppModel()
    @State private var updater = Updater()

    var body: some Scene {
        // アイコンはアプリアイコンの記号と同じ形（Assets.xcassetsのテンプレート画像）。
        MenuBarExtra("Hankaku", image: "MenuBarIcon") {
            MenuContent(
                isEnabled: Binding(
                    get: { model.isEnabled },
                    set: { model.setEnabled($0) }
                ),
                status: model.status,
                canCheckForUpdates: updater.canCheckForUpdates,
                pendingUpdateVersion: updater.pendingUpdateVersion,
                checkForUpdates: { updater.checkForUpdates() },
                copyFullWidthSpace: { Clipboard.copyFullWidthSpace() }
            )
        }

        // ⌘, で開く標準の設定ウインドウ。
        Settings {
            SettingsView(updater: updater)
        }
    }
}
