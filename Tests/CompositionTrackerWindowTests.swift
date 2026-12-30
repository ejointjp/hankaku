import Testing

@testable import Hankaku

/// 矢印などのあとのReturnは、変換候補のウインドウが出ていれば候補を閉じるだけで、出ていなければ確定する。
/// 入力中の予測候補のウインドウが出ているだけのときは、出ていても確定する（2026-11-24に確かめた）。
@Suite("CompositionTracker（候補のウインドウ）")
struct CompositionTrackerWindowTests {
    private static let liveOff = JapaneseInputSettings(isLiveConversion: false)
    private static let windowsStyle = JapaneseInputSettings(isWindowsStyle: true)

    /// キーと、そのキーを押したときに候補のウインドウが出ているか
    private struct Step {
        let key: KeyKind
        let window: Bool?

        init(_ key: KeyKind, window: Bool? = nil) {
            self.key = key
            self.window = window
        }
    }

    /// 「か」と打ってから、順に流したあとの状態
    private func state(
        typedThen steps: [Step],
        settings: JapaneseInputSettings = JapaneseInputSettings()
    ) -> CompositionState {
        var tracker = CompositionTracker()
        for step in [Step(.letter("k")), Step(.letter("a"))] + steps {
            tracker.apply(step.key, isJapaneseInput: true, settings: settings) { step.window }
        }
        return tracker.state
    }

    @Test(
        "矢印などのあとのReturnは、候補のウインドウが出ていれば閉じるだけで、次のReturnで確定する",
        arguments: [[KeyKind.segmentMove], [.candidateMove], [.space, .segmentMove], [.space, .commit, .segmentMove]]
    )
    func windowDecides(keys: [KeyKind]) {
        let steps = keys.map { Step($0) }
        #expect(state(typedThen: steps + [Step(.commit, window: true)]) == .composing)
        #expect(state(typedThen: steps + [Step(.commit, window: true), Step(.commit, window: false)]) == .idle)
        #expect(state(typedThen: steps + [Step(.commit, window: false)]) == .idle)
    }

    @Test("ウインドウの有無が分からなければ、これまでどおり確定とみなす")
    func windowUnavailable() {
        #expect(state(typedThen: [Step(.segmentMove), Step(.commit)]) == .idle)
        #expect(state(typedThen: [Step(.space), Step(.segmentMove), Step(.commit)]) == .idle)
    }

    @Test("入力中に予測候補が出ているときの↑・Shift+Tabは、予測候補を選ぶだけなので、Returnで確定する")
    func predictionWindow() {
        let up = Step(.candidateMoveBack, window: true)
        #expect(state(typedThen: [up, Step(.commit, window: true)]) == .idle)
        #expect(state(typedThen: [up, up, Step(.commit, window: true)]) == .idle)
        #expect(state(typedThen: [up, Step(.candidateMove, window: true), Step(.commit, window: true)]) == .composing)
    }

    @Test("予測候補が出ていないときの↑は、変換候補を出す")
    func candidateMoveBackOpens() {
        let up = Step(.candidateMoveBack, window: false)
        #expect(state(typedThen: [up, Step(.commit, window: true)]) == .composing)
        #expect(state(typedThen: [up, Step(.commit, window: false)]) == .idle)
    }

    @Test("変換候補を選んでいるときの↑では、候補は出たまま")
    func candidateMoveBackWhileSelecting() {
        let up = Step(.candidateMoveBack, window: true)
        #expect(state(typedThen: [Step(.space), up, Step(.commit)]) == .composing)
        #expect(state(typedThen: [Step(.segmentMove), up, Step(.commit, window: true)]) == .composing)
    }

    @Test("入力中のほかのキーのあとは、予測候補が出ていてもReturnで確定する")
    func otherKeyWhileTyping() {
        #expect(state(typedThen: [Step(.other, window: true), Step(.commit, window: true)]) == .idle)
        let up = Step(.candidateMoveBack, window: true)
        #expect(state(typedThen: [Step(.other, window: true), up, Step(.commit, window: true)]) == .idle)
    }

    @Test("変換中のほかのキーのあとは、ウインドウの有無で決める")
    func otherKeyWhileConverting() {
        for steps in [[Step(.space), Step(.other)], [Step(.segmentMove), Step(.other)]] {
            #expect(state(typedThen: steps + [Step(.commit, window: true)]) == .composing)
            #expect(state(typedThen: steps + [Step(.commit, window: false)]) == .idle)
        }
    }

    @Test(
        "文字・Backspace・Escで候補は閉じるので、ウインドウを見ずに確定とみなす",
        arguments: [
            KeyKind.letter("a"), .character, .keypadCandidate, .backspace, .escape,
        ])
    func closingCandidates(key: KeyKind) {
        let steps = [Step(.letter("i")), Step(.segmentMove), Step(key), Step(.commit, window: true)]
        #expect(state(typedThen: steps) == .idle)
    }
}

extension CompositionTrackerWindowTests {
    @Test("何が未確定か分からないときのSpaceのあとも、ウインドウの有無で決める")
    func unknownState() {
        let steps = [Step(.delete), Step(.space)]
        #expect(state(typedThen: steps + [Step(.commit, window: true)]) == .unknown)
        #expect(state(typedThen: steps + [Step(.commit, window: false)]) == .idle)
        #expect(state(typedThen: steps + [Step(.commit)]) == .idle)
    }

