import Testing

@testable import Hankaku

@Suite("SpaceRewriter")
struct SpaceRewriterTests {
    private static let space = TapEvent.keyDown(keyCode: 49, modifiers: [], characters: " ")
    private static let shiftSpace = TapEvent.keyDown(keyCode: 49, modifiers: .shift, characters: " ")
    private static let commandSpace = TapEvent.keyDown(keyCode: 49, modifiers: .command, characters: " ")
    private static let spaceUp = TapEvent.keyUp(keyCode: 49)
    private static let letter = TapEvent.keyDown(keyCode: 0, modifiers: [], characters: "a")
    private static let letterK = TapEvent.keyDown(keyCode: 40, modifiers: [], characters: "k")
    private static let escape = TapEvent.keyDown(keyCode: 53, modifiers: [], characters: "\u{1B}")
    private static let controlM = TapEvent.keyDown(keyCode: 46, modifiers: .control, characters: "\r")
    private static let controlH = TapEvent.keyDown(keyCode: 4, modifiers: .control, characters: "\u{8}")
    /// テンキーの1
    private static let keypadOne = TapEvent.keyDown(keyCode: 83, modifiers: [], characters: "1")
    private static let returnKey = TapEvent.keyDown(keyCode: 36, modifiers: [], characters: "\r")
    private static let commandReturn = TapEvent.keyDown(keyCode: 36, modifiers: .command, characters: "\r")
    private static let shiftReturn = TapEvent.keyDown(keyCode: 36, modifiers: .shift, characters: "\r")
    private static let backspace = TapEvent.keyDown(keyCode: 51, modifiers: [], characters: "\u{7F}")
    private static let eisuKey = TapEvent.keyDown(keyCode: 102, modifiers: [], characters: " ")
    /// かなキー。キーダウンの文字列は空白（Phase 0のログ）
    private static let kanaKey = TapEvent.keyDown(keyCode: 104, modifiers: [], characters: " ")

    /// イベント列を流し、最後のイベントへの処理を返す
    private func lastAction(
        _ events: [TapEvent],
        source: InputSourceKind = .appleJapanese,
        marked: Bool? = nil
    ) -> SpaceAction {
        var rewriter = SpaceRewriter()
        var action = SpaceAction.passThrough
        for event in events {
            action = rewriter.handle(event, source: source) { marked }
        }
        return action
    }

    @Test("未確定文字がなければSpaceもShift+Spaceも半角スペースに差し替える")
    func idleSpace() {
        #expect(lastAction([Self.space]) == .insertHalfWidthSpace)
        #expect(lastAction([Self.shiftSpace]) == .insertHalfWidthSpace)
    }

    @Test("keyUpにはkeyDownと同じ処理をし、そのあとは素通しに戻る")
    func keyUpFollowsKeyDown() {
        #expect(lastAction([Self.space, Self.spaceUp]) == .insertHalfWidthSpace)
        #expect(lastAction([Self.shiftSpace, Self.spaceUp]) == .insertHalfWidthSpace)
        #expect(lastAction([Self.space, Self.spaceUp, Self.spaceUp]) == .passThrough)
        #expect(lastAction([Self.letter, Self.space, Self.spaceUp]) == .passThrough)
    }

    @Test("文字を打った直後のSpaceは変換に使うので素通し")
    func composingSpace() {
        #expect(lastAction([Self.letter, Self.space]) == .passThrough)
    }

    @Test("Returnで確定したあとのSpaceは差し替える")
    func spaceAfterCommit() {
        #expect(lastAction([Self.letter, Self.returnKey, Self.space]) == .insertHalfWidthSpace)
    }

    @Test("Backspaceのあと、AXで判定できなければ素通し")
    func spaceAfterDeleteWithoutProbe() {
        #expect(lastAction([Self.letter, Self.letter, Self.backspace, Self.space]) == .passThrough)
    }

    @Test("Backspaceのあと、AXで未確定文字なしと分かれば差し替え、その結果を覚える")
    func spaceAfterDeleteWithProbe() {
        var rewriter = SpaceRewriter()
        for event in [Self.letter, Self.letter, Self.backspace] {
            _ = rewriter.handle(event, source: .appleJapanese) { nil }
        }
        let action = rewriter.handle(Self.space, source: .appleJapanese) { false }
        #expect(action == .insertHalfWidthSpace)
        #expect(rewriter.tracker.state == .idle)
    }

    @Test("AXで未確定文字ありと分かれば素通し")
    func probeSaysComposing() {
        #expect(lastAction([Self.space], marked: true) == .passThrough)
    }

    @Test("クリックで未確定文字は確定する")
    func mouseDownCommits() {
        #expect(lastAction([Self.letter, .mouseDown, Self.space]) == .insertHalfWidthSpace)
    }

    @Test("resetで未確定文字なしに戻る")
    func reset() {
        var rewriter = SpaceRewriter()
        _ = rewriter.handle(Self.letter, source: .appleJapanese) { nil }
        rewriter.reset()
        #expect(rewriter.handle(Self.space, source: .appleJapanese) { nil } == .insertHalfWidthSpace)
    }

