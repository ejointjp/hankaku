import Foundation

/// アプリが置かれている場所の判定。
///
/// DMGの中やダウンロードフォルダから直接起動すると、macOSがアプリを一時的な場所に移して
/// 実行する（App Translocation）。その状態でログイン時の起動を登録すると、登録先が
/// 実在しない場所になる。/Applicationsか~/Applicationsの下にあるときだけ登録させるために使う。
nonisolated enum InstallLocation {

    /// `bundleURL`が`/Applications`か`homeDirectory`の`Applications`の下にあるか。
    ///
    /// パスの部品で比べるので、`/ApplicationsOld`のような名前の似たフォルダは外になる。
    static func isInApplicationsFolder(bundleURL: URL, homeDirectory: URL) -> Bool {
        let components = bundleURL.standardizedFileURL.pathComponents
        let folders = [
            ["/", "Applications"],
            homeDirectory.standardizedFileURL.pathComponents + ["Applications"],
        ]
        return folders.contains { folder in
            components.count > folder.count && Array(components.prefix(folder.count)) == folder
        }
    }
}
