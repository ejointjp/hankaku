import Foundation
import Testing

@testable import Hankaku

@Suite("InstallLocation")
struct InstallLocationTests {
    private let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)

    private func isInside(_ path: String) -> Bool {
        InstallLocation.isInApplicationsFolder(
            bundleURL: URL(fileURLWithPath: path, isDirectory: true),
            homeDirectory: home
        )
    }

    @Test("/Applicationsの直下は中")
    func systemApplications() {
        #expect(isInside("/Applications/Hankaku.app"))
    }

    @Test("/Applicationsの中のフォルダも中")
    func nestedInSystemApplications() {
        #expect(isInside("/Applications/Utilities/Hankaku.app"))
    }

    @Test("ホームのApplicationsも中")
    func userApplications() {
        #expect(isInside("/Users/someone/Applications/Hankaku.app"))
    }

    @Test("DMGのボリュームは外")
    func diskImage() {
        #expect(!isInside("/Volumes/Hankaku/Hankaku.app"))
    }

    @Test("ダウンロードフォルダは外")
    func downloads() {
        #expect(!isInside("/Users/someone/Downloads/Hankaku.app"))
    }

    @Test("App Translocationの一時パスは外")
    func translocated() {
        #expect(!isInside("/private/var/folders/ab/xyz/T/AppTranslocation/1234-ABCD/d/Hankaku.app"))
    }

    @Test("ビルドの出力先は外")
    func buildProducts() {
        #expect(!isInside("/Users/someone/Dev/hankakizer/build/dd/Build/Products/Debug/Hankaku.app"))
    }

    @Test("名前が似ているだけのフォルダは外")
    func lookalikeFolders() {
        #expect(!isInside("/ApplicationsOld/Hankaku.app"))
        #expect(!isInside("/Users/someone/ApplicationsOld/Hankaku.app"))
    }

    @Test("Applicationsフォルダそのものは外")
    func folderItself() {
        #expect(!isInside("/Applications"))
    }

    @Test("..を含むパスは正規化してから判定する")
    func dotDot() {
        #expect(!isInside("/Applications/../Users/someone/Downloads/Hankaku.app"))
    }
}
