import Testing

@testable import Hankaku

/// 見積もりが実際より短いと、変換中のSpaceを差し替えてしまう。長いぶんには素通しするだけで済む。
@Suite("ReadingLength")
struct ReadingLengthTests {

    private func length(_ letters: String, isRomajiTyping: Bool = true) -> Int {
        var reading = ReadingLength()
        for letter in letters {
            reading.type(letter, isRomajiTyping: isRomajiTyping)
        }
        return reading.value
    }

    @Test("最初は0")
    func initial() {
        #expect(ReadingLength().value == 0)
    }

    @Test(
        "かなになる綴りは、かなの数",
        arguments: [
            ("a", 1), ("ka", 1), ("shi", 1), ("tsu", 1), ("chi", 1), ("fu", 1), ("ji", 1), ("vu", 1), ("xa", 1),
            ("kya", 2), ("sha", 2), ("cho", 2), ("ja", 2), ("jya", 2), ("fa", 2), ("wi", 2), ("ye", 2), ("thi", 2),
            ("kanji", 3), ("kitte", 3), ("konnnichiha", 5), ("toukyou", 5), ("nya", 2), ("shinkansen", 6),
        ]
    )
    func romaji(letters: String, expected: Int) {
        #expect(length(letters) == expected)
    }

    @Test("かなになっていない子音は、1文字ずつ数える", arguments: [("k", 1), ("ky", 2), ("n", 1), ("tt", 2), ("kan", 2)])
    func pendingConsonants(letters: String, expected: Int) {
        #expect(length(letters) == expected)
    }

    @Test("知らない綴りは、打った数を超えず、打った数だけ数える", arguments: ["kta", "fra", "rwi", "qa", "wye", "xtsu"])
    func unknownSpelling(letters: String) {
        #expect(length(letters) == letters.count)
    }

    @Test("大文字を打ったあとは英字のままなので、1文字ずつ数える")
    func capital() {
        #expect(length("A") == 1)
        #expect(length("Aka") == 3)
        #expect(length("kAka") == 4)
    }

    @Test(
        "ローマ字のふつうの綴りだけか",
        arguments: [
            ("", true), ("k", true), ("kanji", true), ("gakkou", true), ("konnnichiha", true), ("kya", true),
            ("A", false), ("aA", false), ("rwi", false), ("gwa", false), ("ktaa", false),
        ])
    func isPlain(letters: String, expected: Bool) {
        var reading = ReadingLength()
        for letter in letters {
            reading.type(letter, isRomajiTyping: true)
        }
        #expect(reading.isPlain == expected)
    }

    @Test("記号を打つと、ふつうの綴りだけではなくなる")
    func symbolIsNotPlain() {
        var reading = ReadingLength()
        reading.typeSymbol()
        #expect(!reading.isPlain)
    }

    @Test("かな入力では、1打を1文字と数える")
    func kanaTyping() {
        #expect(length("ka", isRomajiTyping: false) == 2)
    }

    @Test("ローマ字にならない文字は1文字。打ちかけの子音はそのまま残る")
    func symbol() {
        var reading = ReadingLength()
        reading.type("k", isRomajiTyping: true)
        reading.typeSymbol()
        #expect(reading.value == 2)
        reading.type("a", isRomajiTyping: true)
        #expect(reading.value == 3)
    }

    @Test("1文字ずつ消す。打ちかけの子音から先に消える")
    func deleteLast() {
        var reading = ReadingLength()
        for letter in "kaky" {
            reading.type(letter, isRomajiTyping: true)
        }
        #expect(reading.value == 3)
        reading.deleteLast()
        #expect(reading.value == 2)
        // 「かk」に「i」を足すと「かき」
        reading.type("i", isRomajiTyping: true)
        #expect(reading.value == 2)
        reading.deleteLast()
        reading.deleteLast()
        #expect(reading.value == 0)
        reading.deleteLast()
        #expect(reading.value == 0)
    }
}
