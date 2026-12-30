/// 入力ソースのID。TISの`kTISPropertyInputSourceID`と`kTISPropertyInputModeID`の値。
///
/// 英字のキー配列（`com.apple.keylayout.ABC`など）はmodeIDを持たないのでnilになる。
nonisolated struct InputSourceIdentity: Equatable, Sendable {
    let sourceID: String?
    let modeID: String?
}

/// 入力ソースのIDが、直前に見たものから変わったかを見分ける。
///
/// TISの変更通知は、IDが変わらなくても届く。Phase 0のログでは、Shift・⌘・⌃の押し離し、
/// クリック、アプリの切り替えのたびに届いていた。通知のたびに変換状態をリセットすると、
/// 変換中にShiftを使っただけで「未確定文字なし」になり、Spaceを差し替えてしまう。
/// そのため、IDが本当に変わったときだけリセットする。
nonisolated struct InputSourceChangeDetector: Sendable {
    private var last: InputSourceIdentity?

    /// `identity`を覚え、直前と変わったかを返す。初回（まだ何も見ていない）は変わったとみなす。
    mutating func update(_ identity: InputSourceIdentity) -> Bool {
        defer { last = identity }
        return identity != last
    }
}
