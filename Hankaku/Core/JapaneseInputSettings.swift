import Foundation

/// Apple標準の日本語入力の設定のうち、未確定文字の扱いが変わるもの。
nonisolated struct JapaneseInputSettings: Equatable, Sendable {
    /// ライブ変換
    var isLiveConversion = true
    /// Windows風のキー操作
    var isWindowsStyle = false
}

nonisolated extension JapaneseInputSettings {
    /// 日本語入力の設定の値から作る。値がないものは、macOSの標準とみなす。
    init(preference: (_ key: String) -> Any?) {
        self.init()
        if let value = preference("JIMPrefLiveConversionKey") as? NSNumber {
            isLiveConversion = value.boolValue
        }
        if let value = preference("JIMPrefWindowsModeKey") as? NSNumber {
            isWindowsStyle = value.boolValue
        }
    }
}