    @Test("⌘Spaceは差し替えない")
    func commandSpace() {
        #expect(lastAction([Self.commandSpace]) == .passThrough)
    }

    @Test("対象外の入力ソースでは素通しし、AXに照会しない")
    func otherSourceSkipsProbe() {
        var rewriter = SpaceRewriter()
        var probed = false
        let action = rewriter.handle(Self.space, source: .other) {
            probed = true
            return false
        }
        #expect(action == .passThrough)
        #expect(!probed)
    }
}

// SwiftLintのtype_body_length（100行）に収めるため、判定に迷う経路（変換中・判定不能・
// 対象外の入力ソース）と、変換状態を変えないキーのテストは拡張に分ける。
extension SpaceRewriterTests {
    @Test("変換中のShift+Spaceも素通し")
    func composingShiftSpace() {
        #expect(lastAction([Self.letter, Self.shiftSpace]) == .passThrough)
    }

    @Test("日本語モードのままかなキーを押しても、次のSpaceは差し替える")
    func kanaKeyKeepsIdle() {
        #expect(lastAction([Self.kanaKey, Self.space]) == .insertHalfWidthSpace)
    }

    @Test("確定するか分からない修飾キーつきReturnのあとのSpaceは素通し")
    func spaceAfterUncertainCommit() {
        #expect(lastAction([Self.letter, Self.commandReturn, Self.space]) == .passThrough)
    }

    @Test("タップの再有効化のあとのSpace・Shift+Spaceは素通し")
    func spaceAfterTapResumed() {
        #expect(lastAction([.tapResumed, Self.space]) == .passThrough)
        #expect(lastAction([.tapResumed, Self.shiftSpace]) == .passThrough)
    }

    @Test("タップの再有効化のあとも、Returnで確定すれば差し替える")
    func commitAfterTapResumed() {
        #expect(lastAction([.tapResumed, Self.returnKey, Self.space]) == .insertHalfWidthSpace)
    }

    @Test("タップの再有効化のあと、AXで未確定文字なしと分かれば差し替える")
    func probeAfterTapResumed() {
        #expect(lastAction([.tapResumed, Self.space], marked: false) == .insertHalfWidthSpace)
    }

    @Test("タップの再有効化そのものは素通しで、直前のSpaceのkeyUpも素通しにする")
    func tapResumedClearsPendingKeyUp() {
        #expect(lastAction([Self.space, .tapResumed]) == .passThrough)
        #expect(lastAction([Self.space, .tapResumed, Self.spaceUp]) == .passThrough)
    }

    @Test("対象外の入力ソースではShift+Spaceも素通しし、AXに照会しない")
    func otherSourceShiftSpace() {
        var rewriter = SpaceRewriter()
        var probed = false
        let action = rewriter.handle(Self.shiftSpace, source: .other) {
            probed = true
            return false
        }
        #expect(action == .passThrough)
        #expect(!probed)
    }
}

// 1.2.0で全角になった操作（2026-11-24に、Apple標準IMEで未確定文字がなくなることを確かめた）。
extension SpaceRewriterTests {
    @Test("未確定文字をBackspaceで全部消したあとのSpaceは差し替える")
    func spaceAfterDeletingAll() {
        #expect(lastAction([Self.letter, Self.backspace, Self.space]) == .insertHalfWidthSpace)
        #expect(lastAction([Self.letter, Self.backspace, Self.shiftSpace]) == .insertHalfWidthSpace)
        #expect(lastAction([Self.letter, Self.controlH, Self.space]) == .insertHalfWidthSpace)
    }

    @Test("Shift+Return・⌃Mで確定したあとのSpaceは差し替える")
    func spaceAfterOtherCommitKeys() {
        #expect(lastAction([Self.letter, Self.shiftReturn, Self.space]) == .insertHalfWidthSpace)
        #expect(lastAction([Self.letter, Self.controlM, Self.space]) == .insertHalfWidthSpace)
    }

    @Test("変換候補が出ているときのReturn・Shift+Returnは候補を閉じるだけなので、次のSpaceは素通し")
    func spaceAfterReturnWithCandidates() {
        for key in [Self.returnKey, Self.shiftReturn] {
            let closed = [Self.letter, Self.space, key]
            #expect(lastAction(closed + [Self.space]) == .passThrough)
            #expect(lastAction(closed + [key, Self.space]) == .insertHalfWidthSpace)
        }
    }

    @Test("矢印のあとのReturnで候補のウインドウが出ていれば、次のSpaceは素通し")
    func spaceAfterReturnWithWindow() {
        func lastAction(window: Bool) -> SpaceAction {
            var rewriter = SpaceRewriter()
            var action = SpaceAction.passThrough
            let left = TapEvent.keyDown(keyCode: 123, modifiers: .function, characters: "\u{F702}")
            for event in [Self.letter, left, Self.returnKey, Self.space] {
                action = rewriter.handle(
                    event,
                    source: .appleJapanese,
                    isCandidateWindowVisible: { window },
                    markedText: { nil }
                )
            }
            return action
        }
        #expect(lastAction(window: true) == .passThrough)
        #expect(lastAction(window: false) == .insertHalfWidthSpace)
    }

