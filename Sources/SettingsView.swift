import SwiftUI

struct SettingsView: View {
    private enum Field: Hashable { case height, weight, age, key }

    @AppStorage("deepseekKey") private var apiKey: String = ""
    @AppStorage("startTab") private var startTab: Int = 0
    @FocusState private var focusedField: Field?
    @State private var draftKey: String = ""
    @State private var showKey = false
    @State private var savedTip = false

    @State private var heightText = ""
    @State private var weightText = ""
    @State private var ageText = ""
    @State private var sex: Sex = .male
    @State private var activity: ActivityLevel = .light
    @State private var goal: Double = -500
    @State private var profileTip = ""

    private var preview: UserProfile {
        var p = UserProfile()
        p.heightCm = Double(heightText) ?? 0
        p.weightKg = Double(weightText) ?? 0
        p.age = Int(ageText) ?? 0
        p.sex = sex
        p.activity = activity
        p.goalDelta = goal
        return p
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("身高")
                        TextField("cm", text: $heightText).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($focusedField, equals: .height)
                        Text("cm").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("体重")
                        TextField("kg", text: $weightText).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($focusedField, equals: .weight)
                        Text("kg").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("年龄")
                        TextField("岁", text: $ageText).keyboardType(.numberPad).multilineTextAlignment(.trailing).focused($focusedField, equals: .age)
                        Text("岁").foregroundStyle(.secondary)
                    }
                    Picker("性别", selection: $sex) {
                        ForEach(Sex.allCases) { s in Text(s.rawValue).tag(s) }
                    }
                    Picker("活动量", selection: $activity) {
                        ForEach(ActivityLevel.allCases) { a in Text(a.rawValue).tag(a) }
                    }
                    Picker("目标", selection: $goal) {
                        Text("减重（-500/天）").tag(-500.0)
                        Text("维持（±0）").tag(0.0)
                        Text("增重（+300/天）").tag(300.0)
                    }
                } header: {
                    Text("身体参数")
                } footer: {
                    Text("用于计算每日热量目标。体重变了随时回来改。")
                }

                Section {
                    if preview.isComplete {
                        row("基础代谢", "\(Int(preview.bmr)) 千卡")
                        row("每日总消耗", "\(Int(preview.tdee)) 千卡")
                        row("每日目标", "\(Int(preview.targetCalories)) 千卡")
                        row("蛋白质", "\(Int(preview.proteinG)) g")
                        row("脂肪", "\(Int(preview.fatG)) g")
                        row("碳水", "\(Int(preview.carbG)) g")
                    } else {
                        Text("填完身高体重年龄后显示推算结果")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Button("保存身体参数") {
                        let p = preview
                        p.save()
                        profileTip = "已保存"
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { profileTip = "" }
                    }
                    .disabled(!preview.isComplete)
                    if !profileTip.isEmpty {
                        Text(profileTip).font(.caption).foregroundStyle(.green)
                    }
                } header: {
                    Text("推算结果")
                } footer: {
                    Text("公式：Mifflin-St Jeor × 活动系数；目标不低于基础代谢的 1.1 倍。")
                }

                Section {
                    Picker("启动后打开", selection: $startTab) {
                        Text("日程").tag(0)
                        Text("饮食").tag(1)
                        Text("历史").tag(2)
                        Text("设置").tag(3)
                    }
                } header: {
                    Text("启动页")
                } footer: {
                    Text("下次启动 App 时生效。")
                }

                Section {
                    if showKey {
                        TextField("sk-...", text: $draftKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focusedField, equals: .key)
                            .font(.footnote.monospaced())
                    } else {
                        SecureField("sk-...", text: $draftKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focusedField, equals: .key)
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
                    Text("在 platform.deepseek.com 申请。Key 只存在这台手机的本地存储里。识别一张图约 0.001 元。")
                }

                Section {
                    row("安装时间", SigningInfo.installedText)
                    row("到期时间", SigningInfo.expiryText)
                    row("来源", SigningInfo.sourceText)
                    if let days = SigningInfo.daysLeft {
                        HStack {
                            Text("剩余")
                            Spacer()
                            Text(String(format: "%.1f 天", days))
                                .foregroundStyle(days <= 1.5 ? .red : .secondary)
                        }
                    }
                } header: {
                    Text("证书状态")
                } footer: {
                    Text("免费证书 7 天。到期后 App 会打不开，插线解锁手机，双击电脑桌面「续签日程饮食」重签一次即可，数据不会丢。")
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
                    Text("日程饮食 v1.2").font(.footnote).foregroundStyle(.secondary)
                } footer: {
                    Text("免费证书 7 天过期，到期用 Sideloadly 重新签一次即可，数据不会丢。")
                }
            }
            .navigationTitle("设置")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { focusedField = nil }
                }
            }
            .onAppear {
                draftKey = apiKey
                let p = UserProfile.load()
                if p.heightCm > 0 { heightText = String(format: "%.0f", p.heightCm) }
                if p.weightKg > 0 { weightText = String(format: "%.1f", p.weightKg) }
                if p.age > 0 { ageText = String(p.age) }
                sex = p.sex
                activity = p.activity
                goal = p.goalDelta
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }
}
