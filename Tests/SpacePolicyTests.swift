import Testing

@testable import Hankaku

@Suite("SpacePolicy")
struct SpacePolicyTests {

    @Test("キー履歴で変換中ならAXに照会しない")
    func composingSkipsProbe() {
        var probed = false
        let state = SpacePolicy.effectiveState(heuristic: .composing) {
            probed = true
            return false
        }
        #expect(state == .composing)
        #expect(!probed)
    }

    @Test(
        "AXで判定できればその結果を使う",
        arguments: [
            (CompositionState.idle, true, CompositionState.composing),
            (.idle, false, .idle),
            (.unknown, true, .composing),
            (.unknown, false, .idle),
        ]
    )
    func probeResult(heuristic: CompositionState, marked: Bool, expected: CompositionState) {
        #expect(SpacePolicy.effectiveState(heuristic: heuristic) { marked } == expected)
    }

    @Test("AXで判定できなければキー履歴の推定を使う", arguments: [CompositionState.idle, .unknown])
    func probeUnavailable(heuristic: CompositionState) {
        #expect(SpacePolicy.effectiveState(heuristic: heuristic) { nil } == heuristic)
    }

    @Test("未確定文字がないApple標準IMEでは半角スペースに差し替える")
    func appleIdle() {
        #expect(SpacePolicy.action(source: .appleJapanese, state: .idle) == .insertHalfWidthSpace)
        #expect(SpacePolicy.action(source: .appleJapaneseKana, state: .idle) == .insertHalfWidthSpace)
    }

    @Test(
        "変換中・判定不能・対象外の入力ソースは素通し",
        arguments: [
            (InputSourceKind.appleJapanese, CompositionState.composing),
            (.appleJapanese, .unknown),
            (.appleJapaneseKana, .composing),
            (.appleJapaneseKana, .unknown),
            (.roman, .idle),
            (.other, .idle),
        ]
    )
    func passThrough(source: InputSourceKind, state: CompositionState) {
        #expect(SpacePolicy.action(source: source, state: state) == .passThrough)
    }
}
