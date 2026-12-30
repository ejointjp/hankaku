import AppAboutKit
import AppKit
import SwiftUI
import os

/// 設定画面。標準のSystem Settingsの見た目に寄せる。
///
/// 日本語をベースにした単一言語のアプリ。
struct SettingsView: View {
    let updater: Updater

    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchAtLoginError: String?
    @State private var automaticallyChecksForUpdates = false

    /// /Applicationsか~/Applicationsの下で動いているか。外で登録すると、登録先が
    /// 消えたり一時的な場所（App Translocation）になったりする。
    private let isInApplicationsFolder = InstallLocation.isInApplicationsFolder(
        bundleURL: Bundle.main.bundleURL,
        homeDirectory: FileManager.default.homeDirectoryForCurrentUser
    )

    var body: some View {
        Form {
            Section {
                Toggle("ログイン時に起動", isOn: $launchAtLogin)
                    // 外で登録済みのときに解除できなくならないよう、オフにする操作だけは残す。
                    .disabled(!isInApplicationsFolder && !launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        updateLaunchAtLogin(newValue)
                    }
                if !isInApplicationsFolder {
                    Text("アプリケーションフォルダに移してから使ってください")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Toggle("アップデートを自動で確認", isOn: $automaticallyChecksForUpdates)
                    // DebugビルドではSparkleが動かない。
                    .disabled(!updater.isActive)
                    .onChange(of: automaticallyChecksForUpdates) { _, newValue in
                        // 同じ値を書き込むと、Sparkleは利用者が選んだものとして扱い、
                        // 2回目の起動での問い合わせを出さなくなる。変わったときだけ書く。
                        guard newValue != updater.automaticallyChecksForUpdates else { return }
                        updater.automaticallyChecksForUpdates = newValue
                    }
            }

            // アプリ情報は必ず一番下（~/.claude/standards/swift.mdの要求）。
            // 正本はAppAboutKit（~/Dev/app-about-kit）
            AboutSection(config: .hankaku)
        }
        .formStyle(.grouped)
        // タイトルバー（32pt）と合わせて、ウインドウ全体でGhosttyの窓と同じ580×525ptにする。
        .frame(width: 580, height: 493)
        .background(ActiveSpaceMover())
        .onAppear {
            // Sparkleの問い合わせへの答えで変わっていることがあるので、開くたびに読み直す。
            automaticallyChecksForUpdates = updater.automaticallyChecksForUpdates
        }
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        guard enabled != LaunchAtLogin.isEnabled else { return }
        do {
            try LaunchAtLogin.setEnabled(enabled)
            launchAtLoginError = nil
        } catch {
            Log.app.error("ログイン時の起動を変更できない: \(String(describing: error), privacy: .public)")
            launchAtLoginError = error.localizedDescription
            launchAtLogin = LaunchAtLogin.isEnabled
        }
    }
}

/// 載ったウインドウを、開いたときのデスクトップ（Space）に出す。
///
/// Settingsシーンのウインドウは、閉じたあとも最初に開いたSpaceに残り、別のSpaceから開くと、
/// macOSがそのSpaceへ画面を切り替える。`.moveToActiveSpace`を足すと、ウインドウのほうが移る。
private struct ActiveSpaceMover: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        MoverView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class MoverView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.collectionBehavior.insert(.moveToActiveSpace)
        }
    }
}

#Preview {
    SettingsView(updater: Updater())
}
