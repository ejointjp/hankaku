# Hankaku

日本語入力中のSpaceとShift+Spaceで、いつも半角スペースを入力できるようにする、macOSのメニューバー常駐アプリ。

## 共通ルール

@~/.claude/standards/swift.md を読むこと

## コンセプト

macOS標準の日本語入力は、日本語モード中にSpaceで全角、Shift+Spaceで半角スペースを入れる（英数字の直後では逆になる）。Hankakuは未確定文字がないときに限り、どちらのキーでも半角スペースを入れる。設計はdocs/superpowers/specs/2026-10-18-hankakizer-design.md、Phase 0の検証結果はdocs/phase0-findings.md。

旧名はHankaku Spacer（2026-10-20に改名。設計はdocs/superpowers/specs/2026-10-20-hankaku-rename-design.md）、その前はHankakizer。docs/superpowers/の設計・計画、docs/phase0-findings.md、release/notes/の1.0.0〜1.0.2、spike/、docs/release.mdの「確かめたこと」は、記録として当時の名前のまま残している。GitHubのリポジトリ名（ejointjp/hankaku）とローカルのディレクトリ名（~/Dev/hankaku）も、2026-10-20にhankakizerから改めた。

### 設計原則（迷ったら必ずここに戻る）

- **変換を壊さない。変換中かどうか迷ったら素通しし、最悪でもmacOS標準の挙動にとどめる**
- **日本語モードで未確定文字がないときのSpace・Shift+Spaceだけに介入する。他のキー・他の入力ソース・⌘や⌃との組み合わせには触らない**
- **打った文字をログに出さない・保存しない。キーを監視するアプリとしての最低限の約束**
- **全角スペースはキーボードからは入れない。全角スペースをよく使う人は対象にしない**（ときどき要るときのために、メニューからクリップボードへコピーできる。設計はdocs/superpowers/specs/2026-10-20-full-width-space-copy-design.md）

## 技術スタック

| 項目 | 決定事項 |
|---|---|
| プラットフォーム | macOS |
| 最低OS | macOS 14.0 |
| UI | SwiftUI |
| 言語 | Swift 6（Approachable Concurrency。アプリはMainActorが既定の分離先、テストはnonisolated） |
| Bundle ID | `jp.yuiami.hankaku` |
| Team ID | `JGK6W2S8P3` |
| ベース言語 | ja |
| データ | UserDefaults（有効・無効の設定と、Sparkleの設定） |
| 自動更新 | Sparkle 2（SPM。`project.yml`の`packages:`で`exactVersion`に固定） |
| アプリ情報 | AppAboutKit（自作の共有パッケージ。SPMで`exactVersion`に固定。設定画面の一番下の「アプリ情報」。中身は`Hankaku/AboutConfig+Hankaku.swift`） |

## ビルド・実行

**XcodeGen管理。`project.yml`が唯一の正本。**
`.xcodeproj`と`Info.plist`は生成物（このアプリはentitlementsを持たない）。
`Info.plist`はgitで追跡しているが、`project.yml`の`info`から作られるので直接編集しない。
`.xcodeproj`はgit追跡していないので、clone直後はgenerateが要る。

```sh
xcodegen generate   # project.ymlを編集したら必ず実行する
```

**XcodeのBuild Settings / Infoタブを直接いじらないこと。** 次のgenerateで消える。
設定を変えるときは`project.yml`を直してからgenerateする。

```sh
xcodebuild -project Hankaku.xcodeproj -scheme Hankaku \
  -destination 'platform=macOS' -configuration Debug build
```

## lint / format（コード変更後に必ず実行）

```sh
swift format --in-place --recursive --parallel Hankaku Tests
swift format lint --strict --recursive --parallel Hankaku Tests
swiftlint lint --strict
```

`swift format`はXcodeのtoolchain同梱（`swift-format`というコマンド名では
PATHにない。`xcrun swift-format`でも呼べる）。`swiftlint`は`brew install swiftlint`。

## テスト

```sh
xcodebuild test -project Hankaku.xcodeproj -scheme Hankaku \
  -destination 'platform=macOS'
```

## CI

`.github/workflows/ci.yml`は**lintだけ**をLinux runnerで回す。
ビルド検証は手元でやる方針。clone直後にビルドが通るかは:

