import AppKit
import os

/// クリップボードへの書き込み。
///
/// Hankakuを入れるとキーボードから全角スペースを入れられなくなるので、その代わりに
/// メニューから全角スペースをコピーできるようにする（CLAUDE.mdの設計原則）。
enum Clipboard {
    /// 全角スペース（U+3000）。ソースでは見えず半角と取り違えやすいので、エスケープで書く。
    private static let fullWidthSpace = "\u{3000}"

    static func copyFullWidthSpace(to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        if !pasteboard.setString(fullWidthSpace, forType: .string) {
            Log.app.error("全角スペースをクリップボードに書けない")
        }
    }
}
