/// 未確定文字があるかどうかの推定。
nonisolated enum CompositionState: Equatable, Sendable {
    /// 未確定文字がない。Spaceを入れ替えてよい
    case idle
    /// 未確定文字がある。Spaceは変換に使われる
    case composing
    /// 判定できない。素通しする
    case unknown
}

/// キー履歴から「未確定文字があるか」を推定するステートマシン。
///
/// 他アプリの未確定文字を直接知る汎用のAPIはないので、IMEに届くキーの並びから推定する。
/// 迷う場面（何文字残っているか分からない削除など）は`unknown`にして、呼び出し側に素通しさせる。
nonisolated struct CompositionTracker: Sendable {
    /// 変換がどこまで進んでいるか。Returnで確定するか、候補を閉じるだけかが変わる。
    private enum Conversion {
        /// 入力中（ライブ変換や予測候補の表示を含む）。Returnで確定する
        case typing
        /// 変換したが、候補は出ていない。Returnで確定する
        case converted
        /// Spaceで変換した。変換候補が出ていれば、Returnは候補を閉じるだけ。「。」や大文字の語などでは出ない
        case candidates
        /// 矢印などで変換を操作した。変換候補が出ていれば、Returnは候補を閉じるだけ
        case askWindow
        /// 入力中にショートカットなどを挟んだ。Returnで確定するとみなす
        case unsure
    }

    private(set) var state: CompositionState = .idle
    /// 未確定文字の読みの長さ。カーソルの移動などで数えられなくなったら、確定するまでnil
    private var reading: ReadingLength? = ReadingLength()
    private var conversion = Conversion.typing
    /// 変換候補が出ずに、空白を足しただけかもしれないSpaceの数
    private var pendingSpaces = 0
    /// 変換してから打ち足したか。変換した部分と打ち足した部分を、Escは別々に戻す
    private var hasConvertedPart = false
    /// 直前のキーがEscのとき、あと何回続ければ未確定文字がなくなるか
    private var escapesLeft: Int?

    /// `isCandidateWindowVisible`は、候補（変換候補か予測候補）のウインドウが出ているかを返す。
    /// 分からなければnil。必要なときだけ呼ばれる。
    mutating func apply(
        _ key: KeyKind,
        isJapaneseInput: Bool,
        isRomajiTyping: Bool = true,
        settings: JapaneseInputSettings = JapaneseInputSettings(),
        isCandidateWindowVisible: () -> Bool? = { nil }
    ) {
        let escapes = escapesLeft
        escapesLeft = nil
        switch key {
        case .letter, .character:
            type(key, isJapaneseInput: isJapaneseInput, isRomajiTyping: isRomajiTyping)
        default:
            // 未確定文字がなければ消すもの・確定するものもない。テンキーの文字もそのまま入る。
            guard state != .idle else { return }
            switch key {
            case .commit, .alternateCommit:
                commit(key, settings: settings, isCandidateWindowVisible: isCandidateWindowVisible)
            case .candidateMove, .candidateMoveBack, .segmentMove:
                operate(key, settings: settings, isCandidateWindowVisible: isCandidateWindowVisible)
            case .escape:
                cancel(escapesLeft: escapes, isCandidateWindowVisible: isCandidateWindowVisible)
            default:
                edit(key, settings: settings, isCandidateWindowVisible: isCandidateWindowVisible)
            }
        }
    }

    /// マウスクリック・アプリの切り替え・入力ソースの変更。どれも未確定文字を確定させる。
    mutating func reset() {
        self = CompositionTracker()
    }

    /// キーを見逃したとき（タップが無効になっていた間など）。それまでの推定は使えない。
    mutating func invalidate() {
        reset()
        state = .unknown
        forgetReading()
    }

    /// AXで未確定文字の有無が分かったときに、推定を上書きする。
    mutating func resolve(hasMarkedText: Bool) {
        reset()
        guard hasMarkedText else { return }
        state = .composing
        forgetReading()
    }
}

