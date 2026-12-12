import Foundation
import SwiftData

/// 日程条目
@Model
final class ScheduleItem {
    var title: String
    var notes: String
    var startAt: Date
    var hasAlarm: Bool
    var alarmID: UUID?
    var isDone: Bool
    var createdAt: Date

    init(title: String,
         notes: String = "",
         startAt: Date,
         hasAlarm: Bool = false,
         alarmID: UUID? = nil,
         isDone: Bool = false) {
        self.title = title
        self.notes = notes
        self.startAt = startAt
        self.hasAlarm = hasAlarm
        self.alarmID = alarmID
        self.isDone = isDone
        self.createdAt = Date()
    }
}

/// 一顿饭的记录（AI 识别结果）
@Model
final class MealRecord {
    var createdAt: Date
    var summary: String
    var detail: String
    var photo: Data?
    var kcal: Double
    var protein: Double
    var fat: Double
    var carbs: Double

    init(createdAt: Date = Date(),
         summary: String,
         detail: String,
         photo: Data? = nil,
         kcal: Double,
         protein: Double,
         fat: Double,
         carbs: Double) {
        self.createdAt = createdAt
        self.summary = summary
        self.detail = detail
        self.photo = photo
        self.kcal = kcal
        self.protein = protein
        self.fat = fat
        self.carbs = carbs
    }
}
