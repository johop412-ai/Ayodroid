import SwiftUI

struct ContentView: View {
    @StateObject private var vm = VMController()
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text("Ayodroid").font(.headline).foregroundColor(.white)
                    Spacer()
                    Text(vm.state).font(.caption).foregroundColor(.gray)
                    Button(vm.running ? "Stop" : "Start") { vm.toggle() }
                        .buttonStyle(.borderedProminent).tint(.gray)
                }.padding(12)
                ScrollView {
                    Text(vm.console.isEmpty ? "Giai đoạn 1: boot kernel Linux arm64, không JIT." : vm.console)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.green)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
            }
        }
    }
}
