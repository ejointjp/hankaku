import Testing

@testable import Hankaku

@Suite("InputSourceChangeDetector")
struct InputSourceChangeDetectorTests {
    private static let hiragana = InputSourceIdentity(
        sourceID: "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese",
        modeID: "com.apple.inputmethod.Japanese"
    )
    private static let abc = InputSourceIdentity(sourceID: "com.apple.keylayout.ABC", modeID: nil)

    /// IDを順に流し、それぞれで変化ありと判定したかを返す
    private func changes(_ identities: [InputSourceIdentity]) -> [Bool] {
        var detector = InputSourceChangeDetector()
        return identities.map { detector.update($0) }
    }

    @Test("初回は変化ありとみなす")
    func first() {
        #expect(changes([Self.hiragana]) == [true])
    }

    @Test("同じIDが続いたら変化なし（修飾キーの押し離しなどで届く通知）")
    func sameIdentity() {
        #expect(changes([Self.hiragana, Self.hiragana, Self.hiragana]) == [true, false, false])
    }

    @Test("sourceIDが変わったら変化あり")
    func sourceIDChanged() {
        #expect(changes([Self.hiragana, Self.abc]) == [true, true])
    }

    @Test("modeIDだけ変わっても変化あり")
    func modeIDChanged() {
        let katakanaMode = InputSourceIdentity(
            sourceID: Self.hiragana.sourceID,
            modeID: "com.apple.inputmethod.Japanese.Katakana"
        )
        #expect(changes([Self.hiragana, katakanaMode]) == [true, true])
    }

    @Test("切り替えて戻したら、戻したときも変化あり")
    func switchBack() {
        #expect(changes([Self.hiragana, Self.abc, Self.hiragana]) == [true, true, true])
    }

    @Test("modeIDのない入力ソースが続いたら変化なし")
    func nilModeRepeated() {
        #expect(changes([Self.abc, Self.abc]) == [true, false])
    }

    @Test(
        "片方がnilになった・nilから値になったら変化あり",
        arguments: [
            (
                InputSourceIdentity(sourceID: "com.apple.keylayout.ABC", modeID: nil),
                InputSourceIdentity(sourceID: "com.apple.keylayout.ABC", modeID: "com.apple.inputmethod.Roman")
            ),
            (
                InputSourceIdentity(sourceID: "com.apple.keylayout.ABC", modeID: "com.apple.inputmethod.Roman"),
                InputSourceIdentity(sourceID: "com.apple.keylayout.ABC", modeID: nil)
            ),
            (
                InputSourceIdentity(sourceID: nil, modeID: nil),
                InputSourceIdentity(sourceID: "com.apple.keylayout.ABC", modeID: nil)
            ),
        ]
    )
    func nilInvolved(before: InputSourceIdentity, after: InputSourceIdentity) {
        #expect(changes([before, after]) == [true, true])
    }

    @Test("どちらのIDもnilのまま続いたら変化なし")
    func bothNilRepeated() {
        let empty = InputSourceIdentity(sourceID: nil, modeID: nil)
        #expect(changes([empty, empty]) == [true, false])
    }
}
