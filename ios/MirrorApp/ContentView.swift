import ReplayKit
import SwiftUI

struct ContentView: View {
    @State private var host = SharedConfig.host
    @State private var port = String(SharedConfig.port)
    @State private var key = SharedConfig.key
    @State private var saved = false

    var body: some View {
        Form {
            Section("受信PC（同じWi-Fi）") {
                TextField("IPアドレス 例: 192.168.1.10", text: $host)
                    .keyboardType(.decimalPad)
                    .autocorrectionDisabled()
                TextField("ポート", text: $port)
                    .keyboardType(.numberPad)
                TextField("キー（サーバー画面の6桁）", text: $key)
                    .keyboardType(.numberPad)
                Button("保存") {
                    SharedConfig.host = host.trimmingCharacters(in: .whitespaces)
                    SharedConfig.port = Int(port) ?? 8787
                    SharedConfig.key = key.trimmingCharacters(in: .whitespaces)
                    saved = true
                }
                if saved {
                    Text("保存しました。下のボタンから画面共有を開始してください。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section("画面共有") {
                BroadcastPickerView()
                    .frame(width: 60, height: 60)
                Text("ボタンを押して「iPad Mirror」を選び、ブロードキャストを開始します。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// System broadcast picker that starts our Broadcast Upload Extension.
struct BroadcastPickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(
            frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        // No preferredExtension: sideload re-signing rewrites bundle IDs,
        // so let the user pick "iPad Mirror" from the system list.
        picker.showsMicrophoneButton = false
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}
