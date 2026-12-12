import Foundation

/// 证书状态。首选直接读 App 内嵌的 provisioning profile（embedded.mobileprovision）
/// 里的 ExpirationDate —— 这是精确的到期时间；读不到再用安装时间 + 7 天兜底。
enum SigningInfo {
    static let lifetimeDays: Double = 7

    /// 从 embedded.mobileprovision 里抠出真实的 ExpirationDate
    static var profileExpiry: Date? {
        let candidates = [
            Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
            Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision")
        ].compactMap { $0 }

        for url in candidates {
            guard let data = try? Data(contentsOf: url), !data.isEmpty else { continue }
            guard let xmlStart = data.range(of: Data("<?xml".utf8)) else { continue }
            guard let xmlEnd = data.range(of: Data("</plist>".utf8),
                                          options: [],
                                          in: xmlStart.lowerBound..<data.endIndex) else { continue }
            let plistData = Data(data[xmlStart.lowerBound..<xmlEnd.upperBound])
            if let obj = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil),
               let dict = obj as? [String: Any],
               let expiry = dict["ExpirationDate"] as? Date {
                return expiry
            }
        }
        return nil
    }

    /// App 包创建时间（兜底用）
    static var installedAt: Date? {
        let fm = FileManager.default
        let paths = [
            Bundle.main.bundlePath,
            fm.urls(for: .documentDirectory, in: .userDomainMask).first?.path
        ].compactMap { $0 }
        for path in paths {
            if let attrs = try? fm.attributesOfItem(atPath: path),
               let created = attrs[.creationDate] as? Date,
               created.timeIntervalSince1970 > 1_000_000_000 {   // 过滤掉 1970 这种假值
                return created
            }
        }
        return nil
    }

    static var expiresAt: Date? {
        if let e = profileExpiry { return e }
        if let installed = installedAt { return installed.addingTimeInterval(lifetimeDays * 86400) }
        return nil
    }

    static var daysLeft: Double? {
        guard let expiresAt else { return nil }
        return expiresAt.timeIntervalSince(Date()) / 86400
    }

    static var installedText: String {
        guard let installedAt else { return "未知" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: installedAt)
    }

    static var expiryText: String {
        guard let expiresAt else { return "未知" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: expiresAt)
    }

    /// 来源说明，便于排查
    static var sourceText: String {
        if profileExpiry != nil { return "读取描述文件" }
        if installedAt != nil { return "按安装时间 + 7 天推算" }
        return "未知"
    }

    static var needsRenewal: Bool {
        guard let days = daysLeft else { return false }
        return days <= 1.5
    }
}
