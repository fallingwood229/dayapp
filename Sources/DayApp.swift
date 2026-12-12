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
    @State private var showRenewAlert = false

    var body: some View {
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
        .onAppear {
            if SigningInfo.needsRenewal {
                showRenewAlert = true
            }
            guard !didRestore else { return }
            didRestore = true
            if selection != startTab {
                selection = startTab
            }
        }
        .alert("证书快到期了", isPresented: $showRenewAlert) {
            Button("知道了", role: .cancel) { }
        } message: {
            Text("预计 \(SigningInfo.expiryText) 失效。插上数据线、解锁手机，双击电脑桌面的「续签日程饮食」就能重新签 7 天，数据不会丢。")
        }
    }
}
