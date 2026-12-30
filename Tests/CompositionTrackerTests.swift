import Testing

@testable import Hankaku

@Suite("CompositionTracker")
struct CompositionTrackerTests {

    /// キーを順に流したあとの状態
    private func state(
        after keys: [KeyKind],
        isJapaneseInput: Bool = true,
        window: Bool? = nil
    ) -> CompositionState {
        var tracker = CompositionTracker()
        for key in keys {
            tracker.apply(key, isJapaneseInput: isJapaneseInput) { window }
        }
        return tracker.state
    }

    @Test("最初は未確定文字なし")
    func initial() {
        #expect(CompositionTracker().state == .idle)
    }

    @Test("日本語モードで文字を打つと変換中")
    func typing() {
        #expect(state(after: [.character]) == .composing)
    }

    @Test("英字モードで文字を打っても未確定文字はできない")
    func typingRoman() {
        #expect(state(after: [.character], isJapaneseInput: false) == .idle)
    }

    @Test("変換中のSpaceとその他のキーは状態を変えない")
    func spaceWhileComposing() {
        #expect(state(after: [.character, .space, .other]) == .composing)
    }

    @Test("Returnで確定する")
    func commit() {
        #expect(state(after: [.character, .commit]) == .idle)
    }

    @Test("変換中の、何文字消すか分からない削除は判定できない")
    func deleteWhileComposing() {
        #expect(state(after: [.character, .delete]) == .unknown)
    }

    @Test("未確定文字がないときの削除は何も変えない")
    func deleteWhileIdle() {
        #expect(state(after: [.delete]) == .idle)
        #expect(state(after: [.backspace]) == .idle)
    }

    @Test("変換中の1回のEscは判定できない")
    func escapeWhileComposing() {
        #expect(state(after: [.character, .escape]) == .unknown)
    }

    @Test("未確定文字がないときのEscは何も変えない")
    func escapeWhileIdle() {
        #expect(state(after: [.escape]) == .idle)
    }

    @Test("変換中の修飾キーつきReturnは判定できない")
    func uncertainCommitWhileComposing() {
        #expect(state(after: [.character, .uncertainCommit]) == .unknown)
        #expect(state(after: [.character, .space, .uncertainCommit]) == .unknown)
    }

    @Test("未確定文字がないときの修飾キーつきReturnは何も変えない")
    func uncertainCommitWhileIdle() {
        #expect(state(after: [.uncertainCommit]) == .idle)
        #expect(state(after: [.character, .commit, .uncertainCommit]) == .idle)
    }

    @Test("判定できない状態から文字を打つと変換中")
    func typingFromUnknown() {
        #expect(state(after: [.character, .delete, .character]) == .composing)
        #expect(state(after: [.character, .character, .backspace, .character]) == .composing)
    }

    @Test("判定できない状態からReturnで確定する")
    func commitFromUnknown() {
        #expect(state(after: [.character, .delete, .commit]) == .idle)
    }

    @Test("resetで未確定文字なしに戻る")
    func reset() {
        var tracker = CompositionTracker()
        tracker.apply(.character, isJapaneseInput: true)
        tracker.reset()
        #expect(tracker.state == .idle)
    }

    @Test("invalidateで判定できない状態になる（未確定文字がないと推定していても）")
    func invalidate() {
        var idle = CompositionTracker()
        idle.invalidate()
        #expect(idle.state == .unknown)

        var composing = CompositionTracker()
        composing.apply(.character, isJapaneseInput: true)
        composing.invalidate()
        #expect(composing.state == .unknown)
    }

    @Test("AXの結果で推定を上書きする")
    func resolve() {
        var tracker = CompositionTracker()
        tracker.resolve(hasMarkedText: true)
        #expect(tracker.state == .composing)
        tracker.resolve(hasMarkedText: false)
        #expect(tracker.state == .idle)
    }
}

