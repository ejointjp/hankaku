import AppKit
import Testing

@testable import Hankaku

// 利用者のクリップボード（.general）には触らず、テスト専用の名前付きペーストボードに書く。
@Suite("Clipboard")
@MainActor
struct ClipboardTests {

    @Test("全角スペース1文字だけを書き、前の中身は残さない")
    func copiesFullWidthSpace() {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("jp.yuiami.hankaku.tests.\(UUID())"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("前の中身", forType: .string)

        Clipboard.copyFullWidthSpace(to: pasteboard)

        #expect(pasteboard.string(forType: .string) == "\u{3000}")
        #expect(pasteboard.pasteboardItems?.count == 1)
    }
}
