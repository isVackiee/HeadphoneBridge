#!/bin/bash
# 编译 HeadphoneBridge.app 并签名；--install 安装到 /Applications（不可写则 ~/Applications）并启动
#
# 签名：默认 ad-hoc。若设置了 HB_SIGN_KEYCHAIN_DIR（目录内需有 FeishuVoiceBridge.keychain-db
# 和 keychain.pw，以及名为 "FeishuVoiceBridge Dev" 的代码签名证书），则用该证书签名，
# 这样重新编译后「辅助功能」授权仍然有效。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/build/HeadphoneBridge.app"
BIN="$APP/Contents/MacOS/HeadphoneBridge"
SIGN_DIR="${HB_SIGN_KEYCHAIN_DIR:-}"
KC="$SIGN_DIR/FeishuVoiceBridge.keychain-db"

if [ ! -f "$ROOT/Resources/AppIcon.icns" ]; then
  bash "$ROOT/tools/make_icon.sh"
fi

rm -rf "$ROOT/build/HeadphoneBridge.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
xcrun swiftc -O -framework Cocoa -framework ApplicationServices -framework IOKit -framework ServiceManagement \
  "$ROOT"/Sources/*.swift -o "$BIN"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

SIGNED=0
if [ -n "$SIGN_DIR" ] && [ -f "$KC" ] && [ -f "$SIGN_DIR/keychain.pw" ]; then
  security list-keychains -d user -s "$KC" "$HOME/Library/Keychains/login.keychain-db" "/Library/Keychains/System.keychain" >/dev/null 2>&1 || true
  security unlock-keychain -p "$(cat "$SIGN_DIR/keychain.pw")" "$KC"
  HASH="$(security find-identity -p codesigning "$KC" 2>/dev/null | grep 'FeishuVoiceBridge Dev' | awk '{print $2}')"
  if [ -n "$HASH" ] && codesign --force --sign "$HASH" --keychain "$KC" --timestamp=none "$APP" 2>/tmp/hb_codesign.err; then
    SIGNED=1
  else
    echo "证书签名失败，回退 ad-hoc：$(cat /tmp/hb_codesign.err)"
  fi
fi
if [ "$SIGNED" -eq 0 ]; then
  codesign --force --sign - "$APP" 2>/dev/null
fi
echo "Built: $APP"
codesign -dvv "$APP" 2>&1 | grep -E "^(Authority|Identifier)" | head -2

if [[ "${1:-}" == "--install" ]]; then
  TARGET="/Applications/HeadphoneBridge.app"
  if [ ! -w /Applications ]; then
    TARGET="$HOME/Applications/HeadphoneBridge.app"
    mkdir -p "$HOME/Applications"
  fi
  pkill -x HeadphoneBridge 2>/dev/null || true
  sleep 0.3
  rm -rf "$TARGET"
  ditto "$APP" "$TARGET"
  open "$TARGET"
  echo "Installed: $TARGET"
fi
