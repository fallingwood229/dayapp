import Foundation

/// 免费证书 7 天有效期。App 无法直接读到证书到期时间，
/// 但能读到自己被装上时 App 包的创建时间，按 7 天推算。
enum SigningInfo {
    /// 证书有效天数（免费自签是 7）
    static let lifetimeDays: Double = 7

    /// App 安装日期：优先 App 包目录的创建时间，退而求其次用 Documents 目录
    static var installedAt: Date? {
        let fm = FileManager.default
        let candidates = [
            Bundle.main.bundlePath,
            fm.urls(for: .documentDirectory, in: .userDomainMask).first?.path
        ].compactMap { $0 }

        for path in candidates {
            if let attrs = try? fm.attributesOfItem(atPath: path),
               let created = attrs[.creationDate] as? Date {
                return created
            }
        }
        return nil
    }

    static var expiresAt: Date? {
        guard let installedAt else { return nil }
        return installedAt.addingTimeInterval(lifetimeDays * 86400)
    }

    /// 剩余天数，可能为负（已过期但还在跑说明还在有效期内）
    static var daysLeft: Double? {
        guard let expiresAt else { return nil }
        return expiresAt.timeIntervalSince(Date()) / 86400
    }

    static var expiryText: String {
        guard let expiresAt else { return "未知" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: expiresAt)
    }

    static var installedText: String {
        guard let installedAt else { return "未知" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: installedAt)
    }

    static var needsRenewal: Bool {
        guard let days = daysLeft else { return false }
        return days <= 1.5
    }
}
