import SwiftUI

/// Your profile, your household and its invite code.
struct ProfileView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var notifyChores = true
    @State private var notifyCalendar = true
    @State private var notifyMoney = true
    @State private var confirmLeave = false
    @FocusState private var editingName: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        AvatarView(roommate: store.me, size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            TextField("Your name", text: $name)
                                .headline(.title3)
                                .textContentType(.givenName)
                                .submitLabel(.done)
                                .focused($editingName)
                                .onSubmit(save)
                            Text(store.household.name).foregroundStyle(Color.inkMuted)
                        }
                        if editingName || nameChanged {
                            Button("Save", action: save)
                                .buttonStyle(.pill)
                                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                } footer: {
                    Text("Tap your name to change it. Your roommates see the new name everywhere.")
                }

                Section {
                    HStack {
                        Text(store.household.inviteCode)
                            .font(.system(.title2, design: .monospaced, weight: .bold))
                        Spacer()
                        ShareLink(item: "Join \(store.household.name) on Harmony with the code \(store.household.inviteCode)") {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                } header: {
                    Text("Invite code")
                } footer: {
                    Text("Up to \(Household.maxRoommates) roommates can join with this code. It never changes.")
                }

                Section("Roommates (\(store.roommates.count)/\(Household.maxRoommates))") {
                    ForEach(store.roommates) { roommate in
                        HStack {
                            AvatarView(roommate: roommate, size: 30)
                            Text(roommate.id == store.meID ? "\(roommate.name) (you)" : roommate.name)
                            Spacer()
                            Text(roommate.isHome ? "Home" : "Away").font(.footnote).foregroundStyle(Color.inkMuted)
                        }
                    }
                }

                Section("Notify me about") {
                    Toggle("Chores", isOn: $notifyChores)
                    Toggle("Calendar", isOn: $notifyCalendar)
                    Toggle("Bills", isOn: $notifyMoney)
                }

                Section {
                    Button("Leave household", role: .destructive) { confirmLeave = true }
                    Button("Sign out") { session.signOut() }
                }
            }
            .onAppear {
                name = session.profile.name
                notifyChores = session.profile.notifyChores
                notifyCalendar = session.profile.notifyCalendar
                notifyMoney = session.profile.notifyMoney
            }
            .onChange(of: notifyChores) { save() }
            .onChange(of: notifyCalendar) { save() }
            .onChange(of: notifyMoney) { save() }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Leave \(store.household.name)?", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Leave", role: .destructive) { session.leaveHousehold() }
            } message: {
                Text("Your open chores become unassigned, and your future reservations are removed. What you owe stays.")
            }
        }
    }

    private var nameChanged: Bool {
        name.trimmingCharacters(in: .whitespaces) != session.profile.name
    }

    /// Saves the name and notification settings together.
    private func save() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        var updated = session.profile
        updated.name = clean
        updated.notifyChores = notifyChores
        updated.notifyCalendar = notifyCalendar
        updated.notifyMoney = notifyMoney
        guard updated != session.profile else { editingName = false; return }
        session.saveProfile(updated)
        editingName = false
    }
}
