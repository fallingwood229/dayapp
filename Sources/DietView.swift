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
    @State private var showCamera = false
    @State private var analyzing = false
    @State private var errorText: String?
    @State private var justSaved: String?

    private var todayMeals: [MealRecord] {
        meals.filter { Calendar.current.isDateInToday($0.createdAt) }
    }

    private var todayKcal: Double { todayMeals.reduce(0) { $0 + $1.kcal } }
    private var todayProtein: Double { todayMeals.reduce(0) { $0 + $1.protein } }
    private var todayFat: Double { todayMeals.reduce(0) { $0 + $1.fat } }
    private var todayCarbs: Double { todayMeals.reduce(0) { $0 + $1.carbs } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        metric("热量", String(format: "%.0f", todayKcal), "千卡", .orange)
                        metric("蛋白", String(format: "%.0f", todayProtein), "g", .red)
                        metric("脂肪", String(format: "%.0f", todayFat), "g", .blue)
                        metric("碳水", String(format: "%.0f", todayCarbs), "g", .green)
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("今天")
                }

                Section {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 200)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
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

                    Button {
                        Task { await analyze() }
                    } label: {
                        HStack {
                            if analyzing { ProgressView().padding(.trailing, 4) }
                            Text(analyzing ? "识别中…" : "识别这一餐")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(image == nil || analyzing)

                    if let errorText {
                        Text(errorText)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    if let justSaved {
                        Text(justSaved)
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }
                } header: {
                    Text("记一餐")
                }

                Section {
                    if todayMeals.isEmpty {
                        Text("今天还没有记录")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(todayMeals) { meal in
                        mealRow(meal)
                    }
                    .onDelete { indexSet in
                        for index in indexSet {
                            let meal = todayMeals[index]
                            context.delete(meal)
                        }
                        try? context.save()
                    }
                } header: {
                    Text("今天的记录")
                }
            }
            .navigationTitle("饮食")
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
        guard let image else { return }
        analyzing = true
        errorText = nil
        justSaved = nil
        defer { analyzing = false }

        do {
            let nutrition = try await DeepSeekClient(apiKey: apiKey).analyzeFood(image: image)
            let photoData = DeepSeekClient.jpegBase64(image).flatMap { Data(base64Encoded: $0) }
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
