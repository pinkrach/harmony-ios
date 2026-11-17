import SwiftUI

/// The household at a glance: how it's doing, Pip, and anything waiting on you.
struct HomeView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var taps = 0
    @State private var showComplaints = false
    @State private var showAllNotices = false

    private var wide: Bool { sizeClass == .regular }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                greeting
                if !store.openComplaints.isEmpty { complaintBanner }

                if wide {
                    HStack(alignment: .top, spacing: 20) {
                        VStack(spacing: 20) {
                            sceneCard
                            healthCard
                        }
                        .frame(maxWidth: .infinity)
                        notifications
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    sceneCard
                    healthCard
                    notifications
                }
            }
            .padding()
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .harmonyScreen("Home")
        .toolbarTitleDisplayMode(.inline)
        .sheet(isPresented: $showComplaints) { ComplaintsListView() }
    }

    // MARK: Greeting

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(store.household.name, systemImage: "house.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.brand)
            Text("\(timeOfDay), \(store.me.name == "You" ? "welcome" : store.me.name)!")
                .headline(.largeTitle)
                .foregroundStyle(Color.ink)
        }
    }

    private var timeOfDay: String {
        let hour = Calendar.current.component(.hour, from: .now)
        return hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
    }

    // MARK: Complaints

    private var complaintBanner: some View {
        Button { showComplaints = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "megaphone.fill").font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.openComplaints.count == 1 ? "Anonymous chore complaint" : "\(store.openComplaints.count) anonymous chore complaints")
                        .font(.headline)
                    Text(store.openComplaints.first?.text ?? "")
                        .font(.subheadline)
                        .lineLimit(1)
                        .opacity(0.9)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .foregroundStyle(.white)
            .padding()
            .background(Color.rose, in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    // MARK: Scene

    private var total: Int { store.myProgress.total }
    private var done: Int { store.myProgress.done }

    private var phrase: String {
        let pool = done == total ? Self.praise : Self.nags
        let minute = Int(Date.now.timeIntervalSince1970 / 60)
        return pool[(minute + taps) % pool.count]
    }

    private var sceneCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoomSceneView(done: done, total: total, phrase: phrase) { taps += 1 }
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Your chores").font(.subheadline.weight(.semibold)).foregroundStyle(Color.inkMuted)
                        Spacer()
                        Text(total == 0 ? "100%" : "\(Int(Double(done) / Double(total) * 100))%")
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(Color.leaf)
                            .contentTransition(.numericText())
                    }
                    ProgressRail(value: total == 0 ? 1 : Double(done) / Double(total))
                    Text("\(done) of \(total) done")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.inkMuted)
                        .contentTransition(.numericText())
                }
                Button("Go to chores") { router.tab = .chores }
                    .buttonStyle(.chunky)
            }
        }
        .animation(.snappy, value: done)
        .card(padding: 12)
    }

    // MARK: Health

    private var healthCard: some View {
        let health = store.health
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                PipView(mood: PipMood(health.zone), size: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text(health.zone.headline).headline(.headline).foregroundStyle(Color.ink)
                    HStack(spacing: 6) {
                        ForEach(Zone.allCases, id: \.self) { zone in
                            Capsule()
                                .fill(zone == health.zone ? zone.color : Color.hairline)
                                .frame(height: 6)
                        }
                    }
                    Text(healthDetail(health)).font(.footnote).foregroundStyle(Color.inkMuted)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("Who’s home").font(.subheadline.weight(.semibold)).foregroundStyle(Color.inkMuted)
                HStack(spacing: 14) {
                    ForEach(store.roommates) { roommate in
                        VStack(spacing: 4) {
                            AvatarView(roommate: roommate, size: 40)
                                .overlay(alignment: .bottomTrailing) {
                                    Circle()
                                        .fill(roommate.isHome ? Color.leaf : Color.hairline)
                                        .frame(width: 12, height: 12)
                                        .overlay(Circle().strokeBorder(Color.surface, lineWidth: 2))
                                }
                            Text(roommate.id == store.meID ? "You" : roommate.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.ink)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(roommate.name), \(roommate.isHome ? "home" : "away")")
                    }
                }
                Toggle("I’m home", isOn: Binding(get: { store.me.isHome }, set: { store.send(.setHome($0)) }))
                    .font(.subheadline.weight(.semibold))
                    .tint(.leaf)
            }
        }
        .card()
    }

    private func healthDetail(_ health: HomeHealth) -> String {
        var parts: [String] = []
        if health.lateChores > 0 { parts.append("\(health.lateChores) late chore\(health.lateChores == 1 ? "" : "s")") }
        if health.missedWheelChores > 0 { parts.append("\(health.missedWheelChores) wheel chore\(health.missedWheelChores == 1 ? "" : "s") missed last turn") }
        if health.overdueShares > 0 { parts.append("\(health.overdueShares) overdue share\(health.overdueShares == 1 ? "" : "s")") }
        return parts.isEmpty ? "Nothing late, nothing overdue. Nice." : parts.joined(separator: " · ")
    }

    // MARK: Notifications

    private var notifications: some View {
        let items = notices
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Notifications", count: items.count)
            if items.isEmpty {
                Text("You’re all caught up 🎉")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.inkMuted)
                    .card()
            }
            // On a phone, keep Home a glance: the most urgent few, the rest one tap away.
            let limit = wide || showAllNotices ? items.count : 3
            ForEach(items.prefix(limit)) { item in
                NoticeRow(notice: item)
            }
            if items.count > limit {
                Button {
                    withAnimation(.snappy) { showAllNotices = true }
                } label: {
                    Text("Show \(items.count - limit) more")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.pillOutline)
            }
        }
    }

    private var notices: [Notice] {
        var list: [Notice] = []
        let today = Calendar.current.startOfDay(for: .now)
        let me = store.meID

        // Shares you still owe, overdue first.
        for bill in store.snapshot.bills.sorted(by: { $0.dueDate < $1.dueDate }) {
            let owe = Money.youOwe(bill, me: me)
            guard owe > 0 else { continue }
            let overdue = Calendar.current.startOfDay(for: bill.dueDate) < today
            list.append(Notice(id: "bill-\(bill.id)", symbol: bill.kind.symbol,
                               title: "Pay \(bill.title) · \(owe.dollars)",
                               detail: "To \(store.name(bill.payerID)) · due \(bill.dueDate.formatted(.dateTime.weekday(.abbreviated).month().day()))",
                               urgent: overdue,
                               actions: [.init(title: "Pay", filled: true) { router.tab = .bills }]))
        }

        // Wheel changes waiting for your vote.
        for change in store.wheelChangesAwaitingMyVote {
            list.append(Notice(id: "wheel-\(change.id)", symbol: "chart.pie.fill", title: store.describe(change),
                               detail: "Everyone has to agree before the wheel changes",
                               actions: [.init(title: "Decline", filled: false) { store.send(.vote(changeID: change.id, approve: false)) },
                                         .init(title: "Agree", filled: true) { store.send(.vote(changeID: change.id, approve: true)) }]))
        }

        for event in store.snapshot.events where event.end >= today {
            // Invitations from roommates.
            if event.creatorID != me, event.invites.contains(where: { $0.roommateID == me && $0.rsvp == .pending }) {
                list.append(Notice(id: "invite-\(event.id)", symbol: "calendar.badge.plus",
                                   title: "\(store.name(event.creatorID)) invited you to \(event.title)",
                                   detail: when(event.start, event.end),
                                   actions: [.init(title: "Decline", filled: false) { store.send(.rsvp(eventID: event.id, answer: .no)) },
                                             .init(title: "Accept", filled: true) { store.send(.rsvp(eventID: event.id, answer: .yes)) }]))
            }
            // Someone asked to move one of your events.
            if event.creatorID == me, let change = event.timeChange, change.status == .open {
                list.append(Notice(id: "move-\(event.id)", symbol: "clock.arrow.circlepath",
                                   title: "\(store.name(change.requesterID)) wants to move \(event.title)",
                                   detail: "New time \(when(change.proposedStart, change.proposedEnd))" + (change.message.map { " · “\($0)”" } ?? ""),
                                   actions: [.init(title: "Decline", filled: false) { store.send(.answerTimeChange(eventID: event.id, accept: false)) },
                                             .init(title: "Approve", filled: true) { store.send(.answerTimeChange(eventID: event.id, accept: true)) }]))
            }
        }

        // Someone asked for one of your reservations.
        for reservation in store.snapshot.reservations where reservation.roommateID == me {
            guard let takeover = reservation.takeover, takeover.status == .open else { continue }
            list.append(Notice(id: "takeover-\(reservation.id)", symbol: "key.fill",
                               title: "\(store.name(takeover.requesterID)) asked for the \(reservation.room.title.lowercased())",
                               detail: when(reservation.start, reservation.end) + (takeover.message.map { " · “\($0)”" } ?? ""),
                               actions: [.init(title: "Decline", filled: false) { store.send(.answerTakeover(reservationID: reservation.id, accept: false)) },
                                         .init(title: "Hand it over", filled: true) { store.send(.answerTakeover(reservationID: reservation.id, accept: true)) }]))
        }
        return list
    }

    private func when(_ start: Date, _ end: Date) -> String {
        let day = Calendar.current.isDateInToday(start) ? "Today" : start.formatted(.dateTime.weekday(.abbreviated).month().day())
        return "\(day) · \(start.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))"
    }

    private static let nags = [
        "Go do your chores. The house is not going to clean itself.",
        "Chores first, scrolling later. I’m watching you.",
        "That trash is not going to take itself out, you know.",
        "I would do it myself, but I have no hands. Go on!",
        "Psst… your to-do list misses you.",
        "Future you is begging you to do the dishes now.",
    ]

    private static let praise = [
        "All done! You are officially the favorite roommate.",
        "Spotless. I am so proud of you!",
        "Nothing left to do. Go treat yourself!",
    ]
}

