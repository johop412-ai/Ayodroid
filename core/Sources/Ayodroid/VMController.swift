import Foundation

/// Giai đoạn 1: nạp libqemu (TCI interpreter) và chạy guest Linux arm64.
/// QEMU chạy trong tiến trình app; console guest nối qua pipe.
final class VMController: ObservableObject {
    @Published var console = ""
    @Published var state = "idle"
    @Published var running = false
    private var thread: Thread?

    func toggle() { running ? stop() : start() }

    func start() {
        guard !running else { return }
        running = true; state = "starting"
        thread = Thread { [weak self] in self?.runQemu() }
        thread?.stackSize = 64 << 20
        thread?.start()
    }
    func stop() { state = "stopping (restart app to fully stop QEMU)" }

    private func log(_ s: String) {
        DispatchQueue.main.async { self.console += s }
    }

    private func runQemu() {
        let bundle = Bundle.main.bundlePath
        let dylib = bundle + "/Frameworks/libqemu-aarch64-softmmu.dylib"
        guard let handle = dlopen(dylib, RTLD_NOW) else {
            log("dlopen failed: \(String(cString: dlerror()))\n"); return
        }
        typealias QemuMain = @convention(c) (Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32
        guard let sym = dlsym(handle, "qemu_main") else {
            log("qemu_main not found\n"); return
        }
        let qemuMain = unsafeBitCast(sym, to: QemuMain.self)
        let args = [
            "qemu-system-aarch64",
            "-M", "virt", "-cpu", "cortex-a72", "-smp", "2", "-m", "1024",
            "-accel", "tcg,tb-size=64,thread=multi,split-wx=off",
            "-kernel", bundle + "/vmlinuz-virt",
            "-initrd", bundle + "/initramfs-virt",
            "-append", "console=ttyAMA0 loglevel=7",
            "-nographic", "-nic", "none",
            "-L", bundle + "/pc-bios",
        ]
        log("Ayodroid GĐ1: QEMU TCI, no JIT\n" + args.joined(separator: " ") + "\n")
        var cargs: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) } + [nil]
        let rc = qemuMain(Int32(args.count), &cargs)
        log("\nQEMU exited rc=\(rc)\n")
        DispatchQueue.main.async { self.running = false; self.state = "exited \(rc)" }
    }
}
