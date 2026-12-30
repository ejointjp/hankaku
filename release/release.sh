#!/bin/bash
# Hankakuを直接配布する。手順と初回の準備はdocs/release.md（非公開）。
#
#   release/release.sh build    Developer IDで署名し、アプリとDMGを公証してstapleする。
#                               サーバーには触らない。出力はbuild/release/<版>/
#   release/release.sh publish  DMGにSparkleの署名をしてappcastを作り、yuiami.jpへ上げて確かめる。
#                               確かめてからrelease/appcast.xmlに書き戻し、コミット・タグ・pushする
#
# 鍵の値（ASC APIキー、Sparkleの署名鍵）は表示しない。
# macOS標準のbash 3.2で動かすので、連想配列などbash 4以降の機能は使わない。
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"

TEAM_ID="JGK6W2S8P3"
PROJECT="Hankaku.xcodeproj"
SCHEME="Hankaku"
APP_NAME="Hankaku"
DMG_NAME="Hankaku"
REMOTE_HOST="lolipop"
# ロリポップのホームからの相対パス。yuiami.jpのscripts/deploy.shは/downloads/を--deleteから除外している
REMOTE_DIR="web/yuiami.jp/downloads/hankaku"
BASE_URL="https://yuiami.jp/downloads/hankaku"
# -clonedSourcePackagesDirPathで固定したSPMのチェックアウト先にある、Sparkleのツール
SPARKLE_BIN="$ROOT/build/SourcePackages/artifacts/sparkle/Sparkle/bin"
# 公証に使うASC APIキーの置き場所（/appstore-publishと同じ）
ASC_DIR="$HOME/.appstoreconnect"

die() {
  echo "release.sh: $*" >&2
  exit 1
}

# project.ymlから値を読む。対象のキーはどれもインデント4つで、値を""で囲んでいる
read_project_value() {
  sed -n "s/^    $1: \"\(.*\)\"$/\1/p" project.yml
}

VERSION="$(read_project_value MARKETING_VERSION)"
BUILD="$(read_project_value CURRENT_PROJECT_VERSION)"
MIN_OS="$(read_project_value macOS)"
if [ -z "$VERSION" ] || [ -z "$BUILD" ] || [ -z "$MIN_OS" ]; then
  die "project.ymlから版を読めない"
fi

OUT="$ROOT/build/release/$VERSION"
APP="$OUT/export/$APP_NAME.app"
DMG="$OUT/$DMG_NAME-$VERSION.dmg"
NOTES="release/notes/$VERSION.html"
APPCAST="release/appcast.xml"

preflight_git() {
  [ -z "$(git status --porcelain)" ] || die "未コミットの変更がある"
  [ "$(git rev-parse --abbrev-ref HEAD)" = "main" ] || die "mainではない"
  git fetch --quiet origin main
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] ||
    die "HEADがorigin/mainと一致しない（pushしていないか、遅れている）"
}

preflight_version() {
  [ -f "$NOTES" ] || die "${NOTES}がない"
  if grep -q "<sparkle:shortVersionString>${VERSION}</sparkle:shortVersionString>" "$APPCAST"; then
    die "${VERSION}はもう${APPCAST}にある。project.ymlの版を上げる"
  fi
  local last
  # 区切りは#にする（パターンのsparkle:versionに:が含まれるため）
  last="$(sed -n 's#.*<sparkle:version>\([0-9]*\)</sparkle:version>.*#\1#p' "$APPCAST" | sort -n | tail -n 1)"
  if [ -n "$last" ] && [ "$BUILD" -le "$last" ]; then
    die "ビルド番号${BUILD}が前回（${last}）以下。Sparkleはビルド番号で新旧を比べる"
  fi
}

# Developer ID Application証明書のSHA-1を返す。なければ空。
# awkを途中で抜けると、pipefailでsecurityのSIGPIPEが失敗扱いになるので、最後まで読む
developer_id_identity() {
  security find-identity -v -p codesigning |
    awk -v team="($TEAM_ID)" '!found && index($0, "\"Developer ID Application:") && index($0, team) { print $2; found = 1 }'
}

load_notary_args() {
  local key key_id issuer
  for key in "$ASC_DIR"/private_keys/AuthKey_*.p8; do break; done
  [ -f "$key" ] || die "ASC APIキー（${ASC_DIR}/private_keys/AuthKey_*.p8）がない"
  key_id="$(basename "$key" .p8)"
  key_id="${key_id#AuthKey_}"
  issuer="$(plutil -extract issuer_id raw -o - "$ASC_DIR/config.json" 2>/dev/null || true)"
  [ -n "$issuer" ] || die "${ASC_DIR}/config.jsonからissuer_idを読めない"
  NOTARY_ARGS=(--key "$key" --key-id "$key_id" --issuer "$issuer")
}

