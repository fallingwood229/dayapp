import SwiftUI
import SwiftData

struct ScheduleView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ScheduleItem.startAt) private var items: [ScheduleItem]

    @State private var showAdd = false
    @State private var editingItem: ScheduleItem?
    @State private var alarmError: String?

    private var days: [Date] {
        let starts = Set(items.map { Calendar.current.startOfDay(for: $0.startAt) })
        return starts.sorted()
    }

    private func items(on day: Date) -> [ScheduleItem] {
        items.filter { Calendar.current.isDate($0.startAt, inSameDayAs: day) }
    }

    var body: some View {
        NavigationStack {
            List {
                if items.isEmpty {
                    Text("还没有日程，点右上角 + 加一条")
                        .foregroundStyle(.secondary)
                }
                ForEach(days, id: \.self) { day in
                    Section {
                        ForEach(items(on: day)) { item in
                            row(item)
                        }
                        .onDelete { indexSet in
                            delete(indexSet, in: day)
                        }
                    } header: {
                        Text(dayTitle(day))
                    }
                }
                if let alarmError {
                    Section {
                        Text(alarmError).font(.footnote).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("日程")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                ScheduleEditor(item: nil) { message in
                    alarmError = message
                }
            }
            .sheet(item: $editingItem) { item in
                ScheduleEditor(item: item) { message in
                    alarmError = message
                }
            }
        }
    }

    private func dayTitle(_ day: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        if Calendar.current.isDateInToday(day) { return "今天" }
        if Calendar.current.isDateInTomorrow(day) { return "明天" }
        if Calendar.current.isDateInYesterday(day) { return "昨天" }
        formatter.dateFormat = "M月d日 EEEE"
        return formatter.string(from: day)
    }

    private func row(_ item: ScheduleItem) -> some View {
        HStack(spacing: 12) {
            Button {
                item.isDone.toggle()
                try? context.save()
            } label: {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isDone ? .green : .secondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .strikethrough(item.isDone)
                    .foregroundStyle(item.isDone ? .secondary : .primary)
                HStack(spacing: 6) {
                    Text(item.startAt, format: .dateTime.hour().minute())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if item.hasAlarm {
                        Label("闹钟", systemImage: "bell.badge.fill")
                            .labelStyle(.titleAndIcon)
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    if !item.notes.isEmpty {
                        Text(item.notes)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            editingItem = item
        }
    }

    private func delete(_ indexSet: IndexSet, in day: Date) {
        let dayItems = items(on: day)
        for index in indexSet {
            let item = dayItems[index]
            if let alarmID = item.alarmID {
                AlarmScheduler.cancel(alarmID)
            }
            context.delete(item)
        }
        try? context.save()
    }
}

/// 新建 / 编辑二合一
struct ScheduleEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// nil = 新建
    let item: ScheduleItem?
    var onAlarmIssue: (String) -> Void = { _ in }

    @State private var title: String = ""
    @State private var notes: String = ""
    @State private var startAt: Date = Date().addingTimeInterval(3600)
    @State private var wantAlarm: Bool = false
    @State private var saving = false

    private var isEditing: Bool { item != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("做什么（如：交作业 / 吃饭）", text: $title)
                    TextField("备注（可选）", text: $notes)
                }

                Section {
                    DatePicker("时间", selection: $startAt, displayedComponents: [.date, .hourAndMinute])
                }

                Section {
                    Toggle(isOn: $wantAlarm) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("响铃闹钟")
                            Text("到点用系统闹钟叫你，静音和专注模式下也会响")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if isEditing {
                    Section {
                        Button(role: .destructive) {
                            deleteItem()
                        } label: {
                            Label("删除这条日程", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "编辑日程" : "新日程")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "保存中…" : "保存") {
                        Task { await save() }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || saving)
                }
            }
            .onAppear {
                if let item {
                    title = item.title
                    notes = item.notes
                    startAt = item.startAt
                    wantAlarm = item.hasAlarm
                }
            }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }

        let target: ScheduleItem
        if let item {
            target = item
            target.title = title
            target.notes = notes
            target.startAt = startAt
        } else {
            target = ScheduleItem(title: title, notes: notes, startAt: startAt)
            context.insert(target)
        }

        // 先把旧的闹钟拆掉，避免改时间后旧闹钟还在
        if let oldID = target.alarmID {
            AlarmScheduler.cancel(oldID)
            target.alarmID = nil
            target.hasAlarm = false
        }

        if wantAlarm {
            let granted = await AlarmScheduler.ensureAuthorization()
            if granted {
                do {
                    let id = try await AlarmScheduler.schedule(title: title, at: startAt)
                    target.hasAlarm = true
                    target.alarmID = id
                } catch {
                    onAlarmIssue("闹钟没排上：\(error.localizedDescription)")
                }
            } else {
                onAlarmIssue("没拿到闹钟权限，这条只当普通日程。去 设置 > 隐私与安全性 > 闹钟 打开。")
            }
        }

        try? context.save()
        dismiss()
    }

    private func deleteItem() {
        guard let item else { return }
        if let alarmID = item.alarmID {
            AlarmScheduler.cancel(alarmID)
        }
        context.delete(item)
        try? context.save()
        dismiss()
    }
}
