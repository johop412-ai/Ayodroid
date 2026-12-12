#!/bin/bash
# Build QEMU upstream (aarch64-softmmu, TCI interpreter = no JIT) for iOS arm64.
# Chạy trên macOS có Xcode. Kết quả: core/build/libqemu-aarch64-softmmu.dylib
set -euo pipefail
QEMU_VER="${QEMU_VER:-10.0.12}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/build/qemu-$QEMU_VER-utm"
mkdir -p "$ROOT/build"
if [ ! -d "$SRC" ]; then
  curl -L "https://github.com/utmapp/qemu/releases/download/v$QEMU_VER-utm/qemu-$QEMU_VER-utm.tar.xz" -o "$ROOT/build/qemu.tar.xz"
  tar -xf "$ROOT/build/qemu.tar.xz" -C "$ROOT/build"
fi
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
export CC="$(xcrun --sdk iphoneos -f clang) -arch arm64 -isysroot $SDK -miphoneos-version-min=15.5"
export CXX="$CC++"
SYS="$ROOT/build/sysroot"
export PKG_CONFIG_LIBDIR="$SYS/lib/pkgconfig"
export PKG_CONFIG_PATH="$(find "$SYS" -type d -name pkgconfig | tr "\n" ":")"
ls -R "$SYS" | head -50
export CFLAGS="-I$SYS/include"
export LDFLAGS="-arch arm64 -isysroot $SDK -miphoneos-version-min=15.5 -L$SYS/lib"
mkdir -p "$SRC/_build" && cd "$SRC/_build"
../configure \
  --target-list=aarch64-softmmu \
  --enable-tcg-interpreter \
  --enable-shared-lib \
  --disable-cocoa --disable-sdl --disable-gtk --disable-vnc --disable-spice --disable-coreaudio \
  --disable-docs --disable-tools --disable-guest-agent --disable-hvf \
  --disable-curl --disable-libusb --disable-tpm --disable-brlapi \
  --disable-gnutls --disable-png --disable-zstd --disable-bzip2 --disable-snappy --disable-lzo --disable-nettle --disable-gcrypt \
  --cpu=arm64 --cross-prefix="" \
  --extra-cflags="$CFLAGS" --extra-ldflags="$LDFLAGS"
make -j"$(sysctl -n hw.ncpu)" libqemu-aarch64-softmmu.dylib
cp libqemu-aarch64-softmmu.dylib "$ROOT/build/"
echo "OK: $ROOT/build/libqemu-aarch64-softmmu.dylib"
