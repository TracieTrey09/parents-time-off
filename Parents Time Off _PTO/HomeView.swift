import SwiftUI
import CoreData

// MARK: - Home Tab

/// How the Home tab shows the calendar.
private enum CalendarMode: String, CaseIterable, Identifiable {
    case month = "Month"
    case agenda = "Agenda"

    var id: String { rawValue }
}

/// Home tab: a month calendar with the selected day's accepted PTO requests listed
/// below, or an agenda of everything coming up.
struct HomeView: View {
    @FetchRequest(sortDescriptors: [
        NSSortDescriptor(key: "startDate", ascending: true)
    ]) private var requests: FetchedResults<CareRequest>

    @FetchRequest(sortDescriptors: []) private var parentProfiles: FetchedResults<ParentProfile>

    @State private var selectedDate = Date()
    @State private var mode: CalendarMode = .month
    @State private var calendarMessage: String?

    @Environment(\.isDemo) private var isDemo
    @AppStorage(UserRole.storageKey) private var role: UserRole = .parent
    @AppStorage(UserRole.memberNameKey) private var memberName = ""
    @AppStorage(NotificationManager.enabledKey) private var notificationsEnabled = true
    // Which requests are accepted depends on their responses, so refresh when any change.
    private let dataChanges = DataChanges.shared

    private let calendar = Calendar.current

    /// "Welcome, Alex" with the signed-in person's first name, or just "Welcome"
    /// if they haven't set a name yet.
    private var welcomeText: String {
        let rawName = role == .parent ? (parentProfiles.first?.name ?? "") : memberName
        let firstName = rawName.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
        return firstName.isEmpty ? "Welcome" : "Welcome, \(firstName)"
    }

    /// Every accepted request, for scheduling its reminders.
    private var reminderInfos: [ReminderInfo] {
        acceptedRequests
            .map {
                ReminderInfo(
                    key: String($0.sentAt.timeIntervalSince1970),
                    name: $0.name,
                    start: $0.startDate,
                    end: $0.endDate,
                    acceptedBy: $0.acceptedNames.formatted(.list(type: .and))
                )
            }
    }

    /// Requests that a village member accepted. The parent sees all of them; a
    /// village member only sees the ones they accepted themselves.
    private var acceptedRequests: [CareRequest] {
        requests.filter { request in
            let acceptedBy = request.acceptedNames
            switch role {
            case .parent: return !acceptedBy.isEmpty
            case .villageMember: return acceptedBy.contains(memberName)
            }
        }
    }

    /// Requests on the selected day in `acceptedRequests`.
    private var acceptedRequestsForSelectedDate: [CareRequest] {
        acceptedRequests.filter { calendar.isDate($0.startDate, inSameDayAs: selectedDate) }
    }

    /// Days with an accepted request, for the dots on the month view.
    private var requestDays: Set<Date> {
        Set(acceptedRequests.map { calendar.startOfDay(for: $0.startDate) })
    }

    /// Accepted requests from today on, grouped by day, for the agenda.
    private var agendaDays: [(day: Date, requests: [CareRequest])] {
        let today = calendar.startOfDay(for: .now)
        let upcomingRequests = acceptedRequests.filter { calendar.startOfDay(for: $0.startDate) >= today }

        let days = Set(upcomingRequests.map { calendar.startOfDay(for: $0.startDate) })

        return days.sorted().map { day in
            (
                day,
                upcomingRequests.filter { calendar.isDate($0.startDate, inSameDayAs: day) }
            )
        }
    }