notarize() {
  local file="$1" name result status id
  name="$(basename "$file")"
  result="$OUT/notary-$name.json"
  echo "== 公証: ${name}（数分かかる）"
  # Invalidでも終了ステータスが0のことがあるので、結果のstatusで判定する
  if ! xcrun notarytool submit "$file" "${NOTARY_ARGS[@]}" --wait --output-format json >"$result"; then
    echo "release.sh: notarytoolが失敗を返した。結果を確かめる" >&2
  fi
  status="$(plutil -extract status raw -o - "$result" 2>/dev/null || echo "不明")"
  if [ "$status" != "Accepted" ]; then
    id="$(plutil -extract id raw -o - "$result" 2>/dev/null || true)"
    if [ -n "$id" ]; then
      xcrun notarytool log "$id" "${NOTARY_ARGS[@]}" "$OUT/notary-log-$name.json" ||
        echo "release.sh: 公証のログを取れなかった" >&2
    fi
    die "公証が通らなかった（status=${status}）。${OUT}のnotary-*.jsonを見る"
  fi
}

cmd_build() {
  preflight_git
  preflight_version
  local identity
  identity="$(developer_id_identity)"
  [ -n "$identity" ] || die "Developer ID Application証明書がない（docs/release.mdの「初回の準備」）"
  load_notary_args

  rm -rf "$OUT"
  mkdir -p "$OUT"

  echo "== アーカイブ: ${VERSION}（${BUILD}）"
  xcodegen generate
  xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
    -destination 'generic/platform=macOS' \
    -clonedSourcePackagesDirPath build/SourcePackages \
    -archivePath "$OUT/$SCHEME.xcarchive" \
    -allowProvisioningUpdates archive

  echo "== Developer IDで書き出し"
  xcodebuild -exportArchive -archivePath "$OUT/$SCHEME.xcarchive" \
    -exportOptionsPlist release/ExportOptions.plist -exportPath "$OUT/export"
  codesign --verify --strict --verbose=2 "$APP"
  # Hardened Runtimeと安全なタイムスタンプは、公証の条件
  local signature_info
  signature_info="$(codesign -dvv "$APP" 2>&1)"
  grep -q 'flags=.*runtime' <<<"$signature_info" || die "Hardened Runtimeが付いていない"
  grep -q '^Timestamp=' <<<"$signature_info" || die "署名にタイムスタンプがない"

  # オフラインでも初回の起動でGatekeeperを通るよう、アプリ自体にもstapleする
  ditto -c -k --keepParent "$APP" "$OUT/app.zip"
  notarize "$OUT/app.zip"
  xcrun stapler staple "$APP"

  echo "== DMG"
  local stage="$OUT/dmg"
  mkdir -p "$stage"
  ditto "$APP" "$stage/$APP_NAME.app"
  ln -s /Applications "$stage/Applications"
  hdiutil create -volname "$APP_NAME" -srcfolder "$stage" -format UDZO -ov "$DMG"
  codesign --sign "$identity" --timestamp "$DMG"
  notarize "$DMG"
  xcrun stapler staple "$DMG"

  echo "== 検証"
  xcrun stapler validate "$APP"
  xcrun stapler validate "$DMG"
  spctl --assess --type execute --verbose=2 "$APP"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"

  echo "できた: $DMG"
  echo "次: DMGからアプリを/Applicationsへ入れて動作を確かめ、release/release.sh publish"
}

# $1: sign_updateの出力（sparkle:edSignature="…" length="…"）
make_appcast() {
  local signature="$1" item="$OUT/item.xml" pub_date
  pub_date="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
  {
    echo "    <item>"
    echo "      <title>${VERSION}</title>"
    echo "      <pubDate>${pub_date}</pubDate>"
    echo "      <sparkle:version>${BUILD}</sparkle:version>"
    echo "      <sparkle:shortVersionString>${VERSION}</sparkle:shortVersionString>"
    echo "      <sparkle:minimumSystemVersion>${MIN_OS}</sparkle:minimumSystemVersion>"
    echo "      <description><![CDATA["
    cat "$NOTES"
    echo "      ]]></description>"
    echo "      <enclosure url=\"${BASE_URL}/${DMG_NAME}-${VERSION}.dmg\" type=\"application/octet-stream\" ${signature} />"
    echo "    </item>"
  } >"$item"
  # 目印の直後に差し込むので、新しい版が先頭に来る
  awk -v item="$item" '
    { print }
    /<!-- items -->/ { while ((getline line < item) > 0) print line }
  ' "$APPCAST" >"$OUT/appcast.xml"
  xmllint --noout "$OUT/appcast.xml"
  grep -q "<sparkle:version>${BUILD}</sparkle:version>" "$OUT/appcast.xml" ||
    die "appcastに版を差し込めなかった（${APPCAST}の目印<!-- items -->を確かめる）"
}

