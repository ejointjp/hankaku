/// 未確定文字の読みの長さ（Backspaceを何回押せば空になるか）の見積もり。
///
/// Apple標準IMEは、変換や確定前の表示にかかわらず、Backspaceで読みの最後の1文字を消す
/// （2026-11-24の検証。docs/phase0-findings.md）。
///
/// 実際より短く見積もると、変換中のSpaceを差し替えてしまう。長いぶんには素通しするだけで済む。
/// そのため、かなの数が分からない綴りは打った数だけ数える（1打で増えるのは最大で1文字）。
///
/// 打った文字のうち覚えておくのは、まだかなになっていない子音だけ。ログには出さず、保存もしない。
nonisolated struct ReadingLength: Sendable {
    /// 打ち終わった文字の数
    private var settled = 0
    /// まだかなになっていない子音
    private var consonants = ""
    /// 大文字を打ったあとは、英字のまま入る
    private var isRoman = false
    /// ローマ字のふつうの綴りだけを打ったか
    private(set) var isPlain = true

    var value: Int { settled + consonants.count }

    /// 英字を打った。かな入力では、どのキーも1文字になる。
    mutating func type(_ letter: Character, isRomajiTyping: Bool) {
        if letter.isUppercase {
            isRoman = true
        }
        guard isRomajiTyping, !isRoman else {
            typeSymbol()
            return
        }
        if "aiueo".contains(letter) {
            let count = Self.kanaCount(consonants: consonants, vowel: letter)
            settled += count ?? consonants.count + 1
            isPlain = isPlain && count != nil
            consonants = ""
        } else if letter == "n", consonants == "n" {
            settled += 1
            consonants = ""
        } else if consonants == "n", letter != "y" {
            // 「ん」になり、次の子音が残る。
            settled += 1
            consonants = String(letter)
        } else if let last = consonants.last, last == letter {
            // 「っ」になり、次の子音が残る。
            settled += consonants.count
            consonants = String(letter)
        } else {
            consonants.append(letter)
        }
    }

    /// 数字・記号など、ローマ字にならない文字を打った。
    mutating func typeSymbol() {
        isPlain = false
        settled += consonants.count + 1
        consonants = ""
    }

    /// 最後の1文字を消した。
    mutating func deleteLast() {
        if !consonants.isEmpty {
            consonants.removeLast()
        } else if settled > 0 {
            settled -= 1
        }
    }

    /// 1文字のかなになる子音（母音によらない）
    private static let singleKanaConsonants: Set<String> = [
        "", "k", "s", "t", "n", "h", "m", "r", "g", "z", "d", "b", "p", "x", "l",
    ]
    /// 「ゃ」「ぁ」などの小さいかなを伴い、最大で2文字になる綴り
    private static let doubleKanaConsonants: Set<String> = [
        "ky", "sy", "ty", "ny", "hy", "my", "ry", "gy", "zy", "jy", "dy", "by", "py", "cy",
        "sh", "ch", "ts", "th", "dh",
    ]
    /// 2文字になる綴りのうち、この母音のときだけ1文字のかなになるもの
    private static let singleKanaVowels: [String: String] = [
        "y": "auo", "w": "auo", "f": "u", "v": "u", "j": "i", "sh": "i", "ch": "i", "ts": "u",
    ]

    /// 知らない綴りではnil。
    private static func kanaCount(consonants: String, vowel: Character) -> Int? {
        if singleKanaConsonants.contains(consonants) {
            return 1
        }
        if let vowels = singleKanaVowels[consonants], vowels.contains(vowel) {
            return 1
        }
        if doubleKanaConsonants.contains(consonants) {
            return 2
        }
        // 「wi」「fa」「ja」「ye」など、小さいかなを伴うもの。
        return consonants.count == 1 ? 2 : nil
    }
}
