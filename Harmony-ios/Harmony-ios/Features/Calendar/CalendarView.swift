import SwiftUI

/// One thing on the day timeline.
struct TimelineItem: Identifiable {
    enum Kind {
        case event(Event)
        case reservation(Reservation)
        case chore(Chore)
    }

    var id: String
    var start: Date
    var end: Date
    var kind: Kind
}

/// A week strip on top and the selected day's timeline below.
struct CalendarView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selectedDay = Calendar.current.startOfDay(for: .now)
    @State private var sheet: Sheet?

    enum Sheet: Identifiable {
        case newEvent, newReservation, newChore
        case event(UUID), reservation(UUID)

        var id: String {
            switch self {
            case .newEvent: "newEvent"
            case .newReservation: "newReservation"
            case .newChore: "newChore"
            case .event(let id): "event-\(id)"
            case .reservation(let id): "reservation-\(id)"
            }
        }
    }

    var body: some View {
        Group {
            if sizeClass == .regular {
                HStack(alignment: .top, spacing: 0) {
                    DayTimeline(day: selectedDay, items: items(on: selectedDay)) { open($0) }
                    Divider()
                    AgendaList(day: selectedDay, items: items(on: selectedDay)) { open($0) }
                        .frame(width: 340)
                }
            } else {
                DayTimeline(day: selectedDay, items: items(on: selectedDay)) { open($0) }
            }
        }
        // The week strip floats on glass and the day scrolls underneath, like the tab bar.
        .safeAreaInset(edge: .top) {
            WeekStrip(selectedDay: $selectedDay)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .rect(cornerRadius: 26))
                .padding(.horizontal)
                .padding(.bottom, 4)
        }
        .harmonyScreen("Calendar")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Today") { withAnimation { selectedDay = Calendar.current.startOfDay(for: .now) } }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("New event", systemImage: "calendar.badge.plus") { sheet = .newEvent }
                    Button("Reserve a room", systemImage: "key.fill") { sheet = .newReservation }
                    Button("New chore", systemImage: "checklist") { sheet = .newChore }
                } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .newEvent: NewEventView(day: selectedDay)
            case .newReservation: NewReservationView(day: selectedDay)
            case .newChore: NewChoreView(presetDate: selectedDay)
            case .event(let id): EventDetailView(eventID: id).presentationDetents([.medium, .large])
            case .reservation(let id): ReservationDetailView(reservationID: id).presentationDetents([.medium])
            }
        }
    }

    private func open(_ item: TimelineItem) {
        switch item.kind {
        case .event(let event): sheet = .event(event.id)
        case .reservation(let reservation): sheet = .reservation(reservation.id)
        case .chore: break
        }
    }

    private func items(on day: Date) -> [TimelineItem] {
        var list: [TimelineItem] = []
        for event in store.events(on: day) {
            let span = Recurrence.interval(start: event.start, end: event.end, on: day)
            list.append(TimelineItem(id: "e-\(event.id)", start: span.start, end: span.end, kind: .event(event)))
        }
        for reservation in store.reservations(on: day) where reservation.eventID == nil {
            let span = Recurrence.interval(start: reservation.start, end: reservation.end, on: day)
            list.append(TimelineItem(id: "r-\(reservation.id)", start: span.start, end: span.end, kind: .reservation(reservation)))
        }
        for chore in store.chores(on: day) {
            let start = chore.hasDueTime ? chore.dueAt : Calendar.current.startOfDay(for: day)
            list.append(TimelineItem(id: "c-\(chore.id)", start: start, end: start.addingTimeInterval(30 * 60), kind: .chore(chore)))
        }
        return list.sorted { $0.start < $1.start }
    }
}

// MARK: - Week strip

struct WeekStrip: View {
    @Environment(HouseholdStore.self) private var store
    @Binding var selectedDay: Date
    @Namespace private var dayHighlight

    private var cal: Calendar {
        var c = Calendar.current
        c.firstWeekday = 2 // Monday
        return c
    }

    private var weekStart: Date {
        cal.dateInterval(of: .weekOfYear, for: selectedDay)?.start ?? selectedDay
    }

