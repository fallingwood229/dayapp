import SwiftUI
import AlarmKit

/// AlarmKit 要求 metadata 类型是 nonisolated + AlarmMetadata（自动 Codable/Hashable）
nonisolated struct SmokeMetadata: AlarmMetadata {
    let note: String
    let createdAt: Date

    init(note: String) {
        self.note = note
        self.createdAt = Date()
    }
}

struct SmokeView: View {
    @State private var status: String = "还没开始"
    @State private var authState: String = "未知"

    private let manager = AlarmManager.shared

    var body: some View {
        VStack(spacing: 22) {
            Text("AlarmKit 冒烟测试")
                .font(.title2.bold())

            Text("授权状态：\(authState)")
                .font(.subheadline)

            Text(status)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Button("① 请求闹钟权限") {
                Task { await requestAuth() }
            }
            .buttonStyle(.borderedProminent)

            Button("② 10 秒后响一次闹钟") {
                Task { await fire(after: 10) }
            }
            .buttonStyle(.bordered)

            Button("③ 60 秒后响一次闹钟") {
                Task { await fire(after: 60) }
            }
            .buttonStyle(.bordered)

            Text("验证点：把手机调成静音、开专注模式，闹钟照样应该全屏弹出来并响。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
        }
        .padding(24)
    }

    private func requestAuth() async {
        refreshState()
        switch manager.authorizationState {
        case .authorized:
            status = "已经授权过了"
        case .denied:
            status = "权限被拒了。去 设置 > 隐私与安全性 > 闹钟 里打开。"
        case .notDetermined:
            do {
                let state = try await manager.requestAuthorization()
                refreshState()
                status = (state == .authorized) ? "授权成功" : "授权未通过"
            } catch {
                status = "授权出错：\(error.localizedDescription)"
            }
        @unknown default:
            status = "未知授权状态"
        }
    }

    private func fire(after seconds: TimeInterval) async {
        switch manager.authorizationState {
        case .authorized:
            break
        case .notDetermined:
            do {
                let state = try await manager.requestAuthorization()
                refreshState()
                guard state == .authorized else {
                    status = "没拿到授权，闹钟排不了"
                    return
                }
            } catch {
                status = "授权出错：\(error.localizedDescription)"
                return
            }
        default:
            refreshState()
            status = "权限被拒，去设置里打开闹钟权限"
            return
        }

        let alert = AlarmPresentation.Alert(
            title: "测试闹钟",
            stopButton: AlarmButton(text: "停止", textColor: .white, systemImageName: "stop.fill")
        )

        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: SmokeMetadata(note: "smoke"),
            tintColor: .orange
        )

        let configuration = AlarmManager.AlarmConfiguration<SmokeMetadata>(
            countdownDuration: .init(preAlert: seconds, postAlert: nil),
            attributes: attributes,
            sound: AlertConfiguration.AlertSound.default
        )

        do {
            _ = try await manager.schedule(id: UUID(), configuration: configuration)
            status = "已排定：\(Int(seconds)) 秒后响。退出 App、锁屏都有效。"
        } catch {
            status = "排定失败：\(error.localizedDescription)"
        }
    }

    private func refreshState() {
        switch manager.authorizationState {
        case .authorized: authState = "已授权"
        case .denied: authState = "被拒绝"
        case .notDetermined: authState = "未决定"
        @unknown default: authState = "未知"
        }
    }
}
