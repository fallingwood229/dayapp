import SwiftUI
import HealthKit

@main
struct HealthProbeApp: App {
    var body: some Scene {
        WindowGroup {
            ProbeView()
        }
    }
}

struct ProbeView: View {
    @State private var log: [String] = []
    private let store = HKHealthStore()

    private var canUse: Bool { HKHealthStore.isHealthDataAvailable() }

    private var writeTypes: Set<HKSampleType> {
        var set = Set<HKSampleType>()
        for id: HKQuantityTypeIdentifier in [.dietaryEnergyConsumed, .dietaryProtein,
                                             .dietaryFatTotal, .dietaryCarbohydrates] {
            if let t = HKQuantityType.quantityType(forIdentifier: id) { set.insert(t) }
        }
        return set
    }

    private var readTypes: Set<HKObjectType> {
        var set = Set<HKObjectType>()
        for id: HKQuantityTypeIdentifier in [.activeEnergyBurned, .basalEnergyBurned,
                                             .bodyMass, .height, .stepCount] {
            if let t = HKQuantityType.quantityType(forIdentifier: id) { set.insert(t) }
        }
        return set
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                HStack {
                    Text("设备支持 HealthKit：").bold()
                    Text(canUse ? "是" : "否")
                        .foregroundStyle(canUse ? .green : .red)
                }

                HStack(spacing: 10) {
                    Button("① 请求权限") { Task { await requestAuth() } }
                        .buttonStyle(.borderedProminent)
                    Button("② 写入 123") { Task { await writeTest() } }
                        .buttonStyle(.bordered)
                }
                HStack(spacing: 10) {
                    Button("③ 读活动能量") { Task { await readActive() } }
                        .buttonStyle(.bordered)
                    Button("④ 读体重") { Task { await readLatestBodyMass() } }
                        .buttonStyle(.bordered)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(log.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.caption.monospaced())
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(8)
                }
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("HealthKit 探针")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func add(_ line: String) {
        log.append("\(Date().formatted(date: .omitted, time: .standard))  \(line)")
    }

    private func requestAuth() async {
        guard canUse else { add("❌ 设备不支持 HealthKit"); return }
        add("→ 请求授权，类型数 \(writeTypes.count) 写 / \(readTypes.count) 读")
        do {
            try await store.requestAuthorization(toShare: writeTypes, read: readTypes)
            add("✅ requestAuthorization 调用成功（返回无异常）")
            add("   注意：苹果不告诉 App 用户是否点了“允许”，要看下一步能不能写")
        } catch {
            add("❌ 授权抛错：\(error.localizedDescription)")
            add("   完整错误：\(error)")
        }
    }

    private func writeTest() async {
        guard canUse else { add("❌ 设备不支持"); return }
        guard let type = HKQuantityType.quantityType(forIdentifier: .dietaryEnergyConsumed) else {
            add("❌ 拿不到 dietaryEnergyConsumed 类型"); return
        }
        let quantity = HKQuantity(unit: .kilocalorie(), doubleValue: 123)
        let now = Date()
        let sample = HKQuantitySample(type: type, quantity: quantity, start: now, end: now)
        do {
            try await store.save(sample)
            add("✅ 写入成功：123 千卡 膳食能量（去健康 App 看看有没有）")
        } catch {
            add("❌ 写入失败：\(error.localizedDescription)")
            add("   完整错误：\(error)")
            add("   如果这里报 authorizationDenied / notAuthorized，说明签名没带上 HealthKit 权限位")
        }
    }

    private func readActive() async {
        guard let type = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) else {
            add("❌ 拿不到 activeEnergyBurned 类型"); return
        }
        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date())
        do {
            let value: Double = try await withCheckedThrowingContinuation { cont in
                let query = HKStatisticsQuery(quantityType: type,
                                              quantitySamplePredicate: predicate,
                                              options: .cumulativeSum) { _, stats, error in
                    if let error {
                        cont.resume(throwing: error)
                        return
                    }
                    let sum = stats?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
                    cont.resume(returning: sum)
                }
                store.execute(query)
            }
            add("✅ 今日活动能量：\(Int(value)) 千卡")
            if value == 0 { add("   0 可能是真没数据，也可能没授权读取") }
        } catch {
            add("❌ 读取失败：\(error.localizedDescription)")
        }
    }

    private func readLatestBodyMass() async {
        guard let type = HKQuantityType.quantityType(forIdentifier: .bodyMass) else {
            add("❌ 拿不到 bodyMass 类型"); return
        }
        let predicate = HKQuery.predicateForSamples(withStart: nil, end: Date())
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        do {
            let weight: Double? = try await withCheckedThrowingContinuation { cont in
                let query = HKSampleQuery(sampleType: type, predicate: predicate,
                                          limit: 1, sortDescriptors: [sort]) { _, samples, error in
                    if let error {
                        cont.resume(throwing: error)
                        return
                    }
                    let sample = samples?.first as? HKQuantitySample
                    cont.resume(returning: sample?.quantity.doubleValue(for: .gramUnit(with: .kilo)))
                }
                store.execute(query)
            }
            if let weight {
                add("✅ 最新体重：\(String(format: "%.1f", weight)) kg")
            } else {
                add("⚠️ 查不到体重记录（健康 App 里没有，或没授权读取）")
            }
        } catch {
            add("❌ 读取体重失败：\(error.localizedDescription)")
        }
    }
}
