import SwiftUI
import CoreData

// MARK: - Home Tab

/// How the Home tab shows the calendar.
private enum CalendarMode: String, CaseIterable, Identifiable {
    case month = "Month"
    case agenda = "Agenda"

    var id: String { rawValue }
}

/// Home tab: a month calendar with the selected day's events listed below, or an
/// agenda of everything coming up.
struct HomeView: View {
    @Environment(\.managedObjectContext) private var context
    // Title breaks ties so events starting at the same time keep a stable order.
    @FetchRequest(sortDescriptors: [
        NSSortDescriptor(key: "startDate", ascending: true),
        NSSortDescriptor(key: "title", ascending: true)
    ]) private var events: FetchedResults<CalendarEvent>

    @FetchRequest(sortDescriptors: [
        NSSortDescriptor(key: "startDate", ascending: true)
    ]) private var requests: FetchedResults<CareRequest>

    @State private var selectedDate = Date()
    @State private var mode: CalendarMode = .month
    @State private var editorTarget: EditorTarget?
    @State private var calendarMessage: String?

    @Environment(\.isDemo) private var isDemo
    @AppStorage(UserRole.storageKey) private var role: UserRole = .parent
    @AppStorage(UserRole.memberNameKey) private var memberName = ""
    @AppStorage(NotificationManager.enabledKey) private var notificationsEnabled = true
    // Which requests are accepted depends on their responses, so refresh when any change.
    private let dataChanges = DataChanges.shared

    private let calendar = Calendar.current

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

    /// Events that fall on the selected day, in start-time order.
    private var eventsForSelectedDate: [CalendarEvent] {
        events.filter { calendar.isDate($0.startDate, inSameDayAs: selectedDate) }
    }

    /// Days with an event or an accepted request, for the dots on the month view.
    private var eventDays: Set<Date> {
        Set(events.map { calendar.startOfDay(for: $0.startDate) })
    }

    private var requestDays: Set<Date> {
        Set(acceptedRequests.map { calendar.startOfDay(for: $0.startDate) })
    }

    /// Everything from today on, grouped by day, for the agenda.
    private var agendaDays: [(day: Date, events: [CalendarEvent], requests: [CareRequest])] {
        let today = calendar.startOfDay(for: .now)
        let upcomingEvents = events.filter { calendar.startOfDay(for: $0.startDate) >= today }
        let upcomingRequests = acceptedRequests.filter { calendar.startOfDay(for: $0.startDate) >= today }

        let days = Set(upcomingEvents.map { calendar.startOfDay(for: $0.startDate) })
            .union(upcomingRequests.map { calendar.startOfDay(for: $0.startDate) })

        return days.sorted().map { day in
            (
                day,
                upcomingEvents.filter { calendar.isDate($0.startDate, inSameDayAs: day) },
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
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add Event", systemImage: "plus") {
                        editorTarget = .new
                    }
                }
            }
            // One sheet handles both adding and editing.
            .sheet(item: $editorTarget) { target in
                switch target {
                case .new:
                    EventEditorView(event: nil, defaultDate: selectedDate)
                case .existing(let event):
                    EventEditorView(event: event, defaultDate: selectedDate)
                }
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
    }

    // MARK: - Month view

