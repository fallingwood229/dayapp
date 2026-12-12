import SwiftUI

struct SettingsView: View {
    @AppStorage("deepseekKey") private var apiKey: String = ""
    @State private var draftKey: String = ""
    @State private var showKey = false
    @State private var savedTip = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if showKey {
                        TextField("sk-...", text: $draftKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.footnote.monospaced())
                    } else {
                        SecureField("sk-...", text: $draftKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.footnote.monospaced())
                    }

                    Toggle("显示明文", isOn: $showKey)

                    Button("保存 Key") {
                        apiKey = draftKey.trimmingCharacters(in: .whitespacesAndNewlines)
                        savedTip = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { savedTip = false }
                    }
                    .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if savedTip {
                        Text("已保存").font(.caption).foregroundStyle(.green)
                    }
                } header: {
                    Text("DeepSeek API Key")
                } footer: {
                    Text("在 platform.deepseek.com 申请。Key 只存在这台手机的本地存储里，不会上传到别处。识别一张图大约 0.001 元。")
                }

                Section {
                    NavigationLink {
                        SmokeView()
                    } label: {
                        Label("闹钟自检", systemImage: "bell.and.waves.left.and.right.fill")
                    }
                    Text("当前 Key：\(apiKey.isEmpty ? "未设置" : "已设置（\(apiKey.prefix(6))…）")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("诊断")
                }

                Section {
                    Text("日程饮食 v0.2")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } footer: {
                    Text("免费证书 7 天过期，到期用 Sideloadly 重新签一次即可，数据不会丢（存在手机上）。")
                }
            }
            .navigationTitle("设置")
            .onAppear { draftKey = apiKey }
        }
    }
}
