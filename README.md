# Hankaku

![Hankaku](design/eyecatch/banner.png)

A macOS menu bar app that types a half-width space when you press Space while typing Japanese.

With the Japanese input built into macOS, Space types a full-width space, and you have to hold Shift to get a half-width one. Right after a letter or a digit, it is the other way around. With Hankaku, both Space and Shift+Space always type a half-width space.

[Download](https://yuiami.jp/downloads/hankaku/Hankaku.dmg) | [Website (Japanese)](https://yuiami.jp/hankaku/) | [日本語](#日本語)

## What it does not change

- Space still moves to the next candidate while you are converting text. Hankaku steps in only when there is no unconfirmed text.
- Other keys, other input sources, and shortcuts with Command or Control are left alone.
- What you type is never saved or sent. The app connects to the internet only to check for updates and download them.

When you need a full-width space, copy one from the menu.

## Requirements

- macOS 14.0 or later
- The Japanese input built into macOS. Google Japanese Input and ATOK are not supported yet.

The app is in Japanese only.

## Installation

1. Open the [disk image](https://yuiami.jp/downloads/hankaku/Hankaku.dmg) and move Hankaku to the Applications folder.
2. Open Hankaku and allow it in System Settings. It needs the accessibility permission to change what the Space key types.

The app is signed with a Developer ID and notarized by Apple.

## Development

You need Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The Xcode project is generated from `project.yml`.

```bash
git clone https://github.com/ejointjp/hankaku.git
cd hankaku
xcodegen generate
open Hankaku.xcodeproj
```

To run the app on your Mac, change `DEVELOPMENT_TEAM` in `project.yml` to your own team and generate the project again.

The comments in the source code are in Japanese. Some of them mention files in `docs/`, which are not in this repository.

## License

[MIT](LICENSE)

## 日本語

日本語入力中にSpaceキーを押すと、全角スペースの代わりに半角スペースが入る、Macのメニューバーアプリです。

macOS標準の日本語入力では、半角スペースを入れるのに、毎回Shiftを押しながらSpaceを押すことになります。英数字のすぐあとでは逆になり、Shift+Spaceで全角スペースが入ります。Hankakuを入れると、どちらのキーでも半角スペースになります。

変換の途中で押したSpaceキーは、いつもどおり次の候補に進みます。打った文字は、保存も送信もしません。全角スペースが必要なときは、メニューからコピーできます。

macOS 14.0以降と、Apple標準の日本語入力で動きます。Google日本語入力とATOKには、まだ対応していません。

[ダウンロード](https://yuiami.jp/downloads/hankaku/Hankaku.dmg)したディスクイメージを開き、Hankakuをアプリケーションフォルダに入れて起動してください。システム設定で許可すると使えるようになります。くわしい紹介は[yuiami.jp](https://yuiami.jp/hankaku/)にあります。