/// One thing waiting on you, with up to two buttons.
struct Notice: Identifiable {
    struct Action: Identifiable {
        var id: String { title }
        var title: String
        var filled: Bool
        var run: () -> Void
    }

    var id: String
    var symbol: String
    var title: String
    var detail: String
    var urgent = false
    var actions: [Action]
}

struct NoticeRow: View {
    var notice: Notice

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: notice.symbol)
                    .font(.headline)
                    .foregroundStyle(notice.urgent ? Color.rose : Color.brand)
                    .frame(width: 40, height: 40)
                    .background(notice.urgent ? Color.roseSoft : Color.brandSoft, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(notice.title).font(.subheadline.weight(.bold)).foregroundStyle(Color.ink)
                    Text(notice.detail).font(.footnote).foregroundStyle(Color.inkMuted)
                    if notice.urgent {
                        LateTag(text: "Overdue").padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Spacer()
                ForEach(notice.actions) { action in
                    Button(action.title, action: action.run)
                        .buttonStyle(PillButtonStyle(filled: action.filled))
                }
            }
        }
        .card(padding: 14)
        .transition(.opacity.combined(with: .move(edge: .trailing)))
    }
}

#Preview {
    NavigationStack { HomeView() }
        .environment(HouseholdStore.preview)
        .environment(Router())
}