    var body: some View {
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: weekStart) }
        VStack(alignment: .leading, spacing: 8) {
            Text(weekTitle(days))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.inkMuted)
            HStack(spacing: 4) {
                Button { shift(-7) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Previous week")
                ForEach(days, id: \.self) { day in
                    let selected = cal.isDate(day, inSameDayAs: selectedDay)
                    let today = cal.isDateInToday(day)
                    Button {
                        withAnimation(.bouncy(duration: 0.35)) { selectedDay = day }
                    } label: {
                        VStack(spacing: 4) {
                            Text(today ? "Today" : day.formatted(.dateTime.weekday(.abbreviated)))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(selected ? Color.brand : Color.inkMuted)
                            Text(day.formatted(.dateTime.day()))
                                .font(.system(.title3, design: .rounded, weight: .heavy))
                                .foregroundStyle(selected ? .white : Color.ink)
                                .frame(width: 38, height: 38)
                                .background {
                                    if selected {
                                        Circle().fill(Color.brand).matchedGeometryEffect(id: "day", in: dayHighlight)
                                    }
                                }
                            Circle()
                                .fill(hasItems(day) ? Color.leaf : .clear)
                                .frame(width: 5, height: 5)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                Button { shift(7) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Next week")
            }
            .font(.headline)
        }
        .sensoryFeedback(.selection, trigger: selectedDay)
    }

    private func shift(_ days: Int) {
        withAnimation(.snappy) { selectedDay = cal.date(byAdding: .day, value: days, to: selectedDay) ?? selectedDay }
    }

    private func hasItems(_ day: Date) -> Bool {
        !store.events(on: day).isEmpty || !store.chores(on: day).isEmpty
    }

    private func weekTitle(_ days: [Date]) -> String {
        guard let first = days.first, let last = days.last else { return "" }
        let month1 = first.formatted(.dateTime.month(.abbreviated))
        let month2 = last.formatted(.dateTime.month(.abbreviated))
        let day1 = first.formatted(.dateTime.day())
        let day2 = last.formatted(.dateTime.day())
        let year = last.formatted(.dateTime.year())
        return month1 == month2 ? "\(month1) \(day1) – \(day2), \(year)" : "\(month1) \(day1) – \(month2) \(day2), \(year)"
    }
}

// MARK: - Day timeline

struct DayTimeline: View {
    @Environment(HouseholdStore.self) private var store
    var day: Date
    var items: [TimelineItem]
    var onTap: (TimelineItem) -> Void

    private let firstHour = 6
    private let lastHour = 24
    private let hourHeight: CGFloat = 60
    private let gutter: CGFloat = 52

    var body: some View {
        let allDay = items.filter { item in
            if case .chore(let chore) = item.kind { return !chore.hasDueTime }
            return false
        }
        let timed = items.filter { item in !allDay.contains { $0.id == item.id } }

        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if !allDay.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Any time today").font(.caption.weight(.heavy)).foregroundStyle(Color.inkMuted)
                            ForEach(allDay) { item in
                                if case .chore(let chore) = item.kind { chorePill(chore) }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)
                    }

                    ZStack(alignment: .topLeading) {
                        hourGrid
                        GeometryReader { geo in
                            let width = geo.size.width - gutter - 8
                            ForEach(layout(timed)) { placed in
                                block(for: placed.item)
                                    .frame(width: max(40, width / CGFloat(placed.lanes) - 4), height: max(26, height(placed.item)))
                                    .offset(x: gutter + width / CGFloat(placed.lanes) * CGFloat(placed.lane), y: y(placed.item.start))
                            }
                            if Calendar.current.isDateInToday(day) {
                                nowLine(width: geo.size.width)
                            }
                        }
                    }
                    .frame(height: CGFloat(lastHour - firstHour) * hourHeight)
                    .padding(.trailing, 8)
                }
                .padding(.bottom, 24)
            }
            .onAppear { proxy.scrollTo(scrollHour, anchor: .top) }
            .onChange(of: day) { proxy.scrollTo(scrollHour, anchor: .top) }
        }
        .background(Color.clear)
    }

    private var scrollHour: Int {
        let hour = Calendar.current.isDateInToday(day) ? Calendar.current.component(.hour, from: .now) - 1 : 7
        return min(max(hour, firstHour), lastHour - 4)
    }

    private var hourGrid: some View {
        VStack(spacing: 0) {
            ForEach(firstHour..<lastHour, id: \.self) { hour in
                HStack(alignment: .top, spacing: 6) {
                    Text(hourLabel(hour))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.inkMuted)
                        .frame(width: gutter - 8, alignment: .trailing)
                        .offset(y: -7)
                    Rectangle().fill(Color.hairline).frame(height: 1)
                }
                .frame(height: hourHeight, alignment: .top)
                .id(hour)
            }
        }
    }

    private func hourLabel(_ hour: Int) -> String {
        let h = hour % 12 == 0 ? 12 : hour % 12
        return "\(h)\(hour < 12 || hour == 24 ? "am" : "pm")"
    }

    private func y(_ date: Date) -> CGFloat {
        let cal = Calendar.current
        let parts = cal.dateComponents([.hour, .minute], from: date)
        let hours = Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60 - Double(firstHour)
        return CGFloat(max(0, hours)) * hourHeight
    }

    private func height(_ item: TimelineItem) -> CGFloat {
        CGFloat(item.end.timeIntervalSince(item.start) / 3600) * hourHeight - 2
    }

    private func nowLine(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            Circle().fill(Color.rose).frame(width: 9, height: 9)
            Rectangle().fill(Color.rose).frame(height: 2)
        }
        .frame(width: width - gutter + 4)
        .offset(x: gutter - 4, y: y(.now) - 4)
        .accessibilityHidden(true)
    }

    // MARK: Blocks

    @ViewBuilder
    private func block(for item: TimelineItem) -> some View {
        switch item.kind {
        case .event(let event):
            let rsvp = event.invites.first { $0.roommateID == store.meID }?.rsvp
            Button { onTap(item) } label: {
                HStack(alignment: .top, spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(event.color.color).frame(width: 4)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title).font(.caption.weight(.bold)).foregroundStyle(Color.ink).lineLimit(2)
                        HStack(spacing: -4) {
                            AvatarView(roommate: store.roommate(event.creatorID), size: 16)
                            ForEach(event.invites, id: \.roommateID) { AvatarView(roommate: store.roommate($0.roommateID), size: 16) }
                        }
                    }
                    Spacer(minLength: 0)
                    if rsvp == .pending { Circle().fill(Color.rose).frame(width: 7, height: 7) }
                    if event.timeChange?.status == .open { Image(systemName: "clock.arrow.circlepath").font(.caption2).foregroundStyle(Color.rose) }
                }
                .padding(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(event.color.color.opacity(0.16), in: .rect(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(event.title), \(item.start.formatted(date: .omitted, time: .shortened))")

        case .reservation(let reservation):
            let mine = reservation.roommateID == store.meID
            Button { onTap(item) } label: {
                HStack(spacing: 6) {
                    Image(systemName: reservation.room.symbol).font(.caption2)
                    Text("\(reservation.room.title) · \(store.name(reservation.roommateID))")
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(mine ? Color.white : Color.sky)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, 4)
                .background(mine ? Color.sky : Color.skySoft, in: .rect(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.sky.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: mine ? [] : [4, 3])))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(reservation.room.title) reserved by \(store.name(reservation.roommateID))")

        case .chore(let chore):
            chorePill(chore)
        }
    }

    private func chorePill(_ chore: Chore) -> some View {
        HStack(spacing: 6) {
            Image(systemName: chore.isDone ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(chore.isDone ? Color.leaf : Color.inkMuted)
            Image(systemName: chore.symbol)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.butterDeep)
            Text(chore.title)
                .font(.caption.weight(.semibold))
                .strikethrough(chore.isDone)
                .lineLimit(1)
            Spacer(minLength: 0)
            AvatarView(roommate: store.roommate(chore.ownerID), size: 16)
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.butterSoft, in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    // MARK: Overlap layout

    struct Placed: Identifiable {
        var item: TimelineItem
        var lane: Int
        var lanes: Int
        var id: String { item.id }
    }

    /// Puts overlapping items side by side.
    private func layout(_ items: [TimelineItem]) -> [Placed] {
        var result: [Placed] = []
        var cluster: [(TimelineItem, Int)] = []
        var laneEnds: [Date] = []
        var clusterEnd = Date.distantPast

        func flush() {
            let lanes = max(1, laneEnds.count)
            result += cluster.map { Placed(item: $0.0, lane: $0.1, lanes: lanes) }
            cluster = []
            laneEnds = []
        }

        for item in items.sorted(by: { $0.start < $1.start }) {
            if item.start >= clusterEnd { flush() }
            if let lane = laneEnds.firstIndex(where: { $0 <= item.start }) {
                laneEnds[lane] = item.end
                cluster.append((item, lane))
            } else {
                laneEnds.append(item.end)
                cluster.append((item, laneEnds.count - 1))
            }
            clusterEnd = max(clusterEnd, item.end)
        }
        flush()
        return result
    }
}

// MARK: - Agenda (iPad)

struct AgendaList: View {
    @Environment(HouseholdStore.self) private var store
    var day: Date
    var items: [TimelineItem]
    var onTap: (TimelineItem) -> Void

    var body: some View {
        List {
            Section(day.formatted(.dateTime.weekday(.wide).month().day())) {
                if items.isEmpty { Text("Nothing planned.").foregroundStyle(Color.inkMuted) }
                ForEach(items) { item in
                    Button { onTap(item) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: symbol(item))
                                .foregroundStyle(Color.brand)
                                .frame(width: 24)
                            VStack(alignment: .leading) {
                                Text(title(item)).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                                Text(time(item)).font(.footnote).foregroundStyle(Color.inkMuted)
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }

    private func symbol(_ item: TimelineItem) -> String {
        switch item.kind {
        case .event: "calendar"
        case .reservation(let r): r.room.symbol
        case .chore: "checklist"
        }
    }

    private func title(_ item: TimelineItem) -> String {
        switch item.kind {
        case .event(let e): e.title
        case .reservation(let r): "\(r.room.title) · \(store.name(r.roommateID))"
        case .chore(let c): c.title
        }
    }

    private func time(_ item: TimelineItem) -> String {
        if case .chore(let c) = item.kind, !c.hasDueTime { return "Any time" }
        return "\(item.start.formatted(date: .omitted, time: .shortened)) – \(item.end.formatted(date: .omitted, time: .shortened))"
    }
}

#Preview {
    NavigationStack { CalendarView() }
        .environment(HouseholdStore.preview)
}