    @Test("Shift+Return・⌃Mも、ウインドウの有無で決める。分からなければ判定できない")
    func alternateCommit() {
        #expect(state(typedThen: [Step(.segmentMove), Step(.alternateCommit, window: true)]) == .composing)
        #expect(state(typedThen: [Step(.segmentMove), Step(.alternateCommit, window: false)]) == .idle)
        #expect(state(typedThen: [Step(.segmentMove), Step(.alternateCommit)]) == .unknown)
    }

    @Test("ライブ変換オフの入力中の矢印はカーソルの移動なので、予測候補が出ていても確定とみなす")
    func liveConversionOff() {
        let visible = Step(.commit, window: true)
        #expect(state(typedThen: [Step(.segmentMove), visible], settings: Self.liveOff) == .idle)
        #expect(state(typedThen: [Step(.candidateMove), visible], settings: Self.liveOff) == .idle)
        #expect(state(typedThen: [Step(.space), Step(.segmentMove), visible], settings: Self.liveOff) == .composing)
        #expect(state(typedThen: [Step(.segmentMove), Step(.space), visible], settings: Self.liveOff) == .composing)
    }

    @Test("Windows風ではReturnでいつでも確定するので、ウインドウを見ない")
    func windowsStyle() {
        var tracker = CompositionTracker()
        var asked = false
        for key in [.letter("k"), .letter("a"), .space, .segmentMove, .commit] as [KeyKind] {
            tracker.apply(key, isJapaneseInput: true, settings: Self.windowsStyle) {
                asked = true
                return true
            }
        }
        #expect(tracker.state == .idle)
        #expect(!asked)
    }

    @Test("ふだんの入力と、確定のReturnでは、ウインドウを見ない")
    func doesNotAsk() {
        var tracker = CompositionTracker()
        var asked = 0
        func apply(_ keys: [KeyKind]) {
            for key in keys {
                tracker.apply(key, isJapaneseInput: true) {
                    asked += 1
                    return true
                }
            }
        }
        apply([.letter("k"), .letter("a"), .commit, .commit, .letter("k"), .backspace, .letter("a"), .escape, .commit])
        apply([.segmentMove, .candidateMoveBack, .commit, .letter("k"), .space, .space, .candidateMove])
        #expect(asked == 0)
        // 候補が出ているはずのReturnで1回だけ見る。そのあとのReturnでは見ない。
        apply([.commit, .commit])
        #expect(asked == 1)
    }
}

/// 「。」や大文字の語などでは、Spaceを押しても変換候補が出ず、空白が入るだけのことがある。
extension CompositionTrackerWindowTests {
    @Test("Spaceを押しても候補のウインドウが出ていなければ、Returnで確定する")
    func noCandidates() {
        #expect(state(typedThen: [Step(.space), Step(.commit, window: false)]) == .idle)
        #expect(state(typedThen: [Step(.space), Step(.alternateCommit, window: false)]) == .idle)
        #expect(state(typedThen: [Step(.space), Step(.candidateMove), Step(.commit, window: false)]) == .idle)
    }

    @Test("候補のウインドウが出ていなければ、Spaceは空白を足したかもしれないので、読みの長さに数える")
    func spaceMayInsert() {
        let spaces = [Step(.space), Step(.space)]
        #expect(state(typedThen: spaces + [Step(.backspace, window: true)]) == .idle)
        #expect(state(typedThen: spaces + [Step(.backspace, window: false), Step(.backspace)]) == .unknown)
        let three = [Step(.backspace, window: false), Step(.backspace), Step(.backspace)]
        #expect(state(typedThen: spaces + three) == .idle)
    }

    @Test("変換したあとに打ち足したら、空白が足されたものとして数える")
    func spaceThenTyping() {
        let typed = [Step(.space), Step(.letter("i"))]
        #expect(state(typedThen: typed + [Step(.backspace), Step(.backspace)]) == .unknown)
        #expect(state(typedThen: typed + [Step(.backspace), Step(.backspace), Step(.backspace)]) == .idle)
    }

    @Test("候補を閉じたあとのBackspaceは、空白を数えない")
    func spaceThenClose() {
        #expect(state(typedThen: [Step(.space), Step(.commit, window: true), Step(.backspace)]) == .idle)
    }

    @Test("候補のウインドウが出ていなければ、変換候補が出ているときのEscの回数では数えない")
    func escapeWithoutCandidates() {
        var tracker = CompositionTracker()
        for letter in "kyouhaiitenki" {
            tracker.apply(.letter(letter), isJapaneseInput: true)
        }
        tracker.apply(.space, isJapaneseInput: true)
        for _ in 0..<2 {
            tracker.apply(.escape, isJapaneseInput: true) { false }
        }
        #expect(tracker.state == .unknown)
    }

    @Test("候補のウインドウが出ているときのテンキーの0と記号は、確定してからそのまま入る")
    func keypadWithCandidates() {
        #expect(state(typedThen: [Step(.space), Step(.keypad, window: true)]) == .idle)
        #expect(state(typedThen: [Step(.segmentMove), Step(.keypad, window: true)]) == .idle)
        #expect(state(typedThen: [Step(.space), Step(.keypad, window: false)]) == .composing)
        #expect(state(typedThen: [Step(.space), Step(.keypad)]) == .composing)
        #expect(state(typedThen: [Step(.keypad, window: true)]) == .composing)
        #expect(state(typedThen: [Step(.space), Step(.keypadCandidate, window: true)]) == .composing)
    }
}
