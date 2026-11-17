import SwiftUI

/// What you owe, what you're owed, and every bill's shares.
struct BillsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var filter: Filter?
    @State private var adding = false

    enum Filter { case owe, owed }

    var body: some View {
        ScrollView {
            Group {
                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: 20) {
                        VStack(spacing: 12) { totals }.frame(width: 300)
                        billList
                    }
                } else {
                    VStack(spacing: 20) {
                        HStack(spacing: 12) { totals }
                        billList
                    }
                }
            }
            .padding()
            .padding(.bottom, 80)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .harmonyScreen("Bills")
        .safeAreaInset(edge: .bottom) {
            GlassActionBar {
                Spacer()
                Button { adding = true } label: { Label("Add bill", systemImage: "plus") }
                    .buttonStyle(.glassPillPrimary)
            }
        }
        .sheet(isPresented: $adding) { NewBillView() }
    }

    @ViewBuilder
    private var totals: some View {
        totalCard("You owe", amount: store.youOweTotal, symbol: "wallet.bifold", tint: .butterSoft, ink: .butterDeep, value: .owe)
        totalCard("Owed to you", amount: store.owedToYouTotal, symbol: "hand.raised.fill", tint: .brandSoft, ink: .brand, value: .owed)
    }

    private func totalCard(_ title: String, amount: Decimal, symbol: String, tint: Color, ink: Color, value: Filter) -> some View {
        Button {
            withAnimation(.snappy) { filter = filter == value ? nil : value }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.title3).foregroundStyle(ink)
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Color.inkMuted)
                Text(amount.dollars)
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .foregroundStyle(ink)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: amount)
            }
            .card(tint: tint)
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(filter == value ? ink : .clear, lineWidth: 2))
            .scaleEffect(filter == value ? 1.02 : 1)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: filter)
        .accessibilityHint(filter == value ? "Shows all bills" : "Shows only these bills")
    }

    private var billList: some View {
        let me = store.meID
        let bills = store.snapshot.bills.sorted { $0.dueDate < $1.dueDate }
        let owe = bills.filter { Money.youOwe($0, me: me) > 0 }
        let owed = bills.filter { Money.owedToYou($0, me: me) > 0 }
        let settled = bills.filter { Money.youOwe($0, me: me) == 0 && Money.owedToYou($0, me: me) == 0 }
        return VStack(alignment: .leading, spacing: 14) {
            if filter != .owed, !owe.isEmpty {
                SectionHeader(title: "You owe", count: owe.count)
                ForEach(owe) { BillCard(bill: $0) }
            }
            if filter != .owe, !owed.isEmpty {
                SectionHeader(title: "Owed to you", count: owed.count)
                ForEach(owed) { BillCard(bill: $0) }
            }
            if filter == nil, !settled.isEmpty {
                SectionHeader(title: "Settled")
                ForEach(settled) { BillCard(bill: $0) }
            }
            if bills.isEmpty {
                Text("No bills yet. Add one when someone pays for something shared.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.inkMuted)
                    .card()
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct BillCard: View {
    @Environment(HouseholdStore.self) private var store
    var bill: Bill

    var body: some View {
        let me = store.meID
        let owe = Money.youOwe(bill, me: me)
        let owed = Money.owedToYou(bill, me: me)
        let overdue = Calendar.current.startOfDay(for: bill.dueDate) < Calendar.current.startOfDay(for: .now) && (owe > 0 || owed > 0)
        let settledCount = bill.shares.filter(\.isSettled).count

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: bill.kind.symbol)
                    .foregroundStyle(Color.brand)
                    .frame(width: 44, height: 44)
                    .background(Color.brandSoft, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(bill.title).headline(.headline)
                    Text("\(bill.payerID == me ? "You paid" : "\(store.name(bill.payerID)) paid") · due \(bill.dueDate.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.footnote)
                        .foregroundStyle(Color.inkMuted)
                    if overdue {
                        LateTag(text: "Overdue").padding(.top, 2)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(owe > 0 ? owe.dollars : owed > 0 ? "+\(owed.dollars)" : bill.amount.dollars)
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(owe > 0 ? Color.ink : owed > 0 ? Color.brand : Color.inkMuted)
                    Text(owe > 0 ? "Your share" : owed > 0 ? "Still owed" : "Settled")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.inkMuted)
                }
            }

            HStack(spacing: 4) {
                ForEach(bill.shares) { share in
                    Capsule().fill(share.isSettled ? Color.leaf : Color.hairline).frame(height: 6)
                }
            }
            .accessibilityLabel("\(settledCount) of \(bill.shares.count) settled")

            ForEach(bill.shares.filter { !$0.isSettled }) { share in
                let canSettle = share.roommateID == me || bill.payerID == me || store.roommate(share.roommateID)?.isFormer == true
                HStack {
                    AvatarView(roommate: store.roommate(share.roommateID), size: 24)
                    Text("\(store.name(share.roommateID)) \(share.roommateID == me ? "owe" : "owes") \(share.amount.dollars)")
                        .font(.subheadline)
                    Spacer()
                    if canSettle {
                        Button("Mark settled") {
                            withAnimation(.bouncy) { _ = store.send(.settleShare(billID: bill.id, shareID: share.id)) }
                        }
                        .buttonStyle(.pillOutline)
                        .sensoryFeedback(.success, trigger: share.isSettled)
                    }
                }
            }
        }
        .card()
    }
}

/// Add a bill and split it evenly.
struct NewBillView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var kind = BillKind.wifi
    @State private var title = ""
    @State private var amount: Decimal?
    @State private var dueDate = Date.now
    @State private var payerID: UUID?
    @State private var splitWith: Set<UUID> = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Kind", selection: $kind) {
                        ForEach(BillKind.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    TextField("Name (optional)", text: $title, prompt: Text(kind.title))
                    TextField("Total amount", value: $amount, format: .currency(code: "USD"))
                        .keyboardType(.decimalPad)
                    DatePicker("Due", selection: $dueDate, displayedComponents: .date)
                }
                Section("Who paid?") {
                    Picker("Payer", selection: $payerID) {
                        ForEach(store.roommates) { Text($0.id == store.meID ? "Me" : $0.name).tag(UUID?.some($0.id)) }
                    }
                }
                Section {
                    ForEach(store.roommates) { roommate in
                        Toggle(isOn: Binding(get: { splitWith.contains(roommate.id) }, set: { on in
                            if on { splitWith.insert(roommate.id) } else { splitWith.remove(roommate.id) }
                        })) {
                            HStack { AvatarView(roommate: roommate, size: 26); Text(roommate.id == store.meID ? "Me" : roommate.name) }
                        }
                    }
                } header: {
                    Text("Split evenly between")
                } footer: {
                    if let amount, !splitWith.isEmpty {
                        Text("About \((amount / Decimal(splitWith.count)).dollars) each. The payer’s own share starts settled.")
                    }
                }
            }
            .navigationTitle("Add bill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add", action: save).disabled(!canSave) }
            }
            .onAppear {
                payerID = store.meID
                splitWith = Set(store.roommates.map(\.id))
            }
        }
    }

    private var canSave: Bool {
        (amount ?? 0) > 0 && payerID != nil && !splitWith.isEmpty
    }

    private func save() {
        guard let amount, let payerID else { return }
        // Keep the household's order so leftover cents land predictably.
        let ids = store.roommates.map(\.id).filter { splitWith.contains($0) }
        let name = title.trimmingCharacters(in: .whitespaces)
        store.send(.addBill(Bill(id: UUID(), title: name.isEmpty ? kind.title : name, kind: kind, amount: amount, dueDate: dueDate,
                                 payerID: payerID, shares: Money.evenShares(amount: amount, between: ids, payerID: payerID, now: .now))))
        dismiss()
    }
}

#Preview {
    NavigationStack { BillsView() }
        .environment(HouseholdStore.preview)
}
