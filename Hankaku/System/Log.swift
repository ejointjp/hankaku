import os

/// ログの出し先。subsystemはBundle IDに合わせる。
///
/// 打った文字はログに出さない（CLAUDE.mdの設計原則）。
nonisolated enum Log {
    private static let subsystem = "jp.yuiami.hankaku"

    static let app = Logger(subsystem: subsystem, category: "App")
    static let eventTap = Logger(subsystem: subsystem, category: "EventTap")
    static let inputSource = Logger(subsystem: subsystem, category: "InputSource")
}