verify_remote() {
  local url headers remote_appcast local_size remote_size
  for url in "$BASE_URL/$DMG_NAME-$VERSION.dmg" "$BASE_URL/$DMG_NAME.dmg" "$BASE_URL/appcast.xml"; do
    headers="$(curl -fsSI "$url")" || die "${url}を取得できない"
    echo "== $url"
    # 表示用。キャッシュの状態（x-cache）もここで見える
    printf '%s\n' "$headers" | grep -i -E '^(HTTP|content-length|cache-control|x-cache)' || true
  done
  remote_appcast="$(curl -fsS "$BASE_URL/appcast.xml")" || die "appcast.xmlを取得できない"
  grep -q "<sparkle:version>${BUILD}</sparkle:version>" <<<"$remote_appcast" ||
    die "公開中のappcast.xmlにビルド${BUILD}がない。アクセラレーターのキャッシュを疑う（docs/release.mdの「確かめたこと」）"
  local_size="$(stat -f %z "$DMG")"
  headers="$(curl -fsSI "$BASE_URL/$DMG_NAME.dmg")" || die "${DMG_NAME}.dmgを取得できない"
  remote_size="$(printf '%s\n' "$headers" | awk 'tolower($1) == "content-length:" { gsub("\r", "", $2); print $2 }')"
  [ "$local_size" = "$remote_size" ] ||
    die "${DMG_NAME}.dmgのサイズが合わない（手元${local_size}、公開${remote_size}）。アクセラレーターのキャッシュを疑う"
}

cmd_publish() {
  preflight_git
  preflight_version
  [ -f "$DMG" ] || die "${DMG}がない。先にrelease/release.sh buildを実行する"
  xcrun stapler validate "$DMG"
  [ -x "$SPARKLE_BIN/sign_update" ] || die "sign_updateがない（${SPARKLE_BIN}）"

  local signature
  # 秘密鍵はログインキーチェーンから読まれる。出力は署名と長さだけ
  signature="$("$SPARKLE_BIN/sign_update" "$DMG")"
  case "$signature" in
    sparkle:edSignature=*) ;;
    *) die "sign_updateの出力が想定と違う" ;;
  esac
  make_appcast "$signature"

  echo "== アップロード: $REMOTE_HOST:$REMOTE_DIR"
  # ロリポップは、短い間に続けてSSHでつなぐと切ってくる（2026-10-19に、4本目の接続で
  # 2回続けて切れた）。送るものを1つのフォルダにまとめ、接続を2本にする。
  # フォルダの作成も、別の接続を使わずにrsyncの中で行う。
  local upload="$OUT/upload"
  rm -rf "$upload"
  mkdir -p "$upload"
  cp "$DMG" "$upload/$DMG_NAME-$VERSION.dmg"
  cp "$DMG" "$upload/$DMG_NAME.dmg"
  cp release/htaccess "$upload/.htaccess"
  rsync -rv --rsync-path="mkdir -p '$REMOTE_DIR' && rsync" "$upload/" "$REMOTE_HOST:$REMOTE_DIR/"
  # appcastは最後に上げる。先に上げると、まだないDMGを指す時間ができる
  rsync -v "$OUT/appcast.xml" "$REMOTE_HOST:$REMOTE_DIR/appcast.xml"

  verify_remote

  # 公開を確かめてから正本に書き戻す。途中で止まっても作業ツリーは汚れない
  cp "$OUT/appcast.xml" "$APPCAST"
  git add "$APPCAST"
  git commit -m "Hankaku ${VERSION}を公開"
  git tag "v$VERSION"
  git push origin main "v$VERSION"
  echo "公開した: $BASE_URL/$DMG_NAME.dmg"
}

case "${1:-}" in
  build) cmd_build ;;
  publish) cmd_publish ;;
  *)
    echo "使い方: release/release.sh build | publish" >&2
    exit 2
    ;;
esac
