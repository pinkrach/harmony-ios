import SwiftUI

/// Open complaints. Anyone can mark one resolved; only its author can withdraw it.
struct ComplaintsListView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var filing = false

    var body: some View {
        NavigationStack {
            List {
                if store.openComplaints.isEmpty {
                    ContentUnavailableView("No complaints", systemImage: "hand.thumbsup.fill", description: Text("Everyone’s keeping up. Nice."))
                }
                ForEach(store.openComplaints) { complaint in
                    VStack(alignment: .leading, spacing: 8) {
                        Label(store.title(of: complaint.target), systemImage: "megaphone.fill")
                            .font(.headline)
                            .foregroundStyle(Color.rose)
                        Text(complaint.text).foregroundStyle(Color.ink)
                        HStack {
                            Text(complaint.createdAt, format: .relative(presentation: .named))
                            if complaint.plusOnes > 0 { Text("· +\(complaint.plusOnes)") }
                            if complaint.isMine { Text("· You filed this") }
                        }
                        .font(.footnote)
                        .foregroundStyle(Color.inkMuted)
                        HStack {
                            if complaint.isMine {
                                Button("Withdraw") { store.send(.withdrawComplaint(complaintID: complaint.id)) }
                                    .buttonStyle(.pillOutline)
                            }
                            Spacer()
                            Button("It’s been taken care of") { store.send(.resolveComplaint(complaintID: complaint.id)) }
                                .buttonStyle(.pill)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .navigationTitle("Complaints")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("File one", systemImage: "plus") { filing = true }
                }
            }
            .sheet(isPresented: $filing) { FileComplaintView() }
        }
    }
}

/// File an anonymous complaint about a missed shared chore or wheel chore.
struct FileComplaintView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var target: Complaint.Target?
    @State private var text = ""

    private var wheelChores: [WheelChore] { store.snapshot.slices.flatMap(\.wheelChores) }
    private var choreChoices: [Chore] { store.sharedChores.filter { !$0.isDone && $0.ownerID != store.meID } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Nobody else can see that you wrote this. Not even in the database.", systemImage: "eye.slash.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color.inkMuted)
                }
                Section("What was missed?") {
                    Picker("Chore", selection: $target) {
                        Text("Choose one").tag(Complaint.Target?.none)
                        if !choreChoices.isEmpty {
                            Section("Chores") {
                                ForEach(choreChoices) { chore in
                                    Label(chore.title, systemImage: chore.symbol).tag(Complaint.Target?.some(.chore(chore.id)))
                                }
                            }
                        }
                        Section("Chore wheel") {
                            ForEach(wheelChores) { chore in
                                Label(chore.title, systemImage: chore.symbol).tag(Complaint.Target?.some(.wheelChore(chore.id)))
                            }
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
                Section("What’s the problem?") {
                    TextField("e.g. The dishes have been in the sink since Sunday", text: $text, axis: .vertical)
                        .lineLimit(3...6)
                }
                if let target, store.openComplaints.contains(where: { $0.target == target }) {
                    Section {
                        Label("Someone already complained about this. Sending adds a +1.", systemImage: "plus.bubble.fill")
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Anonymous complaint")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        guard let target else { return }
                        store.send(.fileComplaint(target: target, text: text.trimmingCharacters(in: .whitespacesAndNewlines)))
                        dismiss()
                    }
                    .disabled(target == nil || text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

#Preview {
    FileComplaintView().environment(HouseholdStore.preview)
}
