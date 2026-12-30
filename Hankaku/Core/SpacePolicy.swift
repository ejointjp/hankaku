/// Spaceのキーイベントに対する処理。
nonisolated enum SpaceAction: Equatable, Sendable {
    /// 何もしない。IMEにそのまま渡す
    case passThrough
    /// 半角スペース（U+0020）の文字に差し替えてIMEに渡す（設計書の方式B）
    case insertHalfWidthSpace
}

/// Spaceをどう扱うかを決める。
nonisolated enum SpacePolicy {

    /// キー履歴の推定とAXの照会結果から、実際に使う変換状態を決める。
    ///
    /// AXの照会は遅いので、`markedText`はキー履歴で変換中と分かっていないときだけ呼ぶ。
    /// `markedText`は未確定文字があればtrue、なければfalse、判定できなければnilを返す。
    static func effectiveState(heuristic: CompositionState, markedText: () -> Bool?) -> CompositionState {
        guard heuristic != .composing else { return .composing }
        switch markedText() {
        case true?:
            return .composing
        case false?:
            return .idle
        case nil:
            return heuristic
        }
    }

    /// 未確定文字がないと判断できたApple標準IMEのときだけ差し替える。それ以外は素通し。
    ///
    /// 標準IMEは日本語の直後のSpaceと、英数字の直後のShift+Spaceで全角スペースを入れる
    /// （Phase 0で確認）。shiftフラグを反転するだけ（方式A）では片方しか直らないので、
    /// どちらのキーでも、入れる文字そのものを半角スペースにする。
    /// 全角スペースはキーボードからは入れない。
    static func action(source: InputSourceKind, state: CompositionState) -> SpaceAction {
        guard state == .idle else { return .passThrough }
        switch source {
        case .appleJapanese, .appleJapaneseKana:
            return .insertHalfWidthSpace
        case .roman, .other:
            return .passThrough
        }
    }
}
