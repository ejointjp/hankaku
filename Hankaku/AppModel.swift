import AppKit
import Observation
import os

/// アプリ全体の状態。イベントタップの開始・停止と、権限の見張りを受け持つ。
@Observable
final class AppModel {
    enum Status: Equatable {
        /// Spaceの入れ替えが働いている
        case running
        /// ユーザーが無効にしている
        case paused
        /// アクセシビリティの許可を待っている
        case needsPermission
        /// イベントタップを作れなかった
        case failed
    }

    private(set) var status: Status = .paused
    private(set) var isEnabled: Bool

    @ObservationIgnored private var rewriter = SpaceRewriter()
    @ObservationIgnored private let inputSource = InputSourceMonitor()
    @ObservationIgnored private var tap: EventTap?
    @ObservationIgnored private var permissionWatch: Task<Void, Never>?
    /// 未確定文字の有無をAXで照会する。照会しないときは常にnil（Task 12で差し替える）。
    @ObservationIgnored private let markedTextProbe: () -> Bool? = { nil }

    private static let enabledKey = "isEnabled"

    init() {
        isEnabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
        if Self.isRunningForTestsOrPreviews {
            Log.app.info("テストかプレビューのホストなので、許可の要求とタップの開始を省く")
            return
        }
        LaunchAtLogin.repairIfNeeded()
        inputSource.onChange = { [weak self] in
            self?.rewriter.reset()
        }
        // アプリを切り替えると、未確定文字は元のアプリで確定する。
        // アプリと同じ寿命なので、オブザーバは外さない。
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.rewriter.reset()
            }
        }
        if isEnabled && !Permissions.isAccessibilityTrusted {
            Permissions.requestAccessibility()
        }
        applyState()
        watchPermission()
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        applyState()
    }

    private func applyState() {
        guard isEnabled else {
            stopTap()
            status = .paused
            return
        }
        guard Permissions.isAccessibilityTrusted else {
            stopTap()
            status = .needsPermission
            return
        }
        startTap()
    }

    private func startTap() {
        let tap =
            self.tap
            ?? EventTap { [weak self] event in
                self?.handle(event) ?? .passThrough
            }
        self.tap = tap
        do {
            try tap.start()
            status = .running
        } catch {
            Log.app.error("イベントタップを開始できない: \(String(describing: error), privacy: .public)")
            status = .failed
        }
    }

    private func stopTap() {
        tap?.stop()
        rewriter.reset()
    }

    private func handle(_ event: TapEvent) -> SpaceAction {
        rewriter.handle(
            event, source: inputSource.current, settings: inputSource.settings,
            isCandidateWindowVisible: CandidateWindow.isVisible, markedText: markedTextProbe)
    }

    /// 権限の付与・剥奪は通知されないので、2秒ごとに確かめる。
    /// 剥奪されたままタップを残すと入力全体が固まることがあるので、気づいたらすぐ止める。
    private func watchPermission() {
        permissionWatch = Task { [weak self] in
            // このタスクはアプリと同じ寿命でキャンセルしない。sleepが失敗するのはキャンセル時だけ。
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                // AppModelが手放されたらループを抜ける。
                guard let self else { return }
                self.recheckPermission()
            }
        }
    }

    private func recheckPermission() {
        let trusted = Permissions.isAccessibilityTrusted
        switch status {
        // 開始に失敗したあとも、許可があれば再試行する（失敗が続く間は2秒ごとにログが出る）。
        case .running where !trusted, .needsPermission where trusted, .failed where trusted:
            applyState()
        default:
            break
        }
    }
}

// SwiftLintのtype_body_length（100行）に収めるため、本体の外に置く。
extension AppModel {
    /// テストやプレビューのホストとして起動されたかどうか。
    ///
    /// テストやプレビューのホストとして起動されたときは、許可の要求やキーボードの監視をしない。
    /// アプリ本体がホストになるので、そのまま動かすと許可ダイアログが出たり、
    /// システム全体のキーボードを見張るタップが実際に作られたりしてしまう。
    fileprivate static var isRunningForTestsOrPreviews: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil
            || environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }
}
