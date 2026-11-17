import SwiftUI

/// The pie of slices, each colored by the roommate who owns it this turn.
struct WheelGraphic: View {
    var slices: [Slice]
    var owners: [UUID: Roommate]
    var centerText: String
    var highlight: UUID?

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let count = max(slices.count, 1)
            let step = 360.0 / Double(count)
            ZStack {
                ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                    let start = Angle.degrees(Double(index) * step - 90)
                    let end = Angle.degrees(Double(index + 1) * step - 90)
                    let owner = owners[slice.id]
                    SectorShape(start: start, end: end)
                        .fill(owner.map { Color(hex: $0.colorHex) } ?? Color.hairline)
                        .opacity(highlight == nil || highlight == owner?.id ? 1 : 0.45)
                        .overlay(SectorShape(start: start, end: end).stroke(Color.surface, lineWidth: 3))
                    let mid = (start.radians + end.radians) / 2
                    VStack(spacing: 3) {
                        HStack(spacing: 2) {
                            ForEach(slice.wheelChores.prefix(2)) { chore in
                                Image(systemName: chore.symbol)
                            }
                        }
                        .font(.system(size: size * 0.07, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.55))
                        AvatarView(roommate: owner, size: size * 0.13)
                    }
                    .position(x: size / 2 + cos(mid) * size * 0.32, y: size / 2 + sin(mid) * size * 0.32)
                }
                Circle()
                    .fill(Color.brandDeep)
                    .frame(width: size * 0.3, height: size * 0.3)
                    .overlay(
                        Text(centerText)
                            .font(.system(size: size * 0.055, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .padding(4)
                    )
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(slices.map { "\($0.name): \(owners[$0.id]?.name ?? "nobody")" }.joined(separator: ", "))
    }
}

struct SectorShape: Shape {
    var start: Angle
    var end: Angle

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: min(rect.width, rect.height) / 2, startAngle: start, endAngle: end, clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// Wheel + this turn's chores for you. Tap to see the whole wheel.
struct ChoreWheelCard: View {
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        let slices = store.snapshot.slices
        let owners = Dictionary(uniqueKeysWithValues: slices.compactMap { slice in store.owner(of: slice).map { (slice.id, $0) } })
        let mine = store.mySlices.flatMap(\.wheelChores)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                WheelGraphic(slices: slices, owners: owners,
                             centerText: store.turnInterval.start.formatted(.dateTime.month(.abbreviated).day()),
                             highlight: store.meID)
                    .frame(width: 130, height: 130)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Your household chores").headline(.headline).foregroundStyle(Color.ink)
                    Text(store.household.wheelFrequency.currentTurnLabel)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.inkMuted)
                    if mine.isEmpty {
                        Text("No slice for you this turn. Enjoy the break!")
                            .font(.subheadline)
                            .foregroundStyle(Color.inkMuted)
                    }
                    ForEach(mine) { chore in
                        WheelChoreRow(chore: chore)
                    }
                }
            }

            HStack(spacing: 6) {
                ForEach(store.roommates) { AvatarView(roommate: $0, size: 24) }
                Text("Rotates \(store.household.wheelFrequency.title.lowercased())")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.brand)
                    .padding(.leading, 4)
                Spacer()
                NavigationLink {
                    WheelDetailView()
                } label: {
                    HStack(spacing: 4) {
                        Text("Wheel")
                        if !store.wheelChangesAwaitingMyVote.isEmpty {
                            Circle().fill(Color.rose).frame(width: 8, height: 8)
                        }
                        Image(systemName: "chevron.right")
                    }
                    .font(.footnote.weight(.bold))
                }
            }
        }
        .card()
    }
}

/// A wheel chore you can check off once this turn.
struct WheelChoreRow: View {
    @Environment(HouseholdStore.self) private var store
    var chore: WheelChore

    var body: some View {
        let checked = store.checkOff(chore) != nil
        Button {
            withAnimation(.bouncy) { _ = store.send(.setWheelChoreChecked(wheelChoreID: chore.id, turn: store.turn, checked: !checked)) }
        } label: {
            HStack(spacing: 10) {
                CheckCircle(isOn: checked, tint: .brand)
                    .scaleEffect(0.85)
                ChoreIcon(symbol: chore.symbol, size: 26)
                Text(chore.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(checked ? Color.inkMuted : Color.ink)
                    .strikethrough(checked)
                    .multilineTextAlignment(.leading)
            }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: checked)
        .accessibilityLabel(chore.title)
        .accessibilityValue(checked ? "Done this turn" : "Not done")
        .accessibilityHint("Double-tap to \(checked ? "uncheck" : "check off")")
    }
}

/// Every slice, who owns it, what's checked off, and changes waiting for votes.
struct WheelDetailView: View {
    @Environment(HouseholdStore.self) private var store
    @State private var proposing = false

    var body: some View {
        let interval = store.turnInterval
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(store.household.wheelFrequency.currentTurnLabel): \(interval.start.formatted(.dateTime.month().day())) – \(interval.end.addingTimeInterval(-1).formatted(.dateTime.month().day()))")
                        .font(.headline)
                    Text("Each turn, every slice moves to the next roommate. Owners are worked out automatically.")
                        .font(.footnote)
                        .foregroundStyle(Color.inkMuted)
                }
            }