// SwiftLintのtype_body_length（100行）に収めるため、キーごとの処理は拡張に分ける。
nonisolated extension CompositionTracker {
    private mutating func type(_ key: KeyKind, isJapaneseInput: Bool, isRomajiTyping: Bool) {
        guard isJapaneseInput else {
            reset()
            return
        }
        state = .composing
        startTyping()
        if case .letter(let letter) = key {
            reading?.type(letter, isRomajiTyping: isRomajiTyping)
        } else {
            reading?.typeSymbol()
        }
    }

    /// 確定・変換の操作・Esc以外のキー。
    private mutating func edit(
        _ key: KeyKind,
        settings: JapaneseInputSettings,
        isCandidateWindowVisible: () -> Bool?
    ) {
        switch key {
        case .keypad:
            let mayShowCandidates = conversion == .candidates || conversion == .askWindow
            if mayShowCandidates, isCandidateWindowVisible() == true {
                // 確定してから、そのまま入る。
                reset()
            } else {
                typeKeypad()
            }
        case .keypadCandidate:
            typeKeypad()
        case .space:
            convert(settings: settings)
        case .backspace:
            if pendingSpaces > 0 {
                settleSpaces(areInserted: isCandidateWindowVisible() != true)
            }
            deleteLast()
        case .delete, .uncertainCommit:
            state = .unknown
            forgetReading()
        default:
            forgetReading()
        }
    }

    private mutating func typeKeypad() {
        startTyping()
        reading?.typeSymbol()
    }

    /// 文字を打つと、変換候補は閉じる。
    private mutating func startTyping() {
        if conversion != .typing {
            hasConvertedPart = true
        }
        conversion = .typing
        settleSpaces(areInserted: true)
    }

    /// 何が未確定で、どこまで変換したかが分からなくなった。
    private mutating func forgetReading() {
        reading = nil
        pendingSpaces = 0
        switch conversion {
        case .converted, .candidates, .askWindow:
            conversion = .askWindow
        case .typing, .unsure:
            conversion = .unsure
        }
    }

    /// 変換のSpaceが空白を足したものかどうかを決めて、読みの長さに反映する。
    private mutating func settleSpaces(areInserted: Bool) {
        if areInserted {
            for _ in 0..<pendingSpaces {
                reading?.typeSymbol()
            }
        }
        pendingSpaces = 0
    }

    /// Backspaceは、変換候補が出ていても、読みの最後の1文字を消して変換前に戻す。
    private mutating func deleteLast() {
        state = .unknown
        conversion = .typing
        reading?.deleteLast()
        if reading?.value == 0 {
            reset()
        }
    }

    /// 変換のSpace。ライブ変換オンではすぐに、オフでは2回目から候補が出る。
    private mutating func convert(settings: JapaneseInputSettings) {
        pendingSpaces += 1
        if settings.isWindowsStyle {
            // 変換したあとのBackspaceとEscは、文節ごとの変換の取り消しに使われる。
            forgetReading()
        } else if state == .unknown, reading == nil {
            conversion = .askWindow
        } else if settings.isLiveConversion {
            conversion = .candidates
        } else {
            switch conversion {
            case .typing:
                conversion = .converted
            case .converted, .candidates:
                conversion = .candidates
            case .askWindow, .unsure:
                conversion = .askWindow
            }
        }
    }

    /// 矢印やTabなどの、変換の操作。
    private mutating func operate(
        _ key: KeyKind,
        settings: JapaneseInputSettings,
        isCandidateWindowVisible: () -> Bool?
    ) {
        if settings.isWindowsStyle {
            forgetReading()
            return
        }
        // 候補を選んでいる間は、選んでいる候補が変わるだけ。
        if key != .segmentMove, conversion == .candidates { return }
        let wasTyping = conversion == .typing || conversion == .unsure
        reading = nil
        if key == .candidateMoveBack, wasTyping, isCandidateWindowVisible() == true {
            // 入力中に出ていたのは予測候補。それを選ぶだけで、変換候補は出ない。
            return
        }
        // ライブ変換オフの入力中は、カーソルの移動や予測候補の選択に使われ、Returnで確定する。
        conversion = settings.isLiveConversion || !wasTyping ? .askWindow : .unsure
    }

    private mutating func commit(
        _ key: KeyKind,
        settings: JapaneseInputSettings,
        isCandidateWindowVisible: () -> Bool?
    ) {
        if settings.isWindowsStyle {
            reset()
            return
        }
        switch conversion {
        case .candidates, .askWindow:
            closeOrCommit(key, isCandidateWindowVisible: isCandidateWindowVisible())
        case .unsure:
            assumeCommitted(key)
        case .typing, .converted:
            reset()
        }
    }

    private mutating func closeOrCommit(_ key: KeyKind, isCandidateWindowVisible: Bool?) {
        switch isCandidateWindowVisible {
        case true?:
            closeCandidates()
        case false?:
            reset()
        case nil where conversion == .candidates:
            conversion = .converted
        case nil:
            assumeCommitted(key)
        }
    }

    /// 候補を閉じただけ。次のReturnで確定する。
    private mutating func closeCandidates() {
        conversion = .converted
        settleSpaces(areInserted: false)
    }

    /// 確定したか分からないとき。Returnは確定したとみなし、Shift+Returnなどは判定できないものとする。
    private mutating func assumeCommitted(_ key: KeyKind) {
        guard key == .alternateCommit else {
            reset()
            return
        }
        state = .unknown
        reading = nil
        conversion = .converted
    }

    private mutating func cancel(escapesLeft: Int?, isCandidateWindowVisible: () -> Bool?) {
        if pendingSpaces > 0, reading != nil {
            let isVisible = isCandidateWindowVisible() == true
            settleSpaces(areInserted: !isVisible)
            if !isVisible {
                conversion = .typing
            }
        }
        let needed = escapesLeft ?? escapesNeeded
        state = .unknown
        conversion = .typing
        guard let needed else { return }
        if needed > 1 {
            self.escapesLeft = needed - 1
        } else {
            reset()
        }
    }

    /// Escを何回続ければ未確定文字がなくなるか。分からなければnil。
    ///
    /// 変換候補が出ていれば、1回目で変換前の読みに戻り、2回目で消える。ライブ変換では、変換した部分を
    /// 後ろから1つずつ戻す。ふつうの綴りで5文字までの読みは2回で消えた（2026-11-24の検証）。それ以外は
    /// 何回かかるか分からないが、読みの長さより多く続ければ必ず消える。
    private var escapesNeeded: Int? {
        guard let reading else { return nil }
        let isShort = conversion == .candidates || reading.value <= 5
        return isShort && reading.isPlain && !hasConvertedPart ? 2 : reading.value + 1
    }
}
