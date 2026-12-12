import SwiftUI
import SwiftData

@main
struct DayApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [ScheduleItem.self, MealRecord.self])
    }
}

struct RootView: View {
    @AppStorage("startTab") private var startTab: Int = 0
    @State private var selection: Int = 0
    @State private var didRestore = false

    private var bannerColor: Color {
        guard let days = SigningInfo.daysLeft else { return .secondary }
        if days <= 1.5 { return .red }
        if days <= 3 { return .orange }
        return .secondary
    }

    private var bannerText: String {
        guard let days = SigningInfo.daysLeft else { return "证书剩余天数未知" }
        return String(format: "证书剩 %.1f 天", max(0, days))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal").font(.caption2)
                Text(bannerText).font(.caption2)
                Spacer()
                if SigningInfo.needsRenewal {
                    Text("该续签了").font(.caption2.weight(.semibold))
                }
            }
            .foregroundStyle(bannerColor)
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .background(bannerColor.opacity(0.10))

            TabView(selection: $selection) {
                ScheduleView()
                    .tag(0)
                    .tabItem { Label("日程", systemImage: "calendar") }

                DietView()
                    .tag(1)
                    .tabItem { Label("饮食", systemImage: "fork.knife") }

                HistoryView()
                    .tag(2)
                    .tabItem { Label("历史", systemImage: "chart.bar.xaxis") }

                SettingsView()
                    .tag(3)
                    .tabItem { Label("设置", systemImage: "gearshape") }
            }
        }
        .onAppear {
            guard !didRestore else { return }
            didRestore = true
            if selection != startTab {
                selection = startTab
            }
        }
    }
}
