import SwiftUI
import SwiftData
import Charts

struct HistoryView: View {
    @Query(sort: \MealRecord.createdAt, order: .reverse) private var meals: [MealRecord]
    @State private var rangeDays = 7

    private var profile: UserProfile { UserProfile.load() }

    private struct DaySummary: Identifiable {
        let day: Date
        let kcal: Double
        let protein: Double
        let fat: Double
        let carbs: Double
        let count: Int
        var id: Date { day }
    }

    /// 范围内的每日汇总，按日期倒序
    private var summaries: [DaySummary] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let cutoff = calendar.date(byAdding: .day, value: -(rangeDays - 1), to: today) else {
            return []
        }
        let filtered = meals.filter { $0.createdAt >= cutoff }
        let groups = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.createdAt) }
        return groups.map { day, list in
            DaySummary(day: day,
                       kcal: list.reduce(0) { $0 + $1.kcal },
                       protein: list.reduce(0) { $0 + $1.protein },
                       fat: list.reduce(0) { $0 + $1.fat },
                       carbs: list.reduce(0) { $0 + $1.carbs },
                       count: list.count)
        }
        .sorted { $0.day > $1.day }
    }

    private var ascending: [DaySummary] {
        summaries.sorted { $0.day < $1.day }
    }

    private var recordDays: Int { summaries.count }

    private var averageKcal: Double {
        recordDays > 0 ? summaries.reduce(0) { $0 + $1.kcal } / Double(recordDays) : 0
    }

    private var onTargetDays: Int {
        guard profile.targetCalories > 0 else { return 0 }
        return summaries.filter { $0.kcal <= profile.targetCalories }.count
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("范围", selection: $rangeDays) {
                        Text("7 天").tag(7)
                        Text("30 天").tag(30)
                    }
                    .pickerStyle(.segmented)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

                Section {
                    if ascending.isEmpty {
                        Text("所选范围内没有记录")
                            .foregroundStyle(.secondary)
                    } else {
                        Chart {
                            ForEach(ascending) { point in
                                BarMark(
                                    x: .value("日期", point.day, unit: .day),
                                    y: .value("千卡", point.kcal)
                                )
                                .foregroundStyle(point.kcal > profile.targetCalories ? Color.red.opacity(0.75)
                                                 : Color.orange.opacity(0.75))
                                .cornerRadius(3)
                            }
                            if profile.targetCalories > 0 {
                                RuleMark(y: .value("目标", profile.targetCalories))
                                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5]))
                                    .foregroundStyle(.blue)
                                    .annotation(position: .top, alignment: .leading) {
                                        Text("目标 \(Int(profile.targetCalories))")
                                            .font(.caption2)
                                            .foregroundStyle(.blue)
                                    }
                            }
                        }
                        .chartYAxisLabel("千卡")
                        .frame(height: 200)
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("每日热量")
                } footer: {
                    if profile.targetCalories <= 0 {
                        Text("想看到目标线，先去设置里填身体参数")
                    }
                }

                Section {
                    HStack(spacing: 12) {
                        stat("记录天数", "\(recordDays)", "/\(rangeDays)")
                        stat("日均热量", "\(Int(averageKcal))", "千卡")
                        stat("达标天数", "\(onTargetDays)", "天")
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("汇总")
                }

                Section {
                    if summaries.isEmpty {
                        Text("还没有记录").foregroundStyle(.secondary)
                    }
                    ForEach(summaries) { day in
                        dayRow(day)
                    }
                } header: {
                    Text("按天明细")
                }
            }
            .navigationTitle("历史")
        }
    }

    private func stat(_ title: String, _ value: String, _ unit: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.headline)
            Text(unit).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func dayRow(_ day: DaySummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(dayTitle(day.day)).font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Int(day.kcal)) 千卡")
                    .font(.subheadline)
                    .foregroundStyle(day.kcal > profile.targetCalories && profile.targetCalories > 0 ? .red : .primary)
            }
            Text("蛋白 \(Int(day.protein))g · 脂肪 \(Int(day.fat))g · 碳水 \(Int(day.carbs))g · \(day.count) 餐")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private func dayTitle(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "今天" }
        if calendar.isDateInYesterday(date) { return "昨天" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"
        return f.string(from: date)
    }
}
