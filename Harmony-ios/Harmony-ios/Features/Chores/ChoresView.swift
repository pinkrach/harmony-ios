import SwiftUI

/// The chore wheel, then one-off chores: yours grouped by room, or everyone's shared ones.
struct ChoresView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var scope = Scope.mine
    @State private var collapsed: Set<Room> = []
    @State private var addingChore = false
    @State private var complaining = false

    enum Scope: String, CaseIterable { case mine = "Mine", everyone = "Everyone" }

    var body: some View {
        ScrollView {
            Group {
                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: 20) {
                        ChoreWheelCard().frame(width: 400)
                        choreList
                    }
                } else {
                    VStack(spacing: 20) {
                        ChoreWheelCard()
                        choreList
                    }
                }
            }
            .padding()
            .padding(.bottom, 80)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .harmonyScreen("Chores")
        .safeAreaInset(edge: .bottom) { actionBar }
        .sheet(isPresented: $addingChore) { NewChoreView() }
        .sheet(isPresented: $complaining) { FileComplaintView() }
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            Button { complaining = true } label: {
                Label("Complaint", systemImage: "megaphone.fill")
            }
            .buttonStyle(.chunkyRose)
            Spacer()
            Button { addingChore = true } label: {
                Label("New chore", systemImage: "plus")
            }
            .buttonStyle(.chunky)
        }
        .padding(.horizontal)
        .padding(.bottom, 4)
        .bottomBarFade()
    }

    // MARK: List

    private var choreList: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Show", selection: $scope) {
                ForEach(Scope.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)

            switch scope {
            case .mine: myChores
            case .everyone: everyonesChores
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var myChores: some View {
        let mine = store.myChores
        if mine.isEmpty {
            emptyState("No chores of your own yet. Tap New chore to add one.")
        }
        ForEach(Room.allCases) { room in
            let list = mine.filter { $0.room == room }.sorted { ($0.isDone ? 1 : 0, $0.dueAt) < ($1.isDone ? 1 : 0, $1.dueAt) }
            if !list.isEmpty {
                let open = !collapsed.contains(room)
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        withAnimation(.snappy) {
                            if open { collapsed.insert(room) } else { collapsed.remove(room) }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: room.symbol)
                                .foregroundStyle(Color.brand)
                                .frame(width: 36, height: 36)
                                .background(Color.brandSoft, in: .rect(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 0) {
                                Text(room.title).headline(.headline).foregroundStyle(Color.ink)
                                let todo = list.filter { !$0.isDone }.count
                                Text(todo == 0 ? "All done" : "\(todo) to do").font(.footnote).foregroundStyle(Color.inkMuted)
                            }
                            Spacer()
                            Image(systemName: "chevron.down")
                                .rotationEffect(.degrees(open ? 0 : -90))
                                .foregroundStyle(Color.inkMuted)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(open ? "Collapses \(room.title)" : "Expands \(room.title)")

                    if open {
                        ForEach(list) { ChoreRow(chore: $0) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var everyonesChores: some View {
        let shared = store.sharedChores.sorted { ($0.isDone ? 1 : 0, $0.dueAt) < ($1.isDone ? 1 : 0, $1.dueAt) }
        if shared.isEmpty { emptyState("No shared chores yet.") }
        ForEach(shared) { ChoreRow(chore: $0, showOwner: true) }
    }

    private func emptyState(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.inkMuted)
            .card()
    }
}

/// One chore. You can check off your own; for others you see who and when.
struct ChoreRow: View {
    @Environment(HouseholdStore.self) private var store
    var chore: Chore
    var showOwner = false

    var body: some View {
        let late = chore.isLate(now: .now)
        let mine = chore.ownerID == store.meID
        HStack(spacing: 12) {
            ChoreIcon(symbol: chore.symbol, tint: chore.isDone ? .leaf : .brand, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(chore.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(chore.isDone ? Color.inkMuted : Color.ink)
                    .strikethrough(chore.isDone)
                HStack(spacing: 6) {
                    if showOwner && !mine {
                        AvatarView(roommate: store.roommate(chore.ownerID), size: 18)
                    }
                    Text(subtitle(mine: mine))
                        .font(.footnote)
                        .foregroundStyle(Color.inkMuted)
                    if late {
                        LateTag()
                    }
                }
            }
            Spacer(minLength: 0)
            if mine {
                Button {
                    store.send(.setChoreDone(choreID: chore.id, done: !chore.isDone))
                } label: {
                    CheckCircle(isOn: chore.isDone)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(chore.isDone ? "Mark \(chore.title) not done" : "Mark \(chore.title) done")
            } else if chore.isDone {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(Color.leaf)
                    .accessibilityLabel("Done")
            }
        }
        .padding(12)
        .background(Color.surface, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.hairline))
        .opacity(chore.isDone ? 0.7 : 1)
        .contextMenu {
            if chore.creatorID == store.meID {
                Button("Delete", systemImage: "trash", role: .destructive) { store.send(.deleteChore(choreID: chore.id)) }
            }
        }
    }

    private func subtitle(mine: Bool) -> String {
        let who = showOwner && !mine ? "\(store.name(chore.ownerID)) · " : (chore.isPrivate ? "Only you · " : "Shared · ")
        return who + dueLabel
    }

    private var dueLabel: String {
        let cal = Calendar.current
        let day: String
        if cal.isDateInToday(chore.dueAt) { day = "Today" }
        else if cal.isDateInTomorrow(chore.dueAt) { day = "Tomorrow" }
        else if cal.isDateInYesterday(chore.dueAt) { day = "Yesterday" }
        else { day = chore.dueAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
        return chore.hasDueTime ? "\(day) · \(chore.dueAt.formatted(date: .omitted, time: .shortened))" : day
    }
}

/// Add a one-off chore.
struct NewChoreView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var presetDate: Date? = nil

    @State private var title = ""
    @State private var room = Room.kitchen
    @State private var isPrivate = false
    @State private var ownerID: UUID?
    @State private var day = Date.now
    @State private var hasTime = false
    @State private var time = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now) ?? .now

    var body: some View {
        NavigationStack {
            Form {
                Section("What needs doing?") {
                    TextField("e.g. Take out the recycling", text: $title)
                }
                Section("Which room?") {
                    Picker("Room", selection: $room) {
                        ForEach(Room.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                }
                Section {
                    Picker("Who can see it?", selection: $isPrivate) {
                        Label("Everyone", systemImage: "person.3.fill").tag(false)
                        Label("Only me", systemImage: "lock.fill").tag(true)
                    }
                    if !isPrivate {
                        Picker("Who’s doing it?", selection: $ownerID) {
                            ForEach(store.roommates) { roommate in
                                Text(roommate.id == store.meID ? "Me" : roommate.name).tag(UUID?.some(roommate.id))
                            }
                        }
                    }
                } footer: {
                    Text(isPrivate ? "Only you will see this one. It doesn’t count toward home health." : "Your roommates can see it, and it counts toward home health if it’s late.")
                }
                Section("When is it due?") {
                    DatePicker("Day", selection: $day, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                    Toggle("Add a time", isOn: $hasTime.animation())
                    if hasTime {
                        DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    }
                }
            }
            .navigationTitle("New chore")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: add)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                ownerID = store.meID
                if let presetDate { day = presetDate }
            }
        }
    }

    private func add() {
        let cal = Calendar.current
        var due = cal.startOfDay(for: day)
        if hasTime {
            let parts = cal.dateComponents([.hour, .minute], from: time)
            due = cal.date(bySettingHour: parts.hour ?? 9, minute: parts.minute ?? 0, second: 0, of: due) ?? due
        }
        store.send(.addChore(Chore(id: UUID(), title: title.trimmingCharacters(in: .whitespaces), symbol: room.choreSymbol, room: room,
                                   dueAt: due, hasDueTime: hasTime, isPrivate: isPrivate,
                                   creatorID: store.meID, ownerID: isPrivate ? store.meID : (ownerID ?? store.meID))))
        dismiss()
    }
}

#Preview {
    NavigationStack { ChoresView() }
        .environment(HouseholdStore.preview)
}
