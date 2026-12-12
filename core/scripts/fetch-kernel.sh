#!/bin/bash
# Kernel + initramfs arm64 (Alpine virt) cho giai đoạn 1.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; mkdir -p "$ROOT/build/guest"
BASE="https://dl-cdn.alpinelinux.org/alpine/v3.20/releases/aarch64"
curl -L "$BASE/netboot/vmlinuz-virt" -o "$ROOT/build/guest/vmlinuz-virt"
curl -L "$BASE/netboot/initramfs-virt" -o "$ROOT/build/guest/initramfs-virt"
ls -lh "$ROOT/build/guest"
