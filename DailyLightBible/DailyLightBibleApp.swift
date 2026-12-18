import SwiftUI
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif

@main
struct DailyLightBibleApp: App {
    @StateObject private var store = LightStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(colorScheme)
                .tint(Theme.gold)
        }
    }

    private var colorScheme: ColorScheme? {
        switch store.appearance {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: LightStore
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Today", systemImage: "sunrise") }
            BibleView()
                .tabItem { Label("Bible", systemImage: "book") }
            PrayView()
                .tabItem { Label("Pray", systemImage: "hands.sparkles") }
            LibraryView()
                .tabItem { Label("Library", systemImage: "books.vertical") }
            MoreView()
                .tabItem { Label("More", systemImage: "ellipsis.circle") }
        }
        .fullScreenCover(isPresented: Binding(
            get: { !store.onboarded },
            set: { if !$0 { store.onboarded = true } }
        )) {
            OnboardingView()
                .environmentObject(store)
        }
        .onAppear {
            NotificationManager.reschedule(store: store)
        }
        .onOpenURL { url in
            #if canImport(GoogleSignIn)
            _ = GIDSignIn.sharedInstance.handle(url)
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await store.auth.reconcile() }
            }
        }
    }
}
