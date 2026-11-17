import SwiftUI

enum AppTab: Hashable {
    case home, calendar, chores, bills, supplies
}

/// Lets one screen send you to another, like Home's "Go to chores".
@Observable
final class Router {
    var tab: AppTab = .home
}

/// A tab bar on iPhone and a sidebar on iPad, from the same code.
struct MainTabView: View {
    @Environment(HouseholdStore.self) private var store
    @State private var router = Router()

    var body: some View {
        @Bindable var router = router
        @Bindable var store = store

        TabView(selection: $router.tab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                NavigationStack { HomeView() }
            }
            Tab("Calendar", systemImage: "calendar", value: AppTab.calendar) {
                NavigationStack { CalendarView() }
            }
            Tab("Chores", systemImage: "checklist", value: AppTab.chores) {
                NavigationStack { ChoresView() }
            }
            Tab("Bills", systemImage: "wallet.bifold.fill", value: AppTab.bills) {
                NavigationStack { BillsView() }
            }
            Tab("Supplies", systemImage: "basket.fill", value: AppTab.supplies) {
                NavigationStack { SuppliesView() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabViewSidebarHeader {
            HStack(spacing: 8) {
                PipView(size: 36)
                Text("Harmony").headline(.title2).foregroundStyle(Color.brand)
            }
        }
        .environment(router)
        .alert("That didn’t work", isPresented: Binding(get: { store.lastError != nil }, set: { if !$0 { store.lastError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.lastError ?? "")
        }
    }
}

/// The background, title and profile button every tab shares.
struct HarmonyScreen: ViewModifier {
    var title: String
    @Environment(HouseholdStore.self) private var store
    @State private var showProfile = false

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(Color.canvas)
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showProfile = true } label: {
                        AvatarView(roommate: store.me, size: 32)
                    }
                    .accessibilityLabel("Your profile and household")
                }
            }
            .sheet(isPresented: $showProfile) {
                ProfileView()
            }
    }
}

extension View {
    func harmonyScreen(_ title: String) -> some View {
        modifier(HarmonyScreen(title: title))
    }
}

#Preview("iPhone") {
    MainTabView()
        .environment(HouseholdStore.preview)
        .environment(AppSession())
}
