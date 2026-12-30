#!/bin/sh
# アプリアイコンとLPバナーをPNGに書き出す。
# - design/appicon/appicon.png: AppIcon.icon（Icon Composer）の1024px書き出し。LPのappiconとバナーで使う
# - design/eyecatch/banner.png: design/banner.htmlの2400×1260書き出し。LPのog-imageとアイキャッチで使う
# バナーの欧文はGoogle FontsのInterを読むので、ネットワークが要る。
set -eu
cd "$(dirname "$0")"
ROOT="$(cd .. && pwd)"
ICTOOL="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
# design/banner.htmlの<link>が読むURLと同じにする。
FONT_CSS_URL="https://fonts.googleapis.com/css2?family=Inter:wght@400;600&display=block"

# 書き出しに失敗したとき、古いPNGが残って成功に見えないよう先に消す。
rm -f appicon/appicon.png eyecatch/banner.png
mkdir -p appicon eyecatch

"$ICTOOL" "$ROOT/AppIcon.icon" --export-image --output-file "$PWD/appicon/appicon.png" \
  --platform macOS --rendition Default --width 1024 --height 1024 --scale 1 >/dev/null

# Google Fontsに接続できなくてもChromeは終了ステータス0で、Interのないバナーを書き出してしまう。
# そのため、書き出す前にInterのCSSを取れるか確かめ、取れなければここで止める。
# 上のrmより後に置くのは、止まった実行で古いbanner.pngを残さないため。
if ! curl -fsS -o /dev/null "$FONT_CSS_URL"; then
  echo "Google Fontsに接続できないため、バナーを書き出さずに止めた。消えたdesign/eyecatch/banner.pngは「git checkout design/eyecatch/banner.png」で戻せる。ネットワークを確かめてから再実行する。" >&2
  exit 1
fi

# バナーはappicon/appicon.pngを読むので、アイコンの後に書き出す。
# Chromeは書き出しに影響しないERROR行を標準エラーに出すことがある（文言はChromeのバージョンで変わる）。
# ERROR行が出ても、終了ステータスが0ならPNGは書き出されている（中身は目視で確かめる）。
"$CHROME" --headless=new --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=2 --window-size=1200,630 \
  --virtual-time-budget=5000 \
  --screenshot="$PWD/eyecatch/banner.png" "file://$PWD/banner.html"

sips -g pixelWidth -g pixelHeight appicon/appicon.png eyecatch/banner.png