// SwiftLintのtype_body_length（100行）に収めるため、未確定文字が空になる経路のテストは拡張に分ける。
// どれも2026-11-24に、Apple標準IMEで実際に空になることを確かめた操作。
extension CompositionTrackerTests {
    /// 英字を順に打つキー
    private func typing(_ letters: String) -> [KeyKind] {
        letters.map { .letter($0) }
    }

    private func backspaces(_ count: Int) -> [KeyKind] {
        Array(repeating: .backspace, count: count)
    }

    @Test(
        "Backspaceで読みを全部消すと、未確定文字なし",
        arguments: [
            ("a", 1), ("k", 1), ("ky", 2), ("kya", 2), ("sha", 2), ("wi", 2), ("nn", 1), ("tt", 2), ("kanji", 3),
        ]
    )
    func deletingWholeReading(letters: String, count: Int) {
        #expect(state(after: typing(letters) + backspaces(count - 1)) != .idle)
        #expect(state(after: typing(letters) + backspaces(count)) == .idle)
    }

    @Test("全部消したあとに打ち直すと、数え直す")
    func retypingAfterDeletingAll() {
        #expect(state(after: typing("ka") + backspaces(1) + typing("ka")) == .composing)
        #expect(state(after: typing("ka") + backspaces(1) + typing("ka") + backspaces(1)) == .idle)
    }

    @Test("変換候補が出ていても、Backspaceは読みの最後の1文字を消す")
    func backspaceAfterConversion() {
        let kanji = typing("kanji")
        #expect(state(after: kanji + [.space] + backspaces(2), window: true) == .unknown)
        #expect(state(after: kanji + [.space] + backspaces(3), window: true) == .idle)
        #expect(state(after: kanji + [.space, .candidateMove] + backspaces(3), window: true) == .idle)
        #expect(state(after: kanji + [.space, .commit] + backspaces(3), window: true) == .idle)
    }

    @Test("矢印やショートカットを挟むと、何文字残っているか分からない")
    func backspaceAfterOtherKey() {
        #expect(state(after: typing("ka") + [.other] + backspaces(5)) == .unknown)
        #expect(state(after: typing("ka") + [.delete] + backspaces(5)) == .unknown)
        #expect(state(after: typing("ka") + [.uncertainCommit] + backspaces(5)) == .unknown)
    }

    @Test("確定すると、また数えられる")
    func countingAgainAfterCommit() {
        #expect(state(after: typing("ka") + [.other, .commit] + typing("ka") + backspaces(1)) == .idle)
    }

    @Test("invalidateのあとは、確定するまで数えない")
    func backspaceAfterInvalidate() {
        var tracker = CompositionTracker()
        tracker.invalidate()
        for key in typing("ka") + backspaces(5) {
            tracker.apply(key, isJapaneseInput: true)
        }
        #expect(tracker.state == .unknown)
    }

    @Test("invalidateの直後のShift+Returnは、候補を閉じるだけかもしれない")
    func alternateCommitAfterInvalidate() {
        var tracker = CompositionTracker()
        tracker.invalidate()
        tracker.apply(.alternateCommit, isJapaneseInput: true)
        #expect(tracker.state == .unknown)
    }

    @Test("かな入力では、英字1つを1文字と数える")
    func kanaTyping() {
        func state(after keys: [KeyKind]) -> CompositionState {
            var tracker = CompositionTracker()
            for key in keys {
                tracker.apply(key, isJapaneseInput: true, isRomajiTyping: false)
            }
            return tracker.state
        }
        #expect(state(after: typing("ka") + backspaces(1)) == .unknown)
        #expect(state(after: typing("ka") + backspaces(2)) == .idle)
    }

    @Test("変換していない未確定文字は、Shift+Returnや⌃Mで確定する")
    func alternateCommit() {
        #expect(state(after: typing("ka") + [.alternateCommit]) == .idle)
        #expect(state(after: [.alternateCommit]) == .idle)
    }

