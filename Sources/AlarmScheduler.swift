import Foundation
import SwiftUI
import AlarmKit

/// AlarmKit 要求 metadata 类型 nonisolated + Codable/Hashable（自动合成）
nonisolated struct PlanAlarmMetadata: AlarmMetadata {
    let title: String
    let createdAt: Date

    init(title: String) {
        self.title = title
        self.createdAt = Date()
    }
}

enum AlarmScheduler {
    static var manager: AlarmManager { AlarmManager.shared }

    /// 申请/检查闹钟权限
    @MainActor
    static func ensureAuthorization() async -> Bool {
        switch manager.authorizationState {
        case .authorized:
            return true
        case .denied:
            return false
        case .notDetermined:
            do {
                let state = try await manager.requestAuthorization()
                return state == .authorized
            } catch {
                return false
            }
        @unknown default:
            return false
        }
    }

    /// 在指定时间点响一次系统级闹钟（穿透静音与专注模式）
    @MainActor
    static func schedule(title: String, at date: Date) async throws -> UUID {
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: title),
            stopButton: AlarmButton(text: "停止", textColor: .white, systemImageName: "stop.fill")
        )

        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: PlanAlarmMetadata(title: title),
            tintColor: .orange
        )

        let configuration = AlarmManager.AlarmConfiguration<PlanAlarmMetadata>(
            countdownDuration: nil,
            schedule: .fixed(date),
            attributes: attributes
        )

        let id = UUID()
        _ = try await manager.schedule(id: id, configuration: configuration)
        return id
    }

    static func cancel(_ id: UUID) {
        try? manager.cancel(id: id)
    }
}
