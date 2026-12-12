#!/bin/bash
# Đóng gói Ayodroid.ipa (chưa ký) từ app + libqemu + kernel.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; B="$ROOT/build"
cd "$ROOT" && xcodegen generate
xcodebuild -project Ayodroid.xcodeproj -scheme Ayodroid -configuration Release \
  -sdk iphoneos -derivedDataPath "$B/DerivedData" CODE_SIGNING_ALLOWED=NO build
APP="$(find "$B/DerivedData" -name 'Ayodroid.app' -maxdepth 6 | head -1)"
mkdir -p "$APP/Frameworks"
cp "$B/libqemu-aarch64-softmmu.dylib" "$APP/Frameworks/"
cp "$B/guest/vmlinuz-virt" "$B/guest/initramfs-virt" "$APP/"
mkdir -p "$B/Payload" && cp -R "$APP" "$B/Payload/"
cd "$B" && zip -qr Ayodroid-core.ipa Payload && rm -rf Payload
echo "OK: $B/Ayodroid-core.ipa"
