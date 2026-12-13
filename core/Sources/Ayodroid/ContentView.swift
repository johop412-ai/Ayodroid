import SwiftUI

struct ContentView: View {
    @StateObject private var vm = VMController()
    @State private var input = ""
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
                if let img = vm.screen { Image(uiImage: img).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 560) }
                Button("Chụp màn hình guest") { vm.refreshScreen() }
                    .onAppear { Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in if vm.running { vm.refreshScreen() } } }
                ScrollView {
                    Text(vm.console.isEmpty ? "Giai đoạn 2: bàn phím, mạng, đĩa userdata." : vm.console)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.green)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                HStack {
                    TextField("Gõ lệnh cho guest…", text: $input)
                        .textFieldStyle(.roundedBorder).autocapitalization(.none).disableAutocorrection(true)
                        .onSubmit { vm.send(input); input = "" }
                    Button("Gửi") { vm.send(input); input = "" }
                }.padding(12)
            }
        }
    }
}
