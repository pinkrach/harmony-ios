import SwiftUI

@main
struct HarmonyApp: App {
    @State private var session = AppSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .fontDesign(.rounded)
                .tint(.brand)
        }
    }
}

/// Picks the right screen for where the person is: splash, sign in, choosing a household, or the app.
struct RootView: View {
    @Environment(AppSession.self) private var session

    var body: some View {
        ZStack {
            switch session.stage {
            case .splash:
                SplashView()
                    .transition(.opacity)
            case .signedOut:
                SignInView()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .choosingHousehold:
                HouseholdChoiceView()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .inHousehold(let store):
                MainTabView()
                    .environment(store)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.35), value: session.stageKey)
    }
}