    @Test("Windows風のキー操作では、候補が出ていてもReturnで確定するので、次のSpaceは差し替える")
    func spaceAfterReturnInWindowsStyle() {
        var rewriter = SpaceRewriter()
        var action = SpaceAction.passThrough
        for event in [Self.letter, Self.space, Self.returnKey, Self.space] {
            action = rewriter.handle(
                event,
                source: .appleJapanese,
                settings: JapaneseInputSettings(isWindowsStyle: true)
            ) { nil }
        }
        #expect(action == .insertHalfWidthSpace)
    }

    @Test("Esc2回で未確定文字を消したあとのSpaceは差し替える")
    func spaceAfterEscapeTwice() {
        #expect(lastAction([Self.letter, Self.escape, Self.escape, Self.space]) == .insertHalfWidthSpace)
    }

    @Test("テンキーの数字の直後のSpaceは差し替える")
    func spaceAfterKeypad() {
        #expect(lastAction([Self.keypadOne, Self.space]) == .insertHalfWidthSpace)
        #expect(lastAction([Self.keypadOne, Self.shiftSpace]) == .insertHalfWidthSpace)
    }

    @Test("かな入力では、綴りではなく打った数だけBackspaceで消えるまで素通し")
    func spaceAfterDeletingKanaTyping() {
        let typed = [Self.letterK, Self.letter]
        let once = typed + [Self.backspace, Self.space]
        let twice = typed + [Self.backspace, Self.backspace, Self.space]
        #expect(lastAction(once, source: .appleJapanese) == .insertHalfWidthSpace)
        #expect(lastAction(once, source: .appleJapaneseKana) == .passThrough)
        #expect(lastAction(twice, source: .appleJapaneseKana) == .insertHalfWidthSpace)
    }

    @Test("変換候補が出ているときにBackspaceで全部消したあとのSpaceは差し替える")
    func spaceAfterConversionAndBackspace() {
        func lastAction(_ events: [TapEvent]) -> SpaceAction {
            var rewriter = SpaceRewriter()
            var action = SpaceAction.passThrough
            for event in events {
                action = rewriter.handle(
                    event,
                    source: .appleJapanese,
                    isCandidateWindowVisible: { true },
                    markedText: { nil }
                )
            }
            return action
        }
        #expect(lastAction([Self.letter, Self.space, Self.backspace, Self.space]) == .insertHalfWidthSpace)
        #expect(lastAction([Self.letter, Self.letter, Self.space, Self.backspace, Self.space]) == .passThrough)
    }

    @Test("Escの間にSpaceを挟むと、Esc2回とは数えない")
    func spaceBetweenEscapes() {
        #expect(lastAction([Self.letter, Self.escape, Self.space, Self.escape, Self.space]) == .passThrough)
    }
}

// かなキーで日本語に切り替えた直後は、入力ソースの変更の通知がまだ届いていないことがある。
// 2026-11-24の検証では、Claudeが前面のときに6〜72ミリ秒かかった。
extension SpaceRewriterTests {
    @Test("英字でかなキーを押した直後のSpaceは、通知が届く前でも差し替える")
    func spaceAfterKanaKey() {
        #expect(lastAction([Self.kanaKey, Self.space], source: .roman) == .insertHalfWidthSpace)
        #expect(lastAction([Self.kanaKey, Self.shiftSpace], source: .roman) == .insertHalfWidthSpace)
        #expect(lastAction([Self.kanaKey, Self.space, Self.spaceUp], source: .roman) == .insertHalfWidthSpace)
    }

    @Test("英字のままのSpaceは素通し")
    func romanSpace() {
        #expect(lastAction([Self.space], source: .roman) == .passThrough)
        #expect(lastAction([Self.letter, Self.space], source: .roman) == .passThrough)
    }

    @Test("かなキーのあとにほかの操作を挟んだら、切り替わったとはみなさない")
    func kanaKeyThenOther() {
        #expect(lastAction([Self.kanaKey, Self.letter, Self.space], source: .roman) == .passThrough)
        #expect(lastAction([Self.kanaKey, Self.eisuKey, Self.space], source: .roman) == .passThrough)
        #expect(lastAction([Self.kanaKey, .mouseDown, Self.space], source: .roman) == .passThrough)
        #expect(lastAction([Self.kanaKey, .tapResumed, Self.space], source: .roman) == .passThrough)
    }

    @Test("対象外の入力ソースのかなキーでは、切り替わったとはみなさない")
    func kanaKeyInOtherSource() {
        #expect(lastAction([Self.kanaKey, Self.space], source: .other) == .passThrough)
    }

    @Test("入力ソースの変更やアプリの切り替えで、かなキーを忘れる")
    func resetForgetsKanaKey() {
        var rewriter = SpaceRewriter()
        _ = rewriter.handle(Self.kanaKey, source: .roman) { nil }
        rewriter.reset()
        #expect(rewriter.handle(Self.space, source: .roman) { nil } == .passThrough)
    }
}
