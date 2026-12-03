import SwiftUI

/// What the household needs to restock, and what's been bought.
struct SuppliesView: View {
    @Environment(HouseholdStore.self) private var store
    @State private var adding = false
    @State private var showHistory = false

    private let quickAdds = ["Paper towels", "Toilet paper", "Sponges", "Trash bags"]

    var body: some View {
        let needed = store.snapshot.supplies.filter { !$0.isBought }.sorted { $0.createdAt < $1.createdAt }
        let bought = store.snapshot.supplies.filter(\.isBought).sorted { ($0.boughtAt ?? .distantPast) > ($1.boughtAt ?? .distantPast) }
        let recent = bought.filter { ($0.boughtAt ?? .distantPast) > .now.addingTimeInterval(-7 * 24 * 3600) }.count

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Text("\(needed.count) needed · \(recent) bought this week")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.ink)
                    ProgressRail(value: needed.count + recent == 0 ? 1 : Double(recent) / Double(needed.count + recent))
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickAdds.filter { name in !needed.contains { $0.name == name } }, id: \.self) { name in
                            Button {
                                store.send(.addSupply(name: name, buyerID: nil))
                            } label: {
                                Label(name, systemImage: "plus")
                            }
                            .buttonStyle(GlassPillButtonStyle(label: .brand, compact: true))
                        }
                    }
                }

                if needed.isEmpty {
                    Text("Nothing needed right now 🎉")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.inkMuted)
                        .card()
                }
                ForEach(needed) { SupplyRow(supply: $0) }

                if !bought.isEmpty {
                    DisclosureGroup(isExpanded: $showHistory) {
                        VStack(spacing: 8) {
                            ForEach(bought) { supply in
                                HStack {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.leaf)
                                    Text(supply.name).strikethrough().foregroundStyle(Color.inkMuted)
                                    Spacer()
                                    Text("\(store.name(supply.buyerID)) · \((supply.boughtAt ?? .now).formatted(.relative(presentation: .named)))")
                                        .font(.footnote)
                                        .foregroundStyle(Color.inkMuted)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .padding(.top, 8)
                    } label: {
                        Text("Bought (\(bought.count))").headline(.headline).foregroundStyle(Color.ink)
                    }
                    .card()
                }
            }
            .padding()
            .padding(.bottom, 80)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .harmonyScreen("Supplies")
        .sensoryFeedback(trigger: needed.count) { old, new in new < old ? .success : nil }
        .safeAreaInset(edge: .bottom) {
            GlassActionBar {
                Spacer()
                Button { adding = true } label: { Label("Add supply", systemImage: "plus") }
                    .buttonStyle(.glassPillPrimary)
            }
        }
        .sheet(isPresented: $adding) { NewSupplyView().presentationDetents([.medium]) }
    }
}

struct SupplyRow: View {
    @Environment(HouseholdStore.self) private var store
    var supply: Supply
    @State private var editing = false

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.snappy) { _ = store.send(.markSupplyBought(supplyID: supply.id)) }
            } label: {
                CheckCircle(isOn: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("I bought \(supply.name)")

            // Tap the name to rename it or change who's getting it.
            Button { editing = true } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(supply.name).font(.headline).foregroundStyle(Color.ink)
                    Text(supply.buyerID == nil ? "Nobody’s getting it yet" : "\(store.name(supply.buyerID)) \(supply.buyerID == store.meID ? "are" : "is") getting it")
                        .font(.footnote)
                        .foregroundStyle(Color.inkMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit this supply")
            Button("I bought it") {
                withAnimation(.snappy) { _ = store.send(.markSupplyBought(supplyID: supply.id)) }
            }
            .buttonStyle(.pillOutline)
        }
        .card(padding: 14)
        .contextMenu {
            Button("Edit", systemImage: "pencil") { editing = true }
            Button("Remove", systemImage: "trash", role: .destructive) { store.send(.deleteSupply(supplyID: supply.id)) }
        }
        .sheet(isPresented: $editing) { NewSupplyView(editing: supply).presentationDetents([.medium]) }
    }
}

/// Add a supply, or rename one and change who's getting it.
struct NewSupplyView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// The supply being changed. Nil means this adds a new one.
    var editing: Supply? = nil
    @State private var name = ""
    @State private var buyerID: UUID?

    var body: some View {
        NavigationStack {
            Form {
                TextField("What do you need?", text: $name)
                Picker("Who’s getting it?", selection: $buyerID) {
                    Text("Not decided").tag(UUID?.none)
                    ForEach(store.roommates) { Text($0.id == store.meID ? "Me" : $0.name).tag(UUID?.some($0.id)) }
                }
                if let editing {
                    Section {
                        Button("Remove from the list", systemImage: "trash", role: .destructive) {
                            store.send(.deleteSupply(supplyID: editing.id))
                            dismiss()
                        }
                    }
                }
            }
            .onAppear {
                if let editing {
                    name = editing.name
                    buyerID = editing.buyerID
                }
            }
            .navigationTitle(editing == nil ? "Add supply" : "Edit supply")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing == nil ? "Add" : "Save") {
                        let clean = name.trimmingCharacters(in: .whitespaces)
                        if let editing {
                            store.send(.updateSupply(supplyID: editing.id, name: clean, buyerID: buyerID))
                        } else {
                            store.send(.addSupply(name: clean, buyerID: buyerID))
                        }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

#Preview {
    NavigationStack { SuppliesView() }
        .environment(HouseholdStore.preview)
}