    var body: some View {
        let _ = dataChanges.revision  // redraw when any data changes
        NavigationStack {
            List {
                Section {
                    Picker("View", selection: $mode) {
                        ForEach(CalendarMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                switch mode {
                case .month:
                    monthSections
                case .agenda:
                    agendaSections
                }
            }
            .brandTabBackground()
            .navigationTitle("Home")
            // Keep reminders in step with accepted requests, and with the
            // notifications switch on the Profile tab.
            .task(id: [reminderInfos.hashValue, notificationsEnabled ? 1 : 0]) {
                // Syncing replaces every scheduled reminder, so the demo's sample
                // requests must not touch the real ones.
                guard !isDemo else { return }
                NotificationManager.shared.syncReminders(reminderInfos)
            }
            .alert(
                "Calendar",
                isPresented: Binding(
                    get: { calendarMessage != nil },
                    set: { if !$0 { calendarMessage = nil } }
                )
            ) {
                Button("OK") { calendarMessage = nil }
            } message: {
                Text(calendarMessage ?? "")
            }
        }
        // Welcome text at the very top, above the "Home" title.
        .safeAreaInset(edge: .top, spacing: 0) {
            Text(welcomeText)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.top, 8)
                .background(Color("TabBackground"))
                .accessibilityAddTraits(.isHeader)
        }
    }

    // MARK: - Month view

    @ViewBuilder
    private var monthSections: some View {
        // Month calendar with dots on days that have something.
        Section {
            MonthCalendarView(
                selectedDate: $selectedDate,
                requestDays: requestDays
            )
        }

        // The selected day's accepted requests.
        Section(selectedDate.formatted(date: .complete, time: .omitted)) {
            if acceptedRequestsForSelectedDate.isEmpty {
                // Compact on purpose: the full-size ContentUnavailableView is too
                // tall to fit under the month calendar and slides behind the tab bar.
                Label("No PTO on this day.", systemImage: "calendar")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
            } else {
                rows(requests: acceptedRequestsForSelectedDate)
            }
        }
    }

    // MARK: - Agenda view

    @ViewBuilder
    private var agendaSections: some View {
        if agendaDays.isEmpty {
            Section {
                ContentUnavailableView(
                    "Nothing Coming Up",
                    systemImage: "calendar",
                    description: Text("PTO requests that get accepted will show up here.")
                )
            }
        } else {
            ForEach(agendaDays, id: \.day) { entry in
                Section(agendaTitle(for: entry.day)) {
                    rows(requests: entry.requests)
                }
            }
        }
    }

    private func agendaTitle(for day: Date) -> String {
        let text = day.formatted(.dateTime.weekday(.wide).month(.wide).day())
        if calendar.isDateInToday(day) { return "Today · \(text)" }
        if calendar.isDateInTomorrow(day) { return "Tomorrow · \(text)" }
        return text
    }

    // MARK: - Rows

    /// A day's accepted requests. Swipe right (or press and hold) to add one to
    /// the Calendar app.
    @ViewBuilder
    private func rows(requests: [CareRequest]) -> some View {
        // Village requests show up here once someone accepts.
        ForEach(requests, id: \.objectID) { request in
            AcceptedRequestRow(request: request)
                .modifier(AddToCalendarActions {
                    addToCalendar(
                        key: "request-\(request.sentAt.timeIntervalSince1970)",
                        title: request.name,
                        notes: [
                            "Accepted by \(request.acceptedNames.formatted(.list(type: .and)))",
                            request.notes
                        ]
                        .filter { !$0.isEmpty }
                        .joined(separator: "\n"),
                        start: request.startDate,
                        end: request.endDate,
                        isAllDay: false
                    )
                })
        }
    }

    // MARK: - Apple Calendar

    private func addToCalendar(
        key: String,
        title: String,
        notes: String,
        start: Date,
        end: Date,
        isAllDay: Bool
    ) {
        guard !isDemo else {
            calendarMessage = "Adding to your calendar is turned off in the demo."
            return
        }
        guard !CalendarExporter.hasAdded(key) else {
            calendarMessage = "\"\(title)\" is already in your calendar."
            return
        }
        Task {
            do {
                try await CalendarExporter.add(
                    key: key,
                    title: title,
                    notes: notes,
                    start: start,
                    end: end,
                    isAllDay: isAllDay
                )
                calendarMessage = "Added \"\(title)\" to your calendar."
            } catch {
                calendarMessage = error.localizedDescription
            }
        }
    }
}

/// Adds "Add to Calendar" as a swipe action and a press-and-hold menu item.
private struct AddToCalendarActions: ViewModifier {
    let action: () -> Void

    init(_ action: @escaping () -> Void) {
        self.action = action
    }

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .leading) {
                Button("Add to Calendar", systemImage: "calendar.badge.plus", action: action)
                    .tint(Color.brandAccent)
            }
            .contextMenu {
                Button("Add to Calendar", systemImage: "calendar.badge.plus", action: action)
            }
    }
}

// MARK: - Accepted Request Row

/// A village request on the calendar, with who accepted it.
private struct AcceptedRequestRow: View {
    @ObservedObject var request: CareRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(request.name, systemImage: "person.2.circle")
                .font(.headline)

            Text("\(request.startDate.formatted(date: .omitted, time: .shortened)) – \(request.endDate.formatted(date: .omitted, time: .shortened))")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("Accepted by \(request.acceptedNames.formatted(.list(type: .and)))")
                .font(.footnote)
                .foregroundStyle(Color.brandTealText)

            if !request.notes.isEmpty {
                Text(request.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Attendee Row

/// A person's name with accept and decline buttons.
struct AttendeeRow: View {
    let name: String
    let status: RSVPStatus
    /// False when accepting isn't allowed, e.g. someone else already accepted.
    let canAccept: Bool
    /// Spoken by VoiceOver when Accept is locked.
    var lockedHint = "Another attendee has already accepted"
    /// False once a request is closed (cancelled or over), so neither button works.
    var canDecline = true
    /// Called with the new response when a button is tapped.
    let setStatus: (RSVPStatus) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(name)
                Text(status.label)
                    .font(.caption)
                    .foregroundStyle(statusColor)
            }

            Spacer()

            // Tapping the active response again returns the person to pending.
            Button("Accept", systemImage: "checkmark.circle.fill") {
                setStatus(status == .accepted ? .pending : .accepted)
            }
            .foregroundStyle(status == .accepted ? Color.brandTealText : Color.secondary)
            .disabled(!canAccept)
            .accessibilityHint(canAccept ? "" : lockedHint)

            Button("Decline", systemImage: "xmark.circle.fill") {
                setStatus(status == .declined ? .pending : .declined)
            }
            .foregroundStyle(status == .declined ? .red : .secondary)
            .disabled(!canDecline)
        }
        // Icon-only buttons; .borderless keeps each tappable on its own inside a Form row.
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.title2)
        .accessibilityElement(children: .contain)
    }

    private var statusColor: Color {
        switch status {
        case .pending, .cancelled: .secondary
        case .accepted: Color.brandTealText
        case .declined: .red
        }
    }
}

#Preview {
    HomeView()
        .brandScreen()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}

#Preview("Populated") {
    HomeView()
        .brandScreen()
        .environment(\.managedObjectContext, PersistenceController.populated.container.viewContext)
}