    @Test("短い読みと、変換候補が出ているときは、Escを2回続けると未確定文字なし")
    func escapeTwice() {
        #expect(state(after: typing("ka") + [.escape, .escape]) == .idle)
        #expect(state(after: typing("asagohan") + [.escape]) == .unknown)
        #expect(state(after: typing("asagohan") + [.escape, .escape]) == .idle)
        #expect(state(after: typing("ka") + [.space, .escape, .escape], window: true) == .idle)
        #expect(state(after: typing("kyouhaiitenki") + [.space, .escape, .escape], window: true) == .idle)
    }

    // ライブ変換では、Escは変換した部分を後ろから1つずつ戻す。長い文では2回で空にならない。
    @Test("長い読みは、Escを読みの長さより多く続けるまで判定できない")
    func escapeLongReading() {
        let long = typing("kyouhaiitenki")
        #expect(state(after: long + [.escape, .escape]) == .unknown)
        #expect(state(after: long + Array(repeating: .escape, count: 9)) == .unknown)
        #expect(state(after: long + Array(repeating: .escape, count: 10)) == .idle)
        #expect(state(after: long + [.space, .commit, .escape, .escape], window: true) == .unknown)
    }

    @Test("大文字で始めた読みは、Esc2回では判定できない")
    func escapeRoman() {
        #expect(state(after: typing("Abc") + [.escape, .escape]) == .unknown)
        #expect(state(after: typing("Abc") + [.space, .escape, .escape], window: false) == .unknown)
        #expect(state(after: typing("Abc") + [.escape, .escape, .escape, .escape]) == .idle)
    }

    @Test("変わった綴りや記号の混じった読みは、Esc2回では判定できない")
    func escapeUnusualReading() {
        #expect(state(after: typing("rwi") + [.escape, .escape]) == .unknown)
        #expect(state(after: typing("ka") + [.character, .escape, .escape]) == .unknown)
        #expect(state(after: typing("ka") + [.space] + typing("ki") + [.escape, .escape]) == .unknown)
    }

    // 変換した部分と打ち足した部分を、Escは別々に戻す。
    @Test("変換してから打ち足した読みは、Esc2回では判定できない")
    func escapeAfterConvertedPart() {
        let mixed = typing("fa") + [.space, .commit] + typing("kanji")
        #expect(state(after: mixed + [.escape, .escape], window: true) == .unknown)
        #expect(state(after: mixed + Array(repeating: .escape, count: 6), window: true) == .idle)
    }

    @Test("Escの間にほかのキーを挟むと、続けたと数えない")
    func escapeNotConsecutive() {
        #expect(state(after: typing("ka") + [.escape, .space, .escape]) == .unknown)
        #expect(state(after: typing("ka") + [.escape] + typing("i") + [.escape]) == .unknown)
    }

    @Test("文節の移動などを挟んだEscは、2回でも判定できない")
    func escapeTwiceAfterOtherKey() {
        #expect(state(after: typing("ka") + [.other, .escape, .escape]) == .unknown)
        #expect(state(after: typing("ka") + [.segmentMove, .escape, .escape]) == .unknown)
    }

    @Test("未確定文字がないときのテンキーの数字・記号は、そのまま入る")
    func keypadWhileIdle() {
        #expect(state(after: [.keypad]) == .idle)
    }

    @Test("変換中のテンキーの数字・記号は、未確定文字に加わる")
    func keypadWhileComposing() {
        #expect(state(after: typing("ka") + [.keypad]) == .composing)
        #expect(state(after: typing("ka") + [.keypad] + backspaces(1)) == .unknown)
        #expect(state(after: typing("ka") + [.keypad] + backspaces(2)) == .idle)
    }

    @Test("判定できないときのテンキーの数字・記号は、判定できないまま")
    func keypadWhileUnknown() {
        #expect(state(after: typing("ka") + [.delete, .keypad]) == .unknown)
    }
}