```sh
bash ~/.claude/skills/swift-app-init/scripts/clean-build-check.sh
```

## このプロジェクト固有のルール

- **App Sandboxは使わない。** キーイベントの書き換え（active event tap）にアクセシビリティ権限が要り、サンドボックスの中では使えないため。Mac App Storeでは配布せず、Developer ID署名と公証で直接配布する（/swift-app-initの固定値からの意図した逸脱）
- **`Core/`はシステムに触らない。** CoreGraphics・Carbon・AXを使うのは`System/`だけ。`Core/`の型には`nonisolated`を明示する（テストとイベントタップのコールバックから同期的に呼ぶため）
- **イベントタップのコールバックはメインスレッドで同期的に走る。** ここで重い処理をしない。AXの照会はタイムアウト50msで、Spaceのときだけ行う（Phase 1では未実装。Phase 2で検討）。候補のウインドウの確認（`CandidateWindow`、1回1〜5ms）は、変換の操作をしたあとのReturn・Esc・Backspaceなど、打鍵だけでは決められないときだけ行う
- **入力ソースの分散通知は`.deliverImmediately`で受け、IDが変わったときだけ変換状態をリセットする。** NSApplicationのアプリは非アクティブな間、分散通知の配送を止める。IDの変わらない通知は、修飾キーの押し離しでも届く
- **`spike/`は使い捨ての検証コード。** lintとビルドの対象外。Phase 0の記録のために残している
- **アクセシビリティ権限がおかしくなったら**、ユーザーに次を実行してもらってから許可し直す（権限の変更はユーザーの操作）: `tccutil reset Accessibility jp.yuiami.hankaku`
- 公開はApp Storeではなく直接配布。`/appstore-publish`は使わない（手順は「公開」の節）

## 素材（アイコン・バナー）

設計はdocs/superpowers/specs/2026-10-18-hankaku-spacer-icon-banner-design.md。

- アプリアイコンの原本はリポジトリ直下の`AppIcon.icon`（Icon Composer）。前景の記号の原本は`design/icon-glyph.svg`で、`AppIcon.icon/Assets/space.svg`と常に同じ内容に保つ
- メニューバーのアイコンは`Hankaku/Assets.xcassets/MenuBarIcon.imageset/MenuBarIcon.svg`（テンプレート画像）。記号と同じパスと線幅で描き、viewBoxだけを切り詰めている。記号を直したら、これも合わせて直す
- LPバナーの原本は`design/banner.html`
- `sh design/render.sh`で、`design/appicon/appicon.png`（1024px）と`design/eyecatch/banner.png`（2400×1260）を書き出す。アイコンかバナーを直したら実行し、PNGも一緒にコミットする
- 完成品のPNGは種別ごとのフォルダ（`design/appicon/`・`design/eyecatch/`）に置き、材料（`banner.html`・`render.sh`・`icon-glyph.svg`）は`design/`直下に置く。全アプリ共通の決まり（Claude Codeの`product-assets`スキル）に合わせている
- 書き出しの前提は、`/Applications/Xcode.app`のIcon Composer、Google Chrome、ネットワーク（Google FontsのInterを読む）。ネットワークに接続できないと、バナーを書き出さずに止まる
- yuiami.jpへは、LPを作るとき（/yuiami-lp）に`design/appicon/`・`design/eyecatch/`のPNGを取り込む

## 公開

App Storeでは配布しない。Developer ID署名と公証をしたDMGを、yuiami.jpの`/downloads/hankaku/`に置き、Sparkle 2で自動更新する。

- 最新版の固定URL（LPのリンク先）: `https://yuiami.jp/downloads/hankaku/Hankaku.dmg`
- Sparkleのフィード: `https://yuiami.jp/downloads/hankaku/appcast.xml`（アプリの`SUFeedURL`。変えると既存の利用者に更新が届かなくなる）
- ビルド番号（`CURRENT_PROJECT_VERSION`）は前回より必ず大きくする。Sparkleはこれで新旧を比べる

公開するとき、Macを替えたとき、配布版とDebugビルドを切り替えるときは、`docs/release.md`を読む。

## docs/

`docs/`は、非公開のリポジトリ（ejointjp/internal-docs）の`hankaku/`へのリンクで、このリポジトリには入っていない。設計書、計画書、公開の手順はそちらでコミットする。
