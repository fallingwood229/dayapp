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
    var body: some View {
        TabView {
            ScheduleView()
                .tabItem { Label("日程", systemImage: "calendar") }

            DietView()
                .tabItem { Label("饮食", systemImage: "fork.knife") }

            HistoryView()
                .tabItem { Label("历史", systemImage: "chart.bar.xaxis") }

            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
    }
}