            ForEach(store.snapshot.slices.sorted { $0.position < $1.position }) { slice in
                let owner = store.owner(of: slice)
                Section {
                    ForEach(slice.wheelChores) { chore in
                        if owner?.id == store.meID {
                            WheelChoreRow(chore: chore)
                        } else {
                            HStack {
                                ChoreIcon(symbol: chore.symbol, size: 26)
                                Text(chore.title)
                                Spacer()
                                if let check = store.checkOff(chore) {
                                    Label("Done by \(store.name(check.roommateID))", systemImage: "checkmark.circle.fill")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(Color.leaf)
                                } else {
                                    Text("Not yet").font(.footnote).foregroundStyle(Color.inkMuted)
                                }
                            }
                        }
                    }
                } header: {
                    HStack(spacing: 8) {
                        AvatarView(roommate: owner, size: 22)
                        Text("\(slice.name) · \(store.name(owner?.id))")
                    }
                }
            }

            Section("Wheel changes") {
                if store.openWheelChanges.isEmpty {
                    Text("Nothing waiting. Suggest a change below.").foregroundStyle(Color.inkMuted)
                }
                ForEach(store.openWheelChanges) { change in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.describe(change)).font(.subheadline.weight(.semibold))
                        HStack(spacing: 4) {
                            ForEach(store.roommates) { roommate in
                                AvatarView(roommate: roommate, size: 22)
                                    .overlay(alignment: .bottomTrailing) {
                                        if change.votes[roommate.id] == true {
                                            Image(systemName: "checkmark.circle.fill").font(.caption2).foregroundStyle(Color.leaf).background(Circle().fill(.white))
                                        }
                                    }
                                    .opacity(change.votes[roommate.id] == true ? 1 : 0.4)
                            }
                            Spacer()
                            Text("Expires \(change.expiresAt, format: .relative(presentation: .named))")
                                .font(.caption)
                                .foregroundStyle(Color.inkMuted)
                        }
                        if change.votes[store.meID] == nil {
                            HStack {
                                Spacer()
                                Button("Decline") { store.send(.vote(changeID: change.id, approve: false)) }.buttonStyle(.pillOutline)
                                Button("Agree") { store.send(.vote(changeID: change.id, approve: true)) }.buttonStyle(.pill)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                Button("Suggest a change", systemImage: "plus.bubble.fill") { proposing = true }
            }
        }
        .navigationTitle("Chore wheel")
        .scrollContentBackground(.hidden)
        .background(HarmonyBackground())
        .sheet(isPresented: $proposing) { ProposeWheelChangeView() }
    }
}

/// Suggest adding or removing a wheel chore, or changing how often the wheel turns.
struct ProposeWheelChangeView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    enum Kind: String, CaseIterable { case add = "Add", remove = "Remove", rhythm = "How often" }

    @State private var kind = Kind.add
    @State private var sliceID: UUID?
    @State private var title = ""
    @State private var symbol = "hands.and.sparkles"
    @State private var removeID: UUID?
    @State private var frequency = WheelFrequency.weekly

    private let symbols = ["hands.and.sparkles", "bubbles.and.sparkles.fill", "trash.fill", "bathtub.fill", "window.vertical.closed",
                           "leaf.fill", "washer.fill", "fork.knife", "refrigerator.fill", "oven", "sofa.fill", "sparkles"]

    var body: some View {
        NavigationStack {
            Form {
                Picker("Change", selection: $kind) {
                    ForEach(Kind.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                switch kind {
                case .add:
                    Section("New wheel chore") {
                        TextField("e.g. Clean the windows", text: $title)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(symbols, id: \.self) { s in
                                    Button { symbol = s } label: {
                                        ChoreIcon(symbol: s, tint: symbol == s ? .brand : .inkMuted, size: 40)
                                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(symbol == s ? Color.brand : .clear, lineWidth: 2))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(s.replacingOccurrences(of: ".", with: " "))
                                    .accessibilityAddTraits(symbol == s ? .isSelected : [])
                                }
                            }
                        }
                        Picker("Slice", selection: $sliceID) {
                            Text("Choose").tag(UUID?.none)
                            ForEach(store.snapshot.slices) { Text($0.name).tag(UUID?.some($0.id)) }
                        }
                    }
                case .remove:
                    Section("Wheel chore to remove") {
                        Picker("Wheel chore", selection: $removeID) {
                            Text("Choose").tag(UUID?.none)
                            ForEach(store.snapshot.slices.flatMap(\.wheelChores)) { Label($0.title, systemImage: $0.symbol).tag(UUID?.some($0.id)) }
                        }
                    }
                case .rhythm:
                    Section("Turn the wheel") {
                        Picker("How often", selection: $frequency) {
                            ForEach(WheelFrequency.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                }

                Section {
                    Label("Every roommate has to agree. One no drops it, and it expires after 7 days.", systemImage: "person.3.fill")
                        .font(.footnote)
                        .foregroundStyle(Color.inkMuted)
                }
            }
            .navigationTitle("Suggest a change")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Suggest") {
                        if let change = proposal {
                            store.send(.proposeWheelChange(change))
                            dismiss()
                        }
                    }
                    .disabled(proposal == nil)
                }
            }
            .onAppear { frequency = store.household.wheelFrequency }
        }
    }

    private var proposal: WheelChange.Kind? {
        switch kind {
        case .add:
            let clean = title.trimmingCharacters(in: .whitespaces)
            guard let sliceID, !clean.isEmpty else { return nil }
            return .addWheelChore(sliceID: sliceID, title: clean, symbol: symbol)
        case .remove:
            return removeID.map { .removeWheelChore(wheelChoreID: $0) }
        case .rhythm:
            return frequency == store.household.wheelFrequency ? nil : .changeFrequency(frequency)
        }
    }
}

#Preview {
    NavigationStack {
        ScrollView { ChoreWheelCard().padding() }
            .background(HarmonyBackground())
    }
    .environment(HouseholdStore.preview)
}
