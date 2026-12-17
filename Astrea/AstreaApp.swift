import SwiftUI

@main
struct AstreaApp: App {
    @StateObject private var vm = AppState()

    init() {
        let tab = UITabBarAppearance()
        tab.configureWithTransparentBackground()
        tab.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        tab.backgroundColor = UIColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 0.75)
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont(name: "IBMPlexSansThai-Regular", size: 11) ?? .systemFont(ofSize: 11)]
        for l in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            l.normal.titleTextAttributes = attrs; l.selected.titleTextAttributes = attrs
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
    }

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(vm).preferredColorScheme(.dark).tint(C.cream)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var vm: AppState
    @State private var tab = Self.initialTab
    @State private var placeOpen = false
    @State private var immersive = false

    /// Lets automated screenshots open a given tab: launch with `-tab sky`.
    private static var initialTab: Int {
        switch UserDefaults.standard.string(forKey: "tab") { case "sky": 1; case "calendar": 2; case "about": 3; default: 0 }
    }

    var body: some View {
        TabView(selection: $tab) {
            MoonView(onPlace: { placeOpen = true }, onSky: { tab = 1 })
                .tabItem { Label("ดวงจันทร์", systemImage: "moon") }.tag(0)
            SkyView(onPlace: { placeOpen = true }, immersive: $immersive)
                .toolbar(immersive ? .hidden : .visible, for: .tabBar)
                .tabItem { Label("ท้องฟ้า", systemImage: "sparkles") }.tag(1)
            CalendarView(onPick: { tab = 0 })
                .tabItem { Label("ปฏิทิน", systemImage: "calendar") }.tag(2)
            AboutView()
                .tabItem { Label("เกี่ยวกับ", systemImage: "info.circle") }.tag(3)
        }
        .background(C.bg.ignoresSafeArea())
        .sheet(isPresented: $placeOpen) { PlaceSheet() }
        .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { _ in vm.tick() }
    }
}
