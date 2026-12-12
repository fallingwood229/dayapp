import Foundation
import SwiftUI

enum Sex: String, CaseIterable, Identifiable {
    case male = "男"
    case female = "女"
    var id: String { rawValue }
}

enum ActivityLevel: String, CaseIterable, Identifiable {
    case sedentary = "久坐，几乎不运动"
    case light = "轻度，每周 1-3 次"
    case moderate = "中度，每周 3-5 次"
    case high = "高强度，每周 6-7 次"

    var id: String { rawValue }

    var factor: Double {
        switch self {
        case .sedentary: return 1.2
        case .light: return 1.375
        case .moderate: return 1.55
        case .high: return 1.725
        }
    }
}

/// 身体参数 + 热量目标推算（Mifflin-St Jeor）
struct UserProfile {
    var heightCm: Double = 0
    var weightKg: Double = 0
    var age: Int = 0
    var sex: Sex = .male
    var activity: ActivityLevel = .light
    /// 目标差值，减重填负数
    var goalDelta: Double = -500

    var isComplete: Bool {
        heightCm > 0 && weightKg > 0 && age > 0
    }

    /// 基础代谢（千卡/天）
    var bmr: Double {
        10 * weightKg + 6.25 * heightCm - 5 * Double(age) + (sex == .male ? 5 : -161)
    }

    /// 每日总消耗
    var tdee: Double { bmr * activity.factor }

    /// 每日目标摄入：不低于基础代谢的 1.1 倍，避免过度节食
    var targetCalories: Double {
        max(bmr * 1.1, tdee + goalDelta)
    }

    /// 蛋白质 1.6 g/kg（减重期保肌）
    var proteinG: Double { weightKg * 1.6 }

    /// 脂肪占总热量 25%
    var fatG: Double { targetCalories * 0.25 / 9 }

    /// 碳水补足剩余
    var carbG: Double {
        max(0, (targetCalories - proteinG * 4 - fatG * 9) / 4)
    }

    // MARK: - 存到 UserDefaults

    private static let kHeight = "profile.height"
    private static let kWeight = "profile.weight"
    private static let kAge = "profile.age"
    private static let kSex = "profile.sex"
    private static let kActivity = "profile.activity"
    private static let kGoal = "profile.goalDelta"

    static func load() -> UserProfile {
        let d = UserDefaults.standard
        var p = UserProfile()
        p.heightCm = d.double(forKey: kHeight)
        p.weightKg = d.double(forKey: kWeight)
        p.age = d.integer(forKey: kAge)
        if let raw = d.string(forKey: kSex), let s = Sex(rawValue: raw) { p.sex = s }
        if let raw = d.string(forKey: kActivity), let a = ActivityLevel(rawValue: raw) { p.activity = a }
        let goal = d.object(forKey: kGoal) as? Double
        p.goalDelta = goal ?? -500
        return p
    }

    func save() {
        let d = UserDefaults.standard
        d.set(heightCm, forKey: Self.kHeight)
        d.set(weightKg, forKey: Self.kWeight)
        d.set(age, forKey: Self.kAge)
        d.set(sex.rawValue, forKey: Self.kSex)
        d.set(activity.rawValue, forKey: Self.kActivity)
        d.set(goalDelta, forKey: Self.kGoal)
    }
}

/// 结构分析：实际占比 vs 建议区间
struct DietAnalysis {
    struct Line: Identifiable {
        let id = UUID()
        let name: String
        let percent: Double
        let low: Double
        let high: Double
        let verdict: String
        var color: Color {
            if percent < low { return .orange }
            if percent > high { return .red }
            return .green
        }
    }

    let lines: [Line]

    init(protein: Double, fat: Double, carbs: Double) {
        let pCal = protein * 4
        let fCal = fat * 9
        let cCal = carbs * 4
        let total = pCal + fCal + cCal
        let safe = total > 0 ? total : 1

        func pct(_ v: Double) -> Double { v / safe * 100 }

        let p = pct(pCal), f = pct(fCal), c = pct(cCal)
        lines = [
            Line(name: "蛋白质", percent: p, low: 25, high: 35,
                 verdict: p < 25 ? "偏低，加个鸡蛋/鸡胸/牛奶" : (p > 35 ? "偏高" : "合适")),
            Line(name: "脂肪", percent: f, low: 20, high: 30,
                 verdict: f < 20 ? "偏低，太少会影响激素" : (f > 30 ? "偏高，少点油炸" : "合适")),
            Line(name: "碳水", percent: c, low: 40, high: 55,
                 verdict: c < 40 ? "偏低，容易没劲" : (c > 55 ? "偏高，主食减一点" : "合适"))
        ]
    }
}