    @ViewBuilder
    private var monthSections: some View {
        // Month calendar with dots on days that have something.
        Section {
            MonthCalendarView(
                selectedDate: $selectedDate,
                eventDays: eventDays,
                requestDays: requestDays
            )
        }

        // The selected day's events and accepted requests.
        Section(selectedDate.formatted(date: .complete, time: .omitted)) {
            if eventsForSelectedDate.isEmpty && acceptedRequestsForSelectedDate.isEmpty {
                // Compact on purpose: the full-size ContentUnavailableView is too
                // tall to fit under the month calendar and slides behind the tab bar.
                Label("No events. Tap + to add one on this day.", systemImage: "calendar")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
            } else {
                rows(events: eventsForSelectedDate, requests: acceptedRequestsForSelectedDate)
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
                    description: Text("Events you add and PTO requests that get accepted will show up here.")
                )
            }
        } else {
            ForEach(agendaDays, id: \.day) { entry in
                Section(agendaTitle(for: entry.day)) {
                    rows(events: entry.events, requests: entry.requests)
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

    /// A day's events, then its accepted requests. Swipe right (or press and
    /// hold) to add one to the Calendar app; swipe left to delete an event.
    @ViewBuilder
    private func rows(events: [CalendarEvent], requests: [CareRequest]) -> some View {
        ForEach(events, id: \.objectID) { event in
            Button {
                editorTarget = .existing(event)
            } label: {
                EventRow(event: event)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the event to edit")
            .modifier(AddToCalendarActions {
                addToCalendar(
                    key: event.objectID.uriRepresentation().absoluteString,
                    title: event.title,
                    notes: event.notes,
                    start: event.startDate,
                    end: event.endDate,
                    isAllDay: event.isAllDay
                )
            })
        }
        .onDelete { offsets in
            for index in offsets {
                context.delete(events[index])
            }
        }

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

/// What the editor sheet is showing: a blank new event or an existing one.
private enum EditorTarget: Identifiable {
    case new
    case existing(CalendarEvent)

    // Hashable ID per event so each event maps to exactly one sheet identity.
    var id: AnyHashable {
        switch self {
        case .new: AnyHashable("new")
        case .existing(let event): AnyHashable(event.objectID)
        }
    }
}

// MARK: - Event Row

private struct EventRow: View {
    @ObservedObject var event: CalendarEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(event.title)
                .font(.headline)

            Text(timeDescription)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if !event.notes.isEmpty {
                Text(event.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if !event.attendees.isEmpty {
                Label(rsvpSummary, systemImage: "person.2")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        // Read the row as a single element, e.g. "Lunch, 12:00 PM to 1:00 PM".
        .accessibilityElement(children: .combine)
    }

    /// e.g. "2 accepted · 1 declined · 1 pending"
    private var rsvpSummary: String {
        let attendees = event.attendees
        return RSVPStatus.allCases
            .compactMap { status in
                let count = attendees.filter { $0.status == status }.count
                return count > 0 ? "\(count) \(status.label.lowercased())" : nil
            }
            .joined(separator: " · ")
    }

    private var timeDescription: String {
        if event.isAllDay {
            return "All day"
        }
        let start = event.startDate.formatted(date: .omitted, time: .shortened)
        let end = event.endDate.formatted(date: .omitted, time: .shortened)
        return "\(start) – \(end)"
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

// MARK: - Add / Edit Sheet

/// Form for creating a new event, or editing and deleting an existing one.
struct EventEditorView: View {
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// The event being edited, or nil when adding a new one.
    let event: CalendarEvent?

    @State private var title: String
    @State private var notes: String
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var isAllDay: Bool
    @State private var attendees: [Attendee]
    @State private var newAttendeeName = ""
    @State private var showDeleteConfirmation = false

    init(event: CalendarEvent?, defaultDate: Date) {
        self.event = event

        // New events default to the selected day, starting at the next hour.
        let defaultStart = Calendar.current.date(
            bySettingHour: Calendar.current.component(.hour, from: .now) + 1,
            minute: 0,
            second: 0,
            of: defaultDate
        ) ?? defaultDate

        _title = State(initialValue: event?.title ?? "")
        _notes = State(initialValue: event?.notes ?? "")
        _startDate = State(initialValue: event?.startDate ?? defaultStart)
        _endDate = State(initialValue: event?.endDate ?? defaultStart.addingTimeInterval(3600))
        _isAllDay = State(initialValue: event?.isAllDay ?? false)
        _attendees = State(initialValue: event?.attendees ?? [])
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    Toggle("All-day", isOn: $isAllDay)

                    DatePicker(
                        "Starts",
                        selection: $startDate,
                        displayedComponents: isAllDay ? .date : [.date, .hourAndMinute]
                    )
                    DatePicker(
                        "Ends",
                        selection: $endDate,
                        in: startDate...,
                        displayedComponents: isAllDay ? .date : [.date, .hourAndMinute]
                    )
                }

                // Invitees, each with an accept / decline response.
                Section("Attendees") {
                    ForEach($attendees) { $attendee in
                        // Only one attendee can hold "Accepted" per event, so Accept is
                        // locked for everyone else until the current acceptor clears it.
                        AttendeeRow(
                            name: attendee.name,
                            status: attendee.status,
                            canAccept: !attendees.contains {
                                $0.status == .accepted && $0.id != attendee.id
                            },
                            setStatus: { attendee.status = $0 }
                        )
                    }
                    .onDelete { attendees.remove(atOffsets: $0) }

                    HStack {
                        TextField("Add attendee", text: $newAttendeeName)
                            .onSubmit(addAttendee)
                        Button("Add", systemImage: "plus.circle.fill", action: addAttendee)
                            .labelStyle(.iconOnly)
                            .disabled(newAttendeeName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                // Delete only makes sense for an existing event.
                if event != nil {
                    Section {
                        Button("Delete Event", role: .destructive) {
                            showDeleteConfirmation = true
                        }
                    }
                }
            }
            .brandListBackground()
            .navigationTitle(event == nil ? "New Event" : "Edit Event")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.primary)
                        .disabled(!canSave)
                }
            }
            // Keep the end date from falling before the start date.
            .onChange(of: startDate) { _, newStart in
                if endDate < newStart {
                    endDate = newStart.addingTimeInterval(3600)
                }
            }
            // An alert rather than a confirmation dialog, so Cancel is always shown.
            .alert(
                "Delete this event?",
                isPresented: $showDeleteConfirmation
            ) {
                Button("Delete Event", role: .destructive, action: delete)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the event from the calendar.")
            }
        }
    }

    private func addAttendee() {
        let name = newAttendeeName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        attendees.append(Attendee(name: name))
        newAttendeeName = ""
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespaces)

        if let event {
            event.title = trimmedTitle
            event.notes = notes
            event.startDate = startDate
            event.endDate = endDate
            event.isAllDay = isAllDay
            event.attendees = attendees
        } else {
            CalendarEvent.create(
                in: context,
                title: trimmedTitle,
                notes: notes,
                startDate: startDate,
                endDate: endDate,
                isAllDay: isAllDay,
                attendees: attendees
            )
        }
        dismiss()
    }

    private func delete() {
        if let event {
            context.delete(event)
        }
        dismiss()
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

// MARK: - Platform helper

private extension View {
    /// Inline navigation titles are iOS-only; this is a no-op on macOS.
    func navigationBarTitleDisplayModeInline() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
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
