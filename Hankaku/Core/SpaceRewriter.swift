/// イベントタップから見たイベント。CGEventからSendableな値だけを取り出したもの。
nonisolated enum TapEvent: Equatable, Sendable {
    case keyDown(keyCode: Int64, modifiers: KeyModifiers, characters: String)
    case keyUp(keyCode: Int64)
    /// マウスボタン（左・右・その他）のdown
    case mouseDown
    /// OSが無効にしたタップを再有効化した。無効だった間のキーはタップに届いていない
    case tapResumed
}

/// イベントを順に受け取り、Spaceをどう扱うかを返す。
///
/// システム（CGEventTap・TIS・AX）に触らないので、イベント列を与えてテストできる。
nonisolated struct SpaceRewriter: Sendable {
    private(set) var tracker = CompositionTracker()
    /// 直前のSpaceのkeyDownに対する処理。対応するkeyUpにも同じ処理をする。
    private var pendingSpaceKeyUp = SpaceAction.passThrough
    /// 英字でかなキーを押した直後か。日本語に切り替わったという通知は、数十ミリ秒遅れて届く。
    /// 切り替わらなかったとしても、英字のSpaceを差し替えて入るのは同じ半角スペース。
    private var expectsJapanese = false

    /// `markedText`は未確定文字の有無をAXで照会する。必要なときだけ呼ばれる。
    mutating func handle(
        _ event: TapEvent,
        source: InputSourceKind,
        settings: JapaneseInputSettings = JapaneseInputSettings(),
        isCandidateWindowVisible: () -> Bool? = { nil },
        markedText: () -> Bool?
    ) -> SpaceAction {
        switch event {
        case .keyDown(let keyCode, let modifiers, let characters):
            let kind = KeyClassifier.classify(keyCode: keyCode, modifiers: modifiers, characters: characters)
            // Spaceの扱いは、Spaceを押す前の状態で決める。
            let action = kind == .space ? spaceAction(source: source, markedText: markedText) : .passThrough
            tracker.apply(
                kind,
                isJapaneseInput: source.isAppleJapanese,
                isRomajiTyping: source == .appleJapanese,
                settings: settings,
                isCandidateWindowVisible: isCandidateWindowVisible
            )
            if kind == .space {
                pendingSpaceKeyUp = action
            } else {
                expectsJapanese =
                    source == .roman && KeyClassifier.isKanaKey(keyCode: keyCode, modifiers: modifiers)
            }
            return action
        case .keyUp(let keyCode):
            guard keyCode == KeyClassifier.spaceKeyCode else { return .passThrough }
            defer { pendingSpaceKeyUp = .passThrough }
            return pendingSpaceKeyUp
        case .mouseDown:
            tracker.reset()
            expectsJapanese = false
            return .passThrough
        case .tapResumed:
            // 無効だった間に変換を始めていても分からないので、判定できない状態にする。
            tracker.invalidate()
            pendingSpaceKeyUp = .passThrough
            expectsJapanese = false
            return .passThrough
        }
    }

    /// アプリの切り替え・入力ソースの変更・タップの停止のとき。
    mutating func reset() {
        tracker.reset()
        pendingSpaceKeyUp = .passThrough
        expectsJapanese = false
    }

    private mutating func spaceAction(source: InputSourceKind, markedText: () -> Bool?) -> SpaceAction {
        // 英字からの切り替えなので、未確定文字はない。
        if source == .roman, expectsJapanese { return .insertHalfWidthSpace }
        // 対象外の入力ソースでは、遅いAXの照会をしない。
        guard source.isAppleJapanese else { return .passThrough }
        let state = SpacePolicy.effectiveState(heuristic: tracker.state, markedText: markedText)
        // 推定と違う結果になったのはAXで分かったときだけ。次の判断のために覚えておく。
        if state != tracker.state {
            tracker.resolve(hasMarkedText: state == .composing)
        }
        return SpacePolicy.action(source: source, state: state)
    }
}
