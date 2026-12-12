#!/bin/bash
# Husk: build everything from a clean checkout to the IPA, in order.
#
# Runs on macOS with Xcode. Usage: bash scripts/ci_build.sh [output.ipa]
set -euo pipefail

HUSK_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$HUSK_ROOT/build/Ayodroid.ipa}"
cd "$HUSK_ROOT"

step() { printf '\n\033[1;34m##### %s\033[0m\n' "$*"; }

step "fetch sources"
bash scripts/fetch_sources.sh

step "dependencies: libffi glib pixman libucontext libslirp"
bash scripts/build_ios.sh libffi glib pixman libucontext libslirp

# build_gpu_ios.sh asks for cross-ios-darwin.meson, which no script generates.
# build_ios.sh writes cross-darwin.meson, the file it describes (host system
# darwin, subsystem ios), under a different name.
cp build/ios-arm64/cross-darwin.meson build/ios-arm64/cross-ios-darwin.meson

if [ ! -f build/ios-arm64/sysroot/lib/libANGLE-shared.dylib ]; then
    step "ANGLE (EGL/GLES over Metal)"
    bash scripts/build_angle_ios.sh
fi

if [ ! -f build/ios-arm64/sysroot/lib/libvirglrenderer.a ]; then
    step "libepoxy + virglrenderer"
    # build_ios.sh's cross environment, which the GPU script assumes is set.
    PKG_CONFIG_LIBDIR="$HUSK_ROOT/build/ios-arm64/sysroot/lib/pkgconfig:$HUSK_ROOT/build/ios-arm64/sysroot/share/pkgconfig" \
        bash scripts/build_gpu_ios.sh
fi

step "QEMU"
bash scripts/build_ios.sh qemu

if [ -n "${AYODROID_NO_JIT:-}" ]; then
    step "Ayodroid no-JIT: TCI interpreter QEMU, skipping JIT substrate"
else
    step "integrate Husk sources into QEMU, then rebuild it"
    bash scripts/integrate_husk.sh
    bash scripts/build_ios.sh qemurebuild
fi

step "guest kernel + firmware"
bash scripts/fetch_phase0_guest.sh

if [ ! -d build/ios-arm64/lib/MoltenVK.xcframework ]; then
    step "MoltenVK (Vulkan over Metal, for Unreal Engine games)"
    bash scripts/build_moltenvk_ios.sh
fi

step "on-device pairing (Rust)"
bash scripts/build_rppairing_ios.sh

step "app + IPA"
mkdir -p "$(dirname "$OUT")"
bash scripts/package_ipa.sh "$OUT"
bash scripts/package_ipa.sh --trollstore "${OUT%.ipa}.tipa"
