import Foundation
import Testing

@testable import Hankaku

@Suite("JapaneseInputSettings")
struct JapaneseInputSettingsTests {

    private func settings(_ preferences: [String: Any]) -> JapaneseInputSettings {
        JapaneseInputSettings { preferences[$0] }
    }

    @Test("設定がなければ、標準（ライブ変換オン、Windows風オフ）")
    func defaults() {
        #expect(settings([:]) == JapaneseInputSettings(isLiveConversion: true, isWindowsStyle: false))
    }

    @Test("日本語入力の設定を、数値でも真偽値でも読む")
    func values() {
        #expect(settings(["JIMPrefLiveConversionKey": 0]).isLiveConversion == false)
        #expect(settings(["JIMPrefLiveConversionKey": 1]).isLiveConversion)
        #expect(settings(["JIMPrefLiveConversionKey": false]).isLiveConversion == false)
        #expect(settings(["JIMPrefWindowsModeKey": 1]).isWindowsStyle)
        #expect(settings(["JIMPrefWindowsModeKey": true]).isWindowsStyle)
        #expect(settings(["JIMPrefWindowsModeKey": 0]).isWindowsStyle == false)
    }

    @Test("知らない型の値は、標準とみなす")
    func unexpectedType() {
        let unexpected = settings(["JIMPrefLiveConversionKey": "x", "JIMPrefWindowsModeKey": [1]])
        #expect(unexpected == JapaneseInputSettings())
    }
}
