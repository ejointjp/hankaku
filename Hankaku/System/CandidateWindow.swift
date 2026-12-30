import AppKit
import os

/// 日本語入力の候補のウインドウ。
enum CandidateWindow {
    /// 候補のウインドウの層。IMEは、入力先のアプリのウインドウとして、この層に出す
    /// （2026-11-24にAppKitのアプリとChromeで確かめた。docs/phase0-findings.md）
    private static let layer = 20

    /// 前面のアプリに候補のウインドウが出ているか。分からなければnil。
    ///
    /// 1回に数ミリ秒かかるので、打鍵だけでは決められないときにだけ呼ぶ。
    static func isVisible() -> Bool? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
        guard let windows = list as? [[CFString: Any]] else {
            Log.inputSource.error("画面上のウインドウの一覧を取得できない")
            return nil
        }
        return windows.contains { window in
            window[kCGWindowLayer] as? Int == layer
                && window[kCGWindowOwnerPID] as? pid_t == app.processIdentifier
        }
    }
}
