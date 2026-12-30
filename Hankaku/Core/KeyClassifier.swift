/// キーイベントの修飾キー。CoreGraphicsの`CGEventFlags`から必要なものだけを写す。
///
/// CoreGraphicsから切り離しておくと、テストでイベントを組み立てやすい。
nonisolated struct KeyModifiers: OptionSet, Sendable {
    let rawValue: UInt8

    static let shift = KeyModifiers(rawValue: 1 << 0)
    static let control = KeyModifiers(rawValue: 1 << 1)
    static let option = KeyModifiers(rawValue: 1 << 2)
    static let command = KeyModifiers(rawValue: 1 << 3)
    /// fnキー。矢印キーやファンクションキーにも立つ
    static let function = KeyModifiers(rawValue: 1 << 4)
}

/// 変換状態の推定とSpaceの扱いを決めるうえで区別するキーの種類。
nonisolated enum KeyKind: Equatable, Sendable {
    /// 単独、またはShiftと押したSpace。入れ替えの対象
    case space
    /// 未確定文字を作る英字。ローマ字入力ではかなの綴りになる
    case letter(Character)
    /// 未確定文字を作る、英字以外の文字キー（数字・記号・⌥と打つ文字）
    case character
    /// 修飾キーなしのテンキーの0と記号。未確定文字がなければ、未確定文字にならずそのまま入る
    case keypad
    /// 修飾キーなしのテンキーの1〜9。0と同じだが、変換候補の番号にもなる
    case keypadCandidate
    /// 下の矢印・PageUp・PageDown・Tab・⌃N。変換候補を出す、または送る
    case candidateMove
    /// 上の矢印・Shift+Tab・⌃P。変換候補を出す、または戻す。予測候補が出ていれば、それを選ぶ
    case candidateMoveBack
    /// 左右の矢印（Shiftつきを含む）。文節を移る、または文節の長さを変える
    case segmentMove
    /// 修飾キーなしのReturn / Enter。未確定文字を確定するが、変換候補が出ている間は候補を閉じるだけ
    case commit
    /// Returnの代わりになるShift+Return / Enterと⌃M
    case alternateCommit
    /// ⌘・⌃・⌥のどれかが付いたReturn / Enter。確定しないが、アプリの側で確定することがある
    case uncertainCommit
    case escape
    /// 修飾キーなしのBackspaceと⌃H。未確定文字の読みの最後の1文字を消す
    case backspace
    /// 修飾キーつきのBackspaceと、前方へのDelete。何文字消すか分からない
    case delete
    /// 上のどれでもないキー（ショートカットなど）
    case other
}

