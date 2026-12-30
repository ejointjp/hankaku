import Testing

@testable import Hankaku

@Suite("InputSourceKind")
struct InputSourceKindTests {

    @Test(
        "Apple標準のローマ字入力の、かな系のモードは日本語",
        arguments: [
            ("com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese", "com.apple.inputmethod.Japanese"),
            (
                "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese.Katakana",
                "com.apple.inputmethod.Japanese.Katakana"
            ),
            (
                "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese.HalfWidthKana",
                "com.apple.inputmethod.Japanese.HalfWidthKana"
            ),
        ]
    )
    func appleJapanese(sourceID: String, modeID: String) {
        #expect(InputSourceKind.classify(sourceID: sourceID, modeID: modeID) == .appleJapanese)
    }

    @Test(
        "Apple標準でローマ字入力と分からないものは、ローマ字と区別する",
        arguments: [
            "com.apple.inputmethod.Kotoeri.KanaTyping.Japanese",
            "com.apple.inputmethod.Kotoeri.Japanese",
        ]
    )
    func appleJapaneseKana(sourceID: String) {
        let kind = InputSourceKind.classify(sourceID: sourceID, modeID: "com.apple.inputmethod.Japanese")
        #expect(kind == .appleJapaneseKana)
    }

    @Test(
        "英語配列とApple標準の英字モードは、かなキーで日本語に切り替わる英字",
        arguments: [
            ("com.apple.keylayout.ABC", nil),
            ("com.apple.keylayout.US", nil),
            ("com.apple.inputmethod.Kotoeri.RomajiTyping.Roman", "com.apple.inputmethod.Roman"),
        ] as [(String, String?)]
    )
    func roman(sourceID: String, modeID: String?) {
        #expect(InputSourceKind.classify(sourceID: sourceID, modeID: modeID) == .roman)
    }

    @Test("Apple標準の日本語だけを日本語とみなす")
    func isAppleJapanese() {
        #expect(InputSourceKind.appleJapanese.isAppleJapanese)
        #expect(InputSourceKind.appleJapaneseKana.isAppleJapanese)
        #expect(!InputSourceKind.roman.isAppleJapanese)
        #expect(!InputSourceKind.other.isAppleJapanese)
    }

    @Test(
        "全角英字・他社のIMEは対象外",
        arguments: [
            (
                "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese.FullWidthRoman",
                "com.apple.inputmethod.Japanese.FullWidthRoman"
            ),
            // 他社のIMEもApple標準と同じモードIDを名乗るので、sourceIDで区別する
            ("com.google.inputmethod.Japanese.base", "com.apple.inputmethod.Japanese"),
        ] as [(String, String?)]
    )
    func other(sourceID: String, modeID: String?) {
        #expect(InputSourceKind.classify(sourceID: sourceID, modeID: modeID) == .other)
    }

    @Test("IDが取れなければ対象外")
    func unknown() {
        #expect(InputSourceKind.classify(sourceID: nil, modeID: nil) == .other)
    }
}
