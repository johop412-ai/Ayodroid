import Foundation

/// Giai đoạn 1: nạp libqemu (TCI interpreter) và chạy guest Linux arm64.
/// QEMU chạy trong tiến trình app; console guest nối qua pipe.
final class VMController: ObservableObject {
    @Published var console = ""
    @Published var state = "idle"
    @Published var running = false
    private var thread: Thread?
    private var stdinWrite: Int32 = -1
    func send(_ line: String) { guard stdinWrite >= 0 else { return }; let t = line + "\n"; _ = t.withCString { write(stdinWrite, $0, strlen($0)) } }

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
        let docs = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true)[0]
        if !FileManager.default.fileExists(atPath: docs + "/userdata.raw") {
            FileManager.default.createFile(atPath: docs + "/userdata.raw", contents: nil)
            if let h = FileHandle(forWritingAtPath: docs + "/userdata.raw") { h.truncateFile(atOffset: 512 << 20); h.closeFile() }
        }
        let dylib = bundle + "/Frameworks/libqemu-aarch64-softmmu.dylib"
        guard let handle = dlopen(dylib, RTLD_NOW) else {
            log("dlopen failed: \(String(cString: dlerror()))\n"); return
        }
        typealias QemuInit = @convention(c) (Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Void
        typealias QemuLoop = @convention(c) () -> Void
        guard let iSym = dlsym(handle, "qemu_init"), let lSym = dlsym(handle, "qemu_main_loop") else {
            log("qemu_init/main_loop not found\n"); return
        }
        let qemuInit = unsafeBitCast(iSym, to: QemuInit.self)
        let qemuLoop = unsafeBitCast(lSym, to: QemuLoop.self)
        // Nối stdout/stderr vào console trong app
        var inFds: [Int32] = [0, 0]; pipe(&inFds); stdinWrite = inFds[1]; dup2(inFds[0], STDIN_FILENO)
        var fds: [Int32] = [0, 0]; pipe(&fds)
        dup2(fds[1], STDOUT_FILENO); dup2(fds[1], STDERR_FILENO)
        setvbuf(stdout, nil, _IONBF, 0); setvbuf(stderr, nil, _IONBF, 0)
        Thread.detachNewThread { [weak self] in
            var buf = [UInt8](repeating: 0, count: 4096)
            while true { let n = read(fds[0], &buf, buf.count); if n <= 0 { break }
                self?.log(String(decoding: buf[0..<n], as: UTF8.self)) }
        }
        let args = [
            "qemu-system-aarch64",
            "-M", "virt", "-cpu", "cortex-a72", "-smp", "2", "-m", "1024",
            "-accel", "tcg,tb-size=64,thread=multi,split-wx=off",
            "-kernel", bundle + "/vmlinuz-virt",
            "-initrd", bundle + "/initramfs-virt",
            "-append", "console=ttyAMA0 loglevel=7",
            "-nographic", "-nic", "none",
            "-device", "virtio-gpu-pci", "-device", "usb-ehci", "-device", "usb-tablet", "-device", "usb-kbd",
            "-L", bundle + "/pc-bios",
        ]
        log("Ayodroid GĐ1: QEMU TCI, no JIT\n" + args.joined(separator: " ") + "\n")
        var cargs: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) } + [nil]
        qemuInit(Int32(args.count), &cargs)
        log("qemu_init xong, vào main loop\n")
        qemuLoop()
        log("\nQEMU exited\n")
        DispatchQueue.main.async { self.running = false; self.state = "exited" }
    }
}
