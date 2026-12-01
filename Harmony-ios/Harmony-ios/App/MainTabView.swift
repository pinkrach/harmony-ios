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
    @Environment(\.scenePhase) private var scenePhase
    @State private var celebrations = 0
    @State private var cheering = false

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
        // Finishing everything gets confetti, a happy Pip and a buzz.
        .overlay { ConfettiBurst(trigger: celebrations) }
        .overlay(alignment: .top) {
            if cheering {
                HStack(spacing: 10) {
                    PipView(mood: .cheer, size: 44)
                    Text("All your chores are done! 🎉")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(Color.ink)
                }
                .padding(.leading, 8)
                .padding(.trailing, 18)
                .padding(.vertical, 6)
                .glassEffect(.regular, in: .capsule)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        // Online only (ADR 0001): say so plainly when the network drops. Edits are paused in HouseholdStore.send.
        .overlay(alignment: .top) {
            if store.isOffline {
                Label("You’re offline. Changes are paused.", systemImage: "wifi.slash")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect(.regular.tint(Color.butter.opacity(0.5)), in: .capsule)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.bouncy, value: store.isOffline)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.refresh() } }
        }
        .onChange(of: store.isOffline) { _, offline in
            if !offline { Task { await store.refresh() } }
        }
        .sensoryFeedback(.success, trigger: celebrations)
        .onChange(of: store.allMyChoresDone) { _, done in
            guard done else { return }
            celebrations += 1
            withAnimation(.bouncy) { cheering = true }
            Task {
                try? await Task.sleep(for: .seconds(2.8))
                withAnimation(.smooth) { cheering = false }
            }
        }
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
            .background(HarmonyBackground())
            .refreshable { await store.refresh() }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    StreakChip(count: store.myStreak, unit: store.streakUnit)
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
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
