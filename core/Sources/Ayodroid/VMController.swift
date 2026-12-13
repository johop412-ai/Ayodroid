import Foundation
import UIKit

/// Giai đoạn 1: nạp libqemu (TCI interpreter) và chạy guest Linux arm64.
/// QEMU chạy trong tiến trình app; console guest nối qua pipe.
final class VMController: ObservableObject {
    @Published var console = ""
    @Published var state = "idle"
    @Published var running = false
    @Published var screen: UIImage?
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
            "-append", "console=ttyAMA0 console=tty0 loglevel=7",
            "-display", "none", "-serial", "stdio", "-nic", "none",
            "-device", "ramfb", "-device", "virtio-gpu-pci", "-monitor", "unix:" + docs + "/mon.sock,server,nowait", "-device", "usb-ehci", "-device", "usb-tablet", "-device", "usb-kbd",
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

extension VMController {
    func refreshScreen() {
        let docs = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true)[0]
        DispatchQueue.global().async {
            let fd = socket(AF_UNIX, SOCK_STREAM, 0); guard fd >= 0 else { return }
            var addr = sockaddr_un(); addr.sun_family = sa_family_t(AF_UNIX)
            let path = docs + "/mon.sock"
            withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: Array(path.utf8) + [0]) }
            let len = socklen_t(MemoryLayout<sockaddr_un>.size)
            let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, len) } }
            guard ok == 0 else { close(fd); return }
            let cmd = "screendump " + docs + "/screen.ppm\n"
            _ = cmd.withCString { write(fd, $0, strlen($0)) }
            usleep(300000); close(fd)
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: docs + "/screen.ppm")) else { return }
            // Parse P6 PPM
            var idx = 0; var tokens: [String] = []
            while tokens.count < 4 && idx < data.count {
                while idx < data.count && [10,13,32,9].contains(data[idx]) { idx += 1 }
                var t = ""; while idx < data.count && ![10,13,32,9].contains(data[idx]) { t.append(Character(UnicodeScalar(data[idx]))); idx += 1 }
                tokens.append(t)
            }
            idx += 1
            guard tokens.count == 4, let w = Int(tokens[1]), let h = Int(tokens[2]), data.count >= idx + w*h*3 else { return }
            var rgba = [UInt8](repeating: 255, count: w*h*4)
            for i in 0..<(w*h) { rgba[i*4] = data[idx+i*3]; rgba[i*4+1] = data[idx+i*3+1]; rgba[i*4+2] = data[idx+i*3+2] }
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(data: &rgba, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let cg = ctx.makeImage() else { return }
            DispatchQueue.main.async { self.screen = UIImage(cgImage: cg) }
        }
    }
}
