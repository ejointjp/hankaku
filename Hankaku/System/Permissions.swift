import AppKit
import ApplicationServices
import os

/// アクセシビリティ権限の確認と要求。
///
/// キーイベントを書き換えるタップ（active event tap）にはアクセシビリティ権限が要る。
/// アクセシビリティだけで足りる（Phase 1の実機確認）。macOS 27では、システム設定での
/// 画面名が「デバイスの制御とデータへのアクセス」になっている。
enum Permissions {
    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// システムの許可ダイアログを出し、システム設定の一覧にこのアプリを載せる。
    static func requestAccessibility() {
        // kAXTrustedCheckOptionPromptはSwift 6の並行性チェックでグローバル変数として
        // 引っかかるので、同じ値の文字列を使う。
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        guard let url = URL(string: address) else {
            Log.app.error("システム設定のURLを作れない: \(address, privacy: .public)")
            return
        }
        if !NSWorkspace.shared.open(url) {
            Log.app.error("システム設定を開けない: \(address, privacy: .public)")
        }
    }
}
