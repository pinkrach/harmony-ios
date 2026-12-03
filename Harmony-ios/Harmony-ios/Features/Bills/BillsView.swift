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
    @State private var editing = false
    @State private var confirmDelete = false

    /// Only the roommate who paid can change or delete a bill.
    private var isPayer: Bool { bill.payerID == store.meID }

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
                if isPayer {
                    Menu {
                        Button("Edit bill", systemImage: "pencil") { editing = true }
                        Button("Delete bill", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.headline)
                            .foregroundStyle(Color.inkMuted)
                            .frame(width: 32, height: 32)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("Bill options")
                }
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
        .contextMenu {
            if isPayer {
                Button("Edit bill", systemImage: "pencil") { editing = true }
                Button("Delete bill", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
        .sheet(isPresented: $editing) { NewBillView(editing: bill) }
        .confirmationDialog("Delete \(bill.title)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete bill", role: .destructive) {
                withAnimation(.snappy) { _ = store.send(.deleteBill(billID: bill.id)) }
            }
        } message: {
            Text("Everyone’s shares of it are removed too, including what’s still owed.")
        }
    }
}

/// Add a bill and split it evenly, or edit one you paid.
struct NewBillView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// The bill being changed. Nil means this adds a new one.
    var editing: Bill? = nil

    /// Once someone else has paid their share, the total can't change (their payment was for the old amount).
    private var amountLocked: Bool {
        guard let editing else { return false }
        return editing.shares.contains { $0.roommateID != editing.payerID && $0.isSettled }
    }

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
                        .disabled(amountLocked)
                        .foregroundStyle(amountLocked ? Color.inkMuted : Color.ink)
                    DatePicker("Due", selection: $dueDate, displayedComponents: .date)
                } footer: {
                    if amountLocked {
                        Text("Someone already paid their share, so the total can’t change.")
                    }
                }
                if let editing {
                    Section {
                        ForEach(editing.shares) { share in
                            HStack {
                                AvatarView(roommate: store.roommate(share.roommateID), size: 26)
                                Text(store.name(share.roommateID))
                                Spacer()
                                Text(share.isSettled ? "Settled" : "Owes").font(.footnote).foregroundStyle(Color.inkMuted)
                            }
                        }
                    } header: {
                        Text("Split between")
                    } footer: {
                        Text("Paid by \(store.name(editing.payerID)). The split can’t change after a bill is added; delete it and add a new one instead.")
                    }
                } else {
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
            }
            .navigationTitle(editing == nil ? "Add bill" : "Edit bill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(editing == nil ? "Add" : "Save", action: save).disabled(!canSave) }
            }
            .onAppear {
                payerID = store.meID
                splitWith = Set(store.roommates.map(\.id))
                if let bill = editing {
                    kind = bill.kind
                    title = bill.title == bill.kind.title ? "" : bill.title
                    amount = bill.amount
                    dueDate = bill.dueDate
                    payerID = bill.payerID
                    splitWith = Set(bill.shares.map(\.roommateID))
                }
            }
        }
    }

    private var canSave: Bool {
        (amount ?? 0) > 0 && payerID != nil && !splitWith.isEmpty
    }

    private func save() {
        guard let amount, let payerID else { return }
        if let bill = editing {
            let name = title.trimmingCharacters(in: .whitespaces)
            if store.send(.updateBill(billID: bill.id, title: name.isEmpty ? kind.title : name, kind: kind, amount: amount, dueDate: dueDate)) {
                dismiss()
            }
            return
        }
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
