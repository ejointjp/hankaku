import Testing

@testable import Hankaku

@Suite("KeyClassifier")
struct KeyClassifierTests {

    @Test("修飾キーなしのSpaceは入れ替えの対象")
    func plainSpace() {
        #expect(KeyClassifier.classify(keyCode: 49, modifiers: [], characters: " ") == .space)
    }

    @Test("Shift+Spaceも入れ替えの対象")
    func shiftSpace() {
        #expect(KeyClassifier.classify(keyCode: 49, modifiers: .shift, characters: " ") == .space)
    }

    @Test(
        "⌘・⌃・⌥・fnが付いたSpaceは対象外",
        arguments: [KeyModifiers.command, .control, .option, .function, [.shift, .command]]
    )
    func spaceWithShortcutModifier(modifiers: KeyModifiers) {
        #expect(KeyClassifier.classify(keyCode: 49, modifiers: modifiers, characters: " ") == .other)
    }

    @Test("ReturnとテンキーのEnterは確定")
    func commitKeys() {
        #expect(KeyClassifier.classify(keyCode: 36, modifiers: [], characters: "\r") == .commit)
        #expect(KeyClassifier.classify(keyCode: 76, modifiers: [], characters: "\u{3}") == .commit)
    }

    // 2026-11-24の検証で、Shift+Return・Shift+Enterが未確定文字を確定することを確かめた。
    @Test("Shift+ReturnとShift+Enterは、Returnの代わりの確定")
    func shiftCommitKeys() {
        #expect(KeyClassifier.classify(keyCode: 36, modifiers: .shift, characters: "\r") == .alternateCommit)
        #expect(KeyClassifier.classify(keyCode: 76, modifiers: .shift, characters: "\u{3}") == .alternateCommit)
    }

    @Test(
        "⌘・⌃・⌥が付いたReturn・Enterは、確定するか分からない",
        arguments: [
            (Int64(36), KeyModifiers.command, "\r"),
            (36, .control, "\r"),
            (36, .option, "\r"),
            (36, [.shift, .command], "\r"),
            (76, .option, "\u{3}"),
            (76, .command, "\u{3}"),
        ] as [(Int64, KeyModifiers, String)]
    )
    func uncertainCommitKeys(keyCode: Int64, modifiers: KeyModifiers, characters: String) {
        let kind = KeyClassifier.classify(keyCode: keyCode, modifiers: modifiers, characters: characters)
        #expect(kind == .uncertainCommit)
    }

    @Test("fnだけが付いたReturn・Enterは確定のまま")
    func commitWithFunction() {
        #expect(KeyClassifier.classify(keyCode: 36, modifiers: .function, characters: "\r") == .commit)
        #expect(KeyClassifier.classify(keyCode: 76, modifiers: .function, characters: "\u{3}") == .commit)
    }

    @Test("Escは取り消し")
    func escape() {
        #expect(KeyClassifier.classify(keyCode: 53, modifiers: [], characters: "\u{1B}") == .escape)
    }

    @Test("⌘や⌃との組み合わせは文字を入力しない")
    func shortcuts() {
        #expect(KeyClassifier.classify(keyCode: 0, modifiers: .command, characters: "a") == .other)
        #expect(KeyClassifier.classify(keyCode: 0, modifiers: .control, characters: "\u{1}") == .other)
    }

    // Phase 0のログでは、英数・かなキーのキーダウンの文字列は空白（" "）だった。
    @Test("英数キー・かなキーは文字キーではない", arguments: [Int64(102), 104])
    func inputSourceKeys(keyCode: Int64) {
        #expect(KeyClassifier.classify(keyCode: keyCode, modifiers: [], characters: " ") == .other)
    }

    @Test("修飾キー単体やファンクションキーは文字キーではない")
    func nonCharacterKeys() {
        #expect(KeyClassifier.classify(keyCode: 109, modifiers: .function, characters: "\u{F70D}") == .other)
        #expect(KeyClassifier.classify(keyCode: 56, modifiers: .shift, characters: "") == .other)
    }
}

// SwiftLintのtype_body_length（100行）に収めるため、削除・文字・テンキー・⌃つきのキーのテストは拡張に分ける。
extension KeyClassifierTests {
    @Test("修飾キーなしのBackspaceは、最後の1文字の削除")
    func backspace() {
        #expect(KeyClassifier.classify(keyCode: 51, modifiers: [], characters: "\u{7F}") == .backspace)
    }

    @Test(
        "修飾キーつきのBackspaceと、前方へのDeleteは、何文字消すか分からない削除",
        arguments: [
            (Int64(51), KeyModifiers.option, "\u{7F}"),
            (51, .command, "\u{7F}"),
            (51, .control, "\u{7F}"),
            (51, .shift, "\u{7F}"),
            (117, .function, "\u{F728}"),
        ] as [(Int64, KeyModifiers, String)]
    )
    func deleteKeys(keyCode: Int64, modifiers: KeyModifiers, characters: String) {
        let kind = KeyClassifier.classify(keyCode: keyCode, modifiers: modifiers, characters: characters)
        #expect(kind == .delete)
    }

    @Test("英字は、ローマ字になりうる文字キー")
    func letterKeys() {
        #expect(KeyClassifier.classify(keyCode: 0, modifiers: [], characters: "a") == .letter("a"))
        #expect(KeyClassifier.classify(keyCode: 0, modifiers: .shift, characters: "A") == .letter("A"))
    }

