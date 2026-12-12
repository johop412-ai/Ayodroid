# Ayodroid Core (đường dài)

App iOS tự viết, nhúng QEMU upstream bản TCI interpreter (không JIT).
Giai đoạn 1: boot kernel Linux arm64, console hiện trong app.

- `Sources/Ayodroid/` — app SwiftUI + VMController nạp libqemu
- `scripts/build-qemu-ios.sh` — build QEMU cho iOS arm64 trên macOS
- `scripts/fetch-kernel.sh` — tải kernel/initramfs arm64

QEMU © QEMU project, GPL-2.0. Kernel Linux GPL-2.0. Code Ayodroid của xddldev.

Build: script QEMU đã chứng minh.

Phase1: console only.
