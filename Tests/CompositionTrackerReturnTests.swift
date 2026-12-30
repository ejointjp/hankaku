import Testing

@testable import Hankaku

/// 変換候補が出ている間のReturnは、候補を閉じるだけで確定しない（2026-11-24に確かめた）。
/// 「Windows風のキー操作」では、IMEのキー割り当て表（KeySetting_Windows）のとおり、いつでも確定する。
@Suite("CompositionTracker（Return）")
struct CompositionTrackerReturnTests {
    private static let liveOff = JapaneseInputSettings(isLiveConversion: false)
    private static let windowsStyle = JapaneseInputSettings(isWindowsStyle: true)
    private static let typed: [KeyKind] = [.letter("k"), .letter("a")]

    /// 「か」と打ってから、キーを順に流したあとの状態
    private func state(
        typedThen keys: [KeyKind],
        settings: JapaneseInputSettings = JapaneseInputSettings()
    ) -> CompositionState {
        var tracker = CompositionTracker()
        for key in Self.typed + keys {
            tracker.apply(key, isJapaneseInput: true, settings: settings)
        }
        return tracker.state
    }

    @Test("変換候補が出ているときのReturnは候補を閉じるだけで、2回目で確定する")
    func returnClosesCandidates() {
        #expect(state(typedThen: [.space, .commit]) == .composing)
        #expect(state(typedThen: [.space, .space, .commit]) == .composing)
        #expect(state(typedThen: [.space, .commit, .commit]) == .idle)
    }

    @Test("閉じた候補をSpaceで出し直すと、また2回要る")
    func reopeningCandidates() {
        #expect(state(typedThen: [.space, .commit, .space, .commit]) == .composing)
        #expect(state(typedThen: [.space, .commit, .space, .commit, .commit]) == .idle)
    }

    @Test("候補を選ぶキーでは、候補は出たまま")
    func movingCandidates() {
        #expect(state(typedThen: [.space, .candidateMove, .commit]) == .composing)
        #expect(state(typedThen: [.space, .candidateMove, .candidateMove, .commit, .commit]) == .idle)
    }

    @Test(
        "文字・Backspace・Escで候補は閉じるので、Returnで確定する",
        arguments: [
            KeyKind.letter("a"), .character, .keypad, .keypadCandidate, .backspace, .escape,
        ])
    func closingCandidates(key: KeyKind) {
        var tracker = CompositionTracker()
        for key in [.letter("k"), .letter("a"), .letter("k"), .letter("i"), .space, key, .commit] as [KeyKind] {
            tracker.apply(key, isJapaneseInput: true)
        }
        #expect(tracker.state == .idle)
    }

    @Test("文節の移動などを挟んだReturnは、これまでどおり確定とみなす")
    func returnAfterOtherKey() {
        #expect(state(typedThen: [.space, .other, .commit]) == .idle)
        #expect(state(typedThen: [.other, .commit]) == .idle)
        #expect(state(typedThen: [.candidateMove, .commit]) == .idle)
    }

    @Test("文節の移動のあとにSpaceで候補を出すと、Returnは候補を閉じるだけ")
    func candidatesAfterOtherKey() {
        #expect(state(typedThen: [.space, .other, .space, .commit]) == .composing)
        #expect(state(typedThen: [.space, .other, .space, .commit, .commit]) == .idle)
    }

    @Test("Backspaceで一部を消してから変換しても、Returnは候補を閉じるだけ")
    func candidatesAfterBackspace() {
        var tracker = CompositionTracker()
        for key in [.letter("k"), .letter("a"), .letter("i"), .backspace, .space, .commit] as [KeyKind] {
            tracker.apply(key, isJapaneseInput: true)
        }
        #expect(tracker.state != .idle)
        tracker.apply(.commit, isJapaneseInput: true)
        #expect(tracker.state == .idle)
    }

    @Test("何が未確定か分からないときのSpaceとReturnは、これまでどおり確定とみなす")
    func returnWhileUnknown() {
        #expect(state(typedThen: [.delete, .space, .commit]) == .idle)
        var tracker = CompositionTracker()
        tracker.invalidate()
        for key in [.space, .commit] as [KeyKind] {
            tracker.apply(key, isJapaneseInput: true)
        }
        #expect(tracker.state == .idle)
    }

    @Test("Shift+Return・⌃Mも、候補が出ているときは閉じるだけ")
    func alternateCommit() {
        #expect(state(typedThen: [.space, .alternateCommit]) == .composing)
        #expect(state(typedThen: [.space, .alternateCommit, .alternateCommit]) == .idle)
        #expect(state(typedThen: [.space, .commit, .alternateCommit]) == .idle)
    }

    @Test("文節の移動などを挟んだShift+Returnは、1回目は判定できない")
    func alternateCommitAfterOtherKey() {
        #expect(state(typedThen: [.other, .alternateCommit]) == .unknown)
        #expect(state(typedThen: [.other, .alternateCommit, .alternateCommit]) == .idle)
    }
}

extension CompositionTrackerReturnTests {
    @Test("ライブ変換オフでは、1回目のSpaceは変換だけで候補を出さないので、Returnで確定する")
    func liveConversionOff() {
        #expect(state(typedThen: [.space, .commit], settings: Self.liveOff) == .idle)
        #expect(state(typedThen: [.space, .space, .commit], settings: Self.liveOff) == .composing)
        #expect(state(typedThen: [.space, .space, .commit, .commit], settings: Self.liveOff) == .idle)
        #expect(state(typedThen: [.space, .space, .commit, .space, .commit], settings: Self.liveOff) == .composing)
        #expect(state(typedThen: [.other, .space, .commit], settings: Self.liveOff) == .idle)
    }

    @Test("Windows風では、候補が出ていてもReturnで確定する")
    func windowsStyle() {
        #expect(state(typedThen: [.space, .commit], settings: Self.windowsStyle) == .idle)
        #expect(state(typedThen: [.space, .space, .candidateMove, .commit], settings: Self.windowsStyle) == .idle)
        #expect(state(typedThen: [.space, .alternateCommit], settings: Self.windowsStyle) == .idle)
    }

    @Test("Windows風では、変換後のBackspaceとEscが変換の取り消しに使われるので、数えない")
    func windowsStyleCancel() {
        let backspaces: [KeyKind] = Array(repeating: .backspace, count: 5)
        #expect(state(typedThen: [.space] + backspaces, settings: Self.windowsStyle) == .unknown)
        #expect(state(typedThen: [.space, .escape, .escape], settings: Self.windowsStyle) == .unknown)
        #expect(state(typedThen: [.backspace], settings: Self.windowsStyle) == .idle)
        #expect(state(typedThen: [.escape, .escape], settings: Self.windowsStyle) == .idle)
    }
}
