/// Spaceを入れ替える対象かどうかから見た、入力ソースの種類。
///
/// Google日本語入力とATOKはPhase 2で足す。それまでは`other`として素通しする。
nonisolated enum InputSourceKind: Equatable, Sendable {
    /// Apple標準の日本語入力（ローマ字入力）の、かな系のモード（ひらがな・カタカナ・半角カナ）
    case appleJapanese
    /// Apple標準の日本語入力の、かな系のモードのうち、ローマ字入力と分からないもの（かな入力など）
    case appleJapaneseKana
    /// かなキーで日本語に切り替わる英字（英語などのキー配列と、Apple標準の英字モード）
    case roman
    /// 全角英字、他社のIME、判定できない入力ソース
    case other

    var isAppleJapanese: Bool {
        self == .appleJapanese || self == .appleJapaneseKana
    }

    private static let appleSourceIDPrefix = "com.apple.inputmethod.Kotoeri"
    private static let appleRomajiSourceIDPrefix = "com.apple.inputmethod.Kotoeri.RomajiTyping"

    /// Apple標準の日本語入力で、Spaceが全角スペースを入れるモード。
    /// 全角英字（FullWidthRoman）は意図して全角を打つモードなので含めない。
    private static let appleJapaneseModeIDs: Set<String> = [
        "com.apple.inputmethod.Japanese",
        "com.apple.inputmethod.Japanese.Katakana",
        "com.apple.inputmethod.Japanese.HalfWidthKana",
    ]

    private static let keyboardLayoutIDPrefix = "com.apple.keylayout."
    private static let appleRomanModeID = "com.apple.inputmethod.Roman"

    static func classify(sourceID: String?, modeID: String?) -> InputSourceKind {
        guard let sourceID else { return .other }
        if sourceID.hasPrefix(keyboardLayoutIDPrefix) {
            return .roman
        }
        guard sourceID.hasPrefix(appleSourceIDPrefix), let modeID else { return .other }
        if modeID == appleRomanModeID {
            return .roman
        }
        guard appleJapaneseModeIDs.contains(modeID) else { return .other }
        return sourceID.hasPrefix(appleRomajiSourceIDPrefix) ? .appleJapanese : .appleJapaneseKana
    }
}