/// キーコード・修飾キー・文字からキーの種類を決める。
nonisolated enum KeyClassifier {
    /// Spaceの仮想キーコード（Carbon.HIToolboxの`kVK_Space`）
    static let spaceKeyCode: Int64 = 49

    // 仮想キーコード（Carbon.HIToolboxの`kVK_*`と同じ値）
    private static let returnKeyCode: Int64 = 36
    private static let keypadEnterKeyCode: Int64 = 76
    private static let escapeKeyCode: Int64 = 53
    private static let deleteKeyCode: Int64 = 51
    private static let forwardDeleteKeyCode: Int64 = 117
    /// 英数キー（`kVK_JIS_Eisu`）
    private static let eisuKeyCode: Int64 = 102
    /// かなキー（`kVK_JIS_Kana`）
    private static let kanaKeyCode: Int64 = 104
    /// テンキーの0と、. * + / - = ,（,はJIS配列のテンキー）
    private static let keypadKeyCodes: Set<Int64> = [82, 65, 67, 69, 75, 78, 81, 95]
    /// テンキーの1〜9
    private static let keypadCandidateKeyCodes: Set<Int64> = [83, 84, 85, 86, 87, 88, 89, 91, 92]
    /// 変換の操作に使うキー（⌘・⌃・⌥と押したときは、ほかの操作）
    private static let conversionKeys: [Int64: KeyKind] = [
        125: .candidateMove,  // 下
        116: .candidateMove,  // PageUp
        121: .candidateMove,  // PageDown
        tabKeyCode: .candidateMove,
        126: .candidateMoveBack,  // 上
        123: .segmentMove,  // 左
        124: .segmentMove,  // 右
    ]
    private static let tabKeyCode: Int64 = 48

    /// これが1つでも付いたSpaceは入れ替えない。
    /// ⌘Space・⌃Space・⌥Spaceは、Spotlightや入力ソースの切り替えなどに使われる。
    private static let spaceBlockingModifiers: KeyModifiers = [.control, .option, .command, .function]

    /// これが1つでも付いたReturn / Enterでは、IMEは未確定文字を確定しない（2026-11-24の検証）。
    /// 送信などに使うアプリが確定することはある。候補を選ぶキーも、これが付くとほかの操作になる。
    private static let shortcutModifiers: KeyModifiers = [.control, .option, .command]

    /// これが1つでも付いたBackspaceは、最後の1文字の削除にならない。
    private static let backspaceModifiers: KeyModifiers = [.shift, .control, .option, .command]

    /// 付いていると文字を入力しない修飾キー（ショートカット・矢印キーなど）
    private static let nonTypingModifiers: KeyModifiers = [.control, .command, .function]

    static func classify(keyCode: Int64, modifiers: KeyModifiers, characters: String) -> KeyKind {
        switch keyCode {
        case spaceKeyCode:
            return modifiers.isDisjoint(with: spaceBlockingModifiers) ? .space : .other
        case returnKeyCode, keypadEnterKeyCode:
            return classifyReturn(modifiers: modifiers)
        case escapeKeyCode:
            return .escape
        case deleteKeyCode:
            return modifiers.isDisjoint(with: backspaceModifiers) ? .backspace : .delete
        case forwardDeleteKeyCode:
            return .delete
        case _ where keypadKeyCodes.contains(keyCode) && modifiers.isEmpty:
            return .keypad
        case _ where keypadCandidateKeyCodes.contains(keyCode) && modifiers.isEmpty:
            return .keypadCandidate
        case _ where conversionKeys[keyCode] != nil:
            return classifyConversionKey(keyCode: keyCode, modifiers: modifiers)
        case eisuKeyCode, kanaKeyCode:
            // 入力ソースを切り替えるだけで文字は打たない。キーダウンの文字列が空白（" "）なので、
            // 明示しないと文字キーになる（Phase 0のログ）。
            return .other
        default:
            return classifyTyping(modifiers: modifiers, characters: characters)
        }
    }

    /// 日本語に切り替えるかなキーか。⌘・⌃・⌥と押したときは、ほかの操作とみなす。
    static func isKanaKey(keyCode: Int64, modifiers: KeyModifiers) -> Bool {
        keyCode == kanaKeyCode && modifiers.isDisjoint(with: shortcutModifiers)
    }

    private static func classifyConversionKey(keyCode: Int64, modifiers: KeyModifiers) -> KeyKind {
        guard let kind = conversionKeys[keyCode], modifiers.isDisjoint(with: shortcutModifiers) else { return .other }
        return keyCode == tabKeyCode && modifiers.contains(.shift) ? .candidateMoveBack : kind
    }

    private static func classifyReturn(modifiers: KeyModifiers) -> KeyKind {
        guard modifiers.isDisjoint(with: shortcutModifiers) else { return .uncertainCommit }
        return modifiers.contains(.shift) ? .alternateCommit : .commit
    }

    private static func classifyTyping(modifiers: KeyModifiers, characters: String) -> KeyKind {
        if modifiers == .control {
            return classifyControl(characters: characters)
        }
        guard typesCharacter(modifiers: modifiers, characters: characters) else { return .other }
        guard let letter = characters.first, characters.count == 1, letter.isASCII, letter.isLetter,
            !modifiers.contains(.option)
        else { return .character }
        return .letter(letter)
    }

    /// ⌃だけが付いたキー。文字は、制御文字のことも元の英字のこともある。
    private static func classifyControl(characters: String) -> KeyKind {
        switch characters {
        case "\r", "m", "M":
            return .alternateCommit
        case "\u{8}", "h", "H":
            return .backspace
        case "\u{E}", "n", "N":
            return .candidateMove
        case "\u{10}", "p", "P":
            return .candidateMoveBack
        default:
            return .other
        }
    }

    private static func typesCharacter(modifiers: KeyModifiers, characters: String) -> Bool {
        guard modifiers.isDisjoint(with: nonTypingModifiers), !characters.isEmpty else { return false }
        // 矢印キーやファンクションキーは私用領域の文字（U+F700〜）を返すので除く。
        return characters.unicodeScalars.allSatisfy { scalar in
            let category = scalar.properties.generalCategory
            return category != .control && category != .privateUse
        }
    }
}
