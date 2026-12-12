import SwiftUI
import SwiftData
import PhotosUI
import UIKit

struct DietView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \MealRecord.createdAt, order: .reverse) private var meals: [MealRecord]
    @AppStorage("deepseekKey") private var apiKey: String = ""

    @State private var pickerItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var note: String = ""
    @State private var showCamera = false
    @State private var analyzing = false
    @State private var errorText: String?
    @State private var justSaved: String?

    private var profile: UserProfile { UserProfile.load() }

    private var todayMeals: [MealRecord] {
        meals.filter { Calendar.current.isDateInToday($0.createdAt) }
    }

    private var todayKcal: Double { todayMeals.reduce(0) { $0 + $1.kcal } }
    private var todayProtein: Double { todayMeals.reduce(0) { $0 + $1.protein } }
    private var todayFat: Double { todayMeals.reduce(0) { $0 + $1.fat } }
    private var todayCarbs: Double { todayMeals.reduce(0) { $0 + $1.carbs } }

    private var remaining: Double { profile.targetCalories - todayKcal }

    private var trimmedNote: String {
        note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canAnalyze: Bool { image != nil || !trimmedNote.isEmpty }
    private var progress: Double {
        guard profile.targetCalories > 0 else { return 0 }
        return min(1.2, todayKcal / profile.targetCalories)
    }
    private var overLimit: Bool { todayKcal > profile.targetCalories }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if profile.isComplete {
                        targetBlock
                        Divider()
                        analysisBlock
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("先在设置里填身高体重年龄")
                                .font(.subheadline.weight(.medium))
                            Text("填完才能算出每日热量目标和饮食结构建议")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("今日目标")
                }

                Section {
                    HStack(spacing: 14) {
                        metric("摄入", String(format: "%.0f", todayKcal), "千卡", overLimit ? .red : .orange)
                        metric("蛋白", String(format: "%.0f", todayProtein), "g", .red)
                        metric("脂肪", String(format: "%.0f", todayFat), "g", .blue)
                        metric("碳水", String(format: "%.0f", todayCarbs), "g", .green)
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("今天已吃")
                }

                Section {
                    if let image {
                        ZStack(alignment: .topTrailing) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 200)
                                .clipShape(RoundedRectangle(cornerRadius: 12))

                            Button {
                                withAnimation { self.image = nil }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title2)
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.35))
                            }
                            .padding(8)
                        }
                        .listRowInsets(EdgeInsets())
                    }

                    HStack(spacing: 12) {
                        Button {
                            showCamera = true
                        } label: {
                            Label("拍照", systemImage: "camera.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label("相册", systemImage: "photo.on.rectangle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        TextField("没拍照也能记：中午一碗牛肉面，加个卤蛋",
                                  text: $note, axis: .vertical)
                            .lineLimit(1...4)
                            .textInputAutocapitalization(.never)
                            .onChange(of: note) { _, _ in
                                justSaved = nil
                                errorText = nil
                            }
                        Text("打字描述或照片旁的补充都行，越具体算得越准（分量、做法、有没有加油炸）")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }

                    Button {
                        Task { await analyze() }
                    } label: {
                        HStack {
                            if analyzing { ProgressView().padding(.trailing, 4) }
                            Text(analyzing ? "识别中…" : (image == nil ? "按文字识别" : "识别这一餐"))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canAnalyze || analyzing)

                    if let errorText {
                        Text(errorText).font(.footnote).foregroundStyle(.red)
                    }
                    if let justSaved {
                        Text(justSaved).font(.footnote).foregroundStyle(.green)
                    }
                } header: {
                    Text("记一餐")
                }

                Section {
                    if todayMeals.isEmpty {
                        Text("今天还没有记录").foregroundStyle(.secondary)
                    }
                    ForEach(todayMeals) { meal in
                        mealRow(meal)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    context.delete(meal)
                                    try? context.save()
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    context.delete(meal)
                                    try? context.save()
                                } label: {
                                    Label("删除这条", systemImage: "trash")
                                }
                            }
                    }
                    if todayMeals.count > 1 {
                        Button(role: .destructive) {
                            for meal in todayMeals {
                                context.delete(meal)
                            }
                            try? context.save()
                        } label: {
                            Label("清空今天全部记录", systemImage: "trash.slash")
                                .font(.footnote)
                        }
                    }
                } header: {
                    Text("今天的记录（左滑或长按可删除）")
                }
            }
            .navigationTitle("饮食")
            .scrollDismissesKeyboard(.interactively)
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { picked in
                    image = picked
                    justSaved = nil
                    errorText = nil
                }
            }
            .onChange(of: pickerItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let ui = UIImage(data: data) {
                        image = ui
                        justSaved = nil
                        errorText = nil
                    }
                }
            }
        }
    }

    // MARK: - 目标区块

    private var targetBlock: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(Color.orange.opacity(0.15), lineWidth: 11)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(overLimit ? Color.red : Color.orange,
                            style: StrokeStyle(lineWidth: 11, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 1) {
                    Text("\(Int(abs(remaining)))")
                        .font(.title3.bold())
                        .foregroundStyle(overLimit ? .red : .primary)
                    Text(overLimit ? "超出" : "剩余")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 96, height: 96)

            VStack(alignment: .leading, spacing: 6) {
                Text("目标 \(Int(profile.targetCalories)) 千卡")
                    .font(.subheadline.weight(.medium))
                Text("已摄入 \(Int(todayKcal)) 千卡")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("基础代谢 \(Int(profile.bmr)) · 总消耗 \(Int(profile.tdee))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }

    private var analysisBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            macroBar("蛋白质", todayProtein, profile.proteinG, .red)
            macroBar("脂肪", todayFat, profile.fatG, .blue)
            macroBar("碳水", todayCarbs, profile.carbG, .green)

            if todayKcal > 0 {
                let analysis = DietAnalysis(protein: todayProtein, fat: todayFat, carbs: todayCarbs)
                VStack(alignment: .leading, spacing: 4) {
                    Text("结构分析").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(analysis.lines) { line in
                        HStack(spacing: 6) {
                            Circle().fill(line.color).frame(width: 6, height: 6)
                            Text("\(line.name) \(Int(line.percent))%")
                                .font(.caption)
                            Text("(建议 \(Int(line.low))-\(Int(line.high))%)")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            Text(line.verdict)
                                .font(.caption2)
                                .foregroundStyle(line.color)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func macroBar(_ name: String, _ value: Double, _ target: Double, _ color: Color) -> some View {
        let ratio = target > 0 ? min(1.0, value / target) : 0
        let over = target > 0 && value > target
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(name).font(.caption)
                Spacer()
                Text("\(Int(value)) / \(Int(target)) g")
                    .font(.caption2)
                    .foregroundStyle(over ? .red : .secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15))
                    Capsule()
                        .fill(over ? Color.red : color)
                        .frame(width: geo.size.width * ratio)
                }
            }
            .frame(height: 6)
        }
    }

    // MARK: - 小组件

    private func metric(_ title: String, _ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.headline).foregroundStyle(color)
            Text(unit).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func mealRow(_ meal: MealRecord) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if let data = meal.photo, let ui = UIImage(data: data) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.orange.opacity(0.12))
                    .frame(width: 54, height: 54)
                    .overlay {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: 18))
                            .foregroundStyle(.orange.opacity(0.8))
                    }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(meal.summary).font(.subheadline.weight(.medium))
                Text(meal.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                Text("\(Int(meal.kcal)) 千卡 · 蛋白 \(Int(meal.protein))g · 脂肪 \(Int(meal.fat))g · 碳水 \(Int(meal.carbs))g")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(meal.createdAt, format: .dateTime.hour().minute())
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }

    private func analyze() async {
        guard canAnalyze else { return }
        analyzing = true
        errorText = nil
        justSaved = nil
        defer { analyzing = false }

        let currentImage = image
        let currentNote = trimmedNote.isEmpty ? nil : trimmedNote

        do {
            let nutrition = try await DeepSeekClient(apiKey: apiKey)
                .analyzeFood(image: currentImage, note: currentNote)
            let photoData = currentImage.flatMap { DeepSeekClient.jpegBase64($0) }
                .flatMap { Data(base64Encoded: $0) }
            let record = MealRecord(summary: nutrition.summary,
                                    detail: nutrition.detail,
                                    photo: photoData,
                                    kcal: nutrition.kcal,
                                    protein: nutrition.protein,
                                    fat: nutrition.fat,
                                    carbs: nutrition.carbs)
            context.insert(record)
            try? context.save()
            justSaved = "已记录：\(nutrition.summary)"
            note = ""
            withAnimation { image = nil }
        } catch {
            errorText = error.localizedDescription
        }
    }
}

/// 简易相机（UIImagePickerController 包装）
struct CameraPicker: UIViewControllerRepresentable {
    var onPicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onPicked(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