    @Test("数字・記号と、⌥と打つ文字は、ローマ字にならない文字キー")
    func characterKeys() {
        #expect(KeyClassifier.classify(keyCode: 18, modifiers: [], characters: "1") == .character)
        #expect(KeyClassifier.classify(keyCode: 27, modifiers: .shift, characters: "_") == .character)
        #expect(KeyClassifier.classify(keyCode: 5, modifiers: .option, characters: "©") == .character)
        #expect(KeyClassifier.classify(keyCode: 5, modifiers: .option, characters: "g") == .character)
    }

    @Test("テンキーの0と記号は、文字キーと区別する", arguments: [Int64(82), 65, 67, 69, 75, 78, 81, 95])
    func keypadKeys(keyCode: Int64) {
        #expect(KeyClassifier.classify(keyCode: keyCode, modifiers: [], characters: "0") == .keypad)
    }

    @Test("テンキーの1〜9は、候補の番号にもなるキー", arguments: [Int64(83), 84, 85, 86, 87, 88, 89, 91, 92])
    func keypadCandidateKeys(keyCode: Int64) {
        #expect(KeyClassifier.classify(keyCode: keyCode, modifiers: [], characters: "1") == .keypadCandidate)
    }

    @Test(
        "下の矢印・PageUp・PageDown・Tabは候補を出す・送るキー、上の矢印・Shift+Tabは戻すキー、左右の矢印は文節のキー",
        arguments: [
            (Int64(125), KeyModifiers.function, KeyKind.candidateMove),
            (116, .function, .candidateMove),
            (121, .function, .candidateMove),
            (48, [], .candidateMove),
            (126, .function, .candidateMoveBack),
            (48, .shift, .candidateMoveBack),
            (123, .function, .segmentMove),
            (124, .function, .segmentMove),
            (123, [.function, .shift], .segmentMove),
            (124, [], .segmentMove),
        ] as [(Int64, KeyModifiers, KeyKind)]
    )
    func conversionKeys(keyCode: Int64, modifiers: KeyModifiers, expected: KeyKind) {
        #expect(KeyClassifier.classify(keyCode: keyCode, modifiers: modifiers, characters: "\u{F701}") == expected)
    }

    @Test("⌘・⌃・⌥の付いた矢印・Tabは、ほかの操作", arguments: [Int64(125), 126, 123, 124, 116, 121, 48])
    func conversionKeysWithShortcut(keyCode: Int64) {
        for modifiers in [KeyModifiers.command, .option, .control] {
            #expect(KeyClassifier.classify(keyCode: keyCode, modifiers: modifiers, characters: "\u{F701}") == .other)
        }
    }

    @Test(
        "⌃Nは候補を送るキー、⌃Pは戻すキー",
        arguments: [
            (Int64(45), "\u{E}", KeyKind.candidateMove), (45, "n", .candidateMove),
            (35, "\u{10}", .candidateMoveBack), (35, "P", .candidateMoveBack),
        ] as [(Int64, String, KeyKind)]
    )
    func controlCandidateMove(keyCode: Int64, characters: String, expected: KeyKind) {
        #expect(KeyClassifier.classify(keyCode: keyCode, modifiers: .control, characters: characters) == expected)
    }

    @Test("Shiftつきのテンキーの数字は、未確定文字になるので文字キー")
    func shiftKeypadDigit() {
        #expect(KeyClassifier.classify(keyCode: 83, modifiers: .shift, characters: "1") == .character)
    }

    // ⌃の付いたキーの文字は、制御文字のこともあれば、元の英字のこともある。
    @Test("⌃Mも、Returnの代わりの確定", arguments: ["\r", "m", "M"])
    func controlM(characters: String) {
        #expect(KeyClassifier.classify(keyCode: 46, modifiers: .control, characters: characters) == .alternateCommit)
    }

    @Test("⌃HはBackspaceと同じ", arguments: ["\u{8}", "h", "H"])
    func controlH(characters: String) {
        #expect(KeyClassifier.classify(keyCode: 4, modifiers: .control, characters: characters) == .backspace)
    }

    @Test("⌃以外の修飾キーも付いたM・Hは、ショートカット")
    func controlWithOtherModifiers() {
        #expect(KeyClassifier.classify(keyCode: 46, modifiers: [.control, .command], characters: "\r") == .other)
        #expect(KeyClassifier.classify(keyCode: 4, modifiers: [.control, .option], characters: "\u{8}") == .other)
        #expect(KeyClassifier.classify(keyCode: 46, modifiers: .command, characters: "m") == .other)
    }

    @Test("かなキー。Shiftつきはカタカナへの切り替え")
    func kanaKey() {
        #expect(KeyClassifier.isKanaKey(keyCode: 104, modifiers: []))
        #expect(KeyClassifier.isKanaKey(keyCode: 104, modifiers: .shift))
        #expect(!KeyClassifier.isKanaKey(keyCode: 104, modifiers: .command))
        #expect(!KeyClassifier.isKanaKey(keyCode: 104, modifiers: .control))
        #expect(!KeyClassifier.isKanaKey(keyCode: 104, modifiers: .option))
        #expect(!KeyClassifier.isKanaKey(keyCode: 102, modifiers: []))
    }
}
