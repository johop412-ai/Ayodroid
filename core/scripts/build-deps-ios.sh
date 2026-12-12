#!/bin/bash
# Build thư viện phụ thuộc QEMU cho iOS arm64: libffi, glib, pixman.
# Chạy trên macOS. Kết quả: core/build/sysroot/{lib,include}
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
B="$ROOT/build"; SYS="$B/sysroot"; mkdir -p "$B" "$SYS"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
CLANG="$(xcrun --sdk iphoneos -f clang)"
cat > "$B/cross-ios.meson" <<MESON
[binaries]
c = ['$CLANG', '-arch', 'arm64', '-isysroot', '$SDK', '-miphoneos-version-min=15.5']
cpp = ['$CLANG++', '-arch', 'arm64', '-isysroot', '$SDK', '-miphoneos-version-min=15.5']
ar = 'ar'
strip = 'strip'
pkgconfig = 'pkg-config'
[host_machine]
system = 'darwin'
subsystem = 'ios'
cpu_family = 'aarch64'
cpu = 'arm64'
endian = 'little'
[properties]
needs_exe_wrapper = true
MESON
export PKG_CONFIG_LIBDIR="$SYS/lib/pkgconfig"
fetch() { [ -d "$B/$2" ] || { curl -L "$1" -o "$B/$2.tar.xz"; tar -xf "$B/$2.tar.xz" -C "$B"; }; }
# libffi
fetch https://github.com/libffi/libffi/releases/download/v3.5.0/libffi-3.5.0.tar.gz libffi-3.5.0 || true
if [ ! -f "$SYS/lib/libffi.a" ]; then
  cd "$B/libffi-3.5.0"
  CC="$CLANG -arch arm64 -isysroot $SDK -miphoneos-version-min=15.5" \
  ./configure --host=aarch64-apple-darwin --prefix="$SYS" --disable-shared --enable-static
  make -j"$(sysctl -n hw.ncpu)" && make install
fi
# glib
fetch https://download.gnome.org/sources/glib/2.83/glib-2.83.0.tar.xz glib-2.83.0
if [ ! -f "$SYS/lib/libglib-2.0.a" ]; then
  meson setup "$B/glib-2.83.0/_build" "$B/glib-2.83.0" --cross-file "$B/cross-ios.meson" \
    --prefix="$SYS" --libdir=lib --default-library=static \
    -Dtests=false -Dnls=disabled -Dintrospection=disabled -Dselinux=disabled \
    -Dlibmount=disabled -Ddtrace=disabled -Dman-pages=disabled -Dxattr=false
  ninja -C "$B/glib-2.83.0/_build" && ninja -C "$B/glib-2.83.0/_build" install
  # meson không cài .pc/.a glib vào sysroot trong cross build này: chép tay
  mkdir -p "$SYS/lib/glib-2.0/include"
  find "$B/glib-2.83.0/_build" -name glibconfig.h -exec cp {} "$SYS/lib/glib-2.0/include/" \;
  sed -i '' -E 's/#define GLIB_SIZEOF_(SIZE_T|VOID_P|LONG) [0-9]+/#define GLIB_SIZEOF_\1 8/' "$SYS/lib/glib-2.0/include/glibconfig.h" 2>/dev/null || true
  grep GLIB_SIZEOF "$SYS/lib/glib-2.0/include/glibconfig.h" || true
  find "$B/glib-2.83.0/_build" -name "libg*.a" -exec cp {} "$SYS/lib/" \;
  for n in glib-2.0 gobject-2.0 gio-2.0 gmodule-2.0 gthread-2.0; do
    cat > "$SYS/lib/pkgconfig/$n.pc" <<PC
prefix=$SYS
libdir=\${prefix}/lib
includedir=\${prefix}/include
Name: $n
Description: $n
Version: 2.83.0
Libs: -L\${libdir} -l${n%-2.0}-2.0
Cflags: -I\${includedir} -I\${includedir}/glib-2.0 -I\${libdir}/glib-2.0/include
PC
  done
fi
# pixman
fetch https://www.cairographics.org/releases/pixman-0.38.0.tar.gz pixman-0.38.0 || true
if [ ! -f "$SYS/lib/libpixman-1.a" ]; then
  cd "$B/pixman-0.38.0"
  CC="$CLANG -arch arm64 -isysroot $SDK -miphoneos-version-min=15.5" \
  ./configure --host=aarch64-apple-darwin --prefix="$SYS" --disable-shared \
    --disable-gtk --disable-libpng --disable-arm-iwmmxt
  make -j"$(sysctl -n hw.ncpu)" && make install
fi
find "$SYS" \( -name "*.pc" -o -name "libglib*" -o -name "libgobject*" \) -print; find "$SYS" -name "*.pc" -exec cp {} "$SYS/lib/pkgconfig/" \; ; ls "$SYS/lib/pkgconfig"; echo "OK deps: $SYS"
