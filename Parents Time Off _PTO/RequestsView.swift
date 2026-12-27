import SwiftUI
import CoreData

// MARK: - Requests Tab

/// Requests tab. Parents send PTO requests and track every one they've sent.
/// Village members see the requests sent to them and accept or decline.
struct RequestsView: View {
    @AppStorage(UserRole.storageKey) private var role: UserRole = .parent

    var body: some View {
        switch role {
        case .parent:
            ParentRequestsView()
        case .villageMember:
            VillageRequestsView()
        }
    }
}

// MARK: - Parent

/// Parent's view: compose a PTO request, and see all requests sent.
private struct ParentRequestsView: View {
    @Environment(\.managedObjectContext) private var context
    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "name", ascending: true)])
    private var village: FetchedResults<VillageMember>
    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "sentAt", ascending: false)])
    private var requests: FetchedResults<CareRequest>
    @FetchRequest(sortDescriptors: [])
    private var parentProfiles: FetchedResults<ParentProfile>
    private let dataChanges = DataChanges.shared

    @State private var name = ""
    @State private var notes = ""
    @State private var startDate = ParentRequestsView.nextHour()
    @State private var endDate = ParentRequestsView.nextHour().addingTimeInterval(3600)
    @State private var requestBeingEdited: CareRequest?
    @FocusState private var isTyping: Bool

    /// Requests only go to village members who haven't deactivated.
    private var activeVillage: [VillageMember] {
        village.filter(\.isActive)
    }

    private var isParentActive: Bool {
        parentProfiles.first?.isActive ?? true
    }

    /// The parent's name, shown on messages they send.
    private var parentName: String {
        let name = parentProfiles.first?.name ?? ""
        return name.isEmpty ? "Parent" : name
    }

    private var canSend: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !activeVillage.isEmpty
    }

    /// Requests still in play, and ones that are over or cancelled.
    private var currentRequests: [CareRequest] { requests.filter(\.isActive) }
    private var pastRequests: [CareRequest] { requests.filter { !$0.isActive } }

    /// Length of the request being written, in hours.
    private var draftHours: Double {
        max(0, endDate.timeIntervalSince(startDate) / 3600)
    }

    /// The most hours any one person has free. Only one person accepts a request,
    /// so that's the longest request anyone could take.
    private var mostHoursAvailable: Double {
        activeVillage.map { max(0, $0.availableHours(in: requests)) }.max() ?? 0
    }

    /// Other requests that run at the same time as this one.
    private var scheduleConflicts: [String] {
        ScheduleConflicts.names(
            start: startDate,
            end: endDate,
            requests: Array(requests)
        )
    }

    var body: some View {
        let _ = dataChanges.revision  // redraw when any data changes
        NavigationStack {
            List {
                if isParentActive {
                    newRequestCard
                } else {
                    Section {
                        Label(
                            "Your account is deactivated. Reactivate it in the Profile tab to send requests.",
                            systemImage: "pause.circle"
                        )
                        .foregroundStyle(.secondary)
                    }
                }
                requestsSection("My Requests", currentRequests, allowDelete: false)
                requestsSection("Past & Cancelled", pastRequests, allowDelete: true)
            }
            .brandTabBackground()
            .navigationTitle("PTO Requests")
            .scrollDismissesKeyboard(.interactively)
            // Notes is multi-line, so Return can't close the keyboard.
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isTyping = false }
                }
            }
            .sheet(isPresented: Binding(
                get: { requestBeingEdited != nil },
                set: { if !$0 { requestBeingEdited = nil } }
            )) {
                if let requestBeingEdited {
                    RequestEditorView(request: requestBeingEdited)
                }
            }
        }
    }

    // MARK: New request card

    private var newRequestCard: some View {
        Section("New PTO Request") {
            TextField("Name", text: $name)
                .focused($isTyping)
            TextField("Notes", text: $notes, axis: .vertical)
                .lineLimit(3...6)
                .focused($isTyping)

            DatePicker(
                "Starts",
                selection: $startDate,
                displayedComponents: [.date, .hourAndMinute]
            )
            DatePicker(
                "Ends",
                selection: $endDate,
                in: startDate...,
                displayedComponents: [.date, .hourAndMinute]
            )
            // Keep the end from falling before the start.
            .onChange(of: startDate) { _, newStart in
                if endDate < newStart {
                    endDate = newStart.addingTimeInterval(3600)
                }
            }

            // Requests only go to people in the village.
            if activeVillage.isEmpty {
                Label("Add people in the Village tab to send requests.", systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Label("Sends to \(activeVillage.count) in your village", systemImage: "person.2")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                // Heads-up, not a block: hours can be added before someone accepts.
                if draftHours > mostHoursAvailable {
                    Label(
                        "No one has \(draftHours.hoursText) available right now (most is \(mostHoursAvailable.hoursText)). Someone would need to add hours before they could accept.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.footnote)
                    .foregroundStyle(Color.brandOrangeText)
                }
            }

            // Heads-up if it clashes with something already planned.
            if !scheduleConflicts.isEmpty {
                Label(
                    "This overlaps \(scheduleConflicts.formatted(.list(type: .and))).",
                    systemImage: "calendar.badge.exclamationmark"
                )
                .font(.footnote)
                .foregroundStyle(Color.brandOrangeText)
            }

            // Say why Send is off. The empty-village case is explained above.
            if !canSend && !activeVillage.isEmpty {
                Label("Enter a name for this request to send it.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Button("Cancel", role: .cancel, action: resetForm)
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)

                Button("Send", action: send)
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .disabled(!canSend)
            }
        }
    }

    // MARK: Request lists

    /// A list of sent requests, whether pending, accepted, declined or closed.
    @ViewBuilder
    private func requestsSection(_ title: String, _ items: [CareRequest], allowDelete: Bool) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items, id: \.objectID) { request in
                    SentRequestCard(
                        request: request,
                        senderName: parentName,
                        onEdit: { requestBeingEdited = request }
                    )
                }
                // Only finished or cancelled requests can be swiped away.
                .onDelete(perform: allowDelete ? { offsets in
                    for index in offsets {
                        context.delete(items[index])
                    }
                } : nil)
            }
        }
    }

    // MARK: Actions

    private func send() {
        // The village hears about it when it syncs to their phones.
        _ = CareRequest.create(
            in: context,
            name: name.trimmingCharacters(in: .whitespaces),
            notes: notes,
            startDate: startDate,
            endDate: endDate,
            // One pending response per person in the village.
            recipients: activeVillage
        )
        resetForm()
    }

    private func resetForm() {
        isTyping = false
        name = ""
        notes = ""
        startDate = Self.nextHour()
        endDate = startDate.addingTimeInterval(3600)
    }

    private static func nextHour() -> Date {
        Calendar.current.dateInterval(of: .hour, for: .now)?.end ?? .now
    }
}

/// A request the parent sent, with its status and each person's response. Only
/// village members can accept or decline; the parent can edit, cancel or delete.
private struct SentRequestCard: View {
    @Environment(\.managedObjectContext) private var context
    @ObservedObject var request: CareRequest
    /// The parent's name, shown on messages they send about this request.
    let senderName: String
    let onEdit: () -> Void

    @State private var showCancelConfirmation = false
    @State private var showDeleteConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(request.name)
                        .font(.headline)
                    Spacer()
                    Text(statusText)
                        .font(.caption.bold())
                        .foregroundStyle(statusColor)
                    optionsMenu
                }

                Text(timeDescription(for: request))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if !request.notes.isEmpty {
                    Text(request.notes)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)

            ForEach(request.responses, id: \.objectID) { response in
                HStack {
                    Text(response.memberName)
                    Spacer()
                    Text(request.displayLabel(for: response))
                        .foregroundStyle(response.status.color)
                }
                .font(.footnote)
                .accessibilityElement(children: .combine)
            }

            RequestMessagesButton(
                request: request,
                senderName: senderName,
                senderRole: .parent
            )
        }
        .padding(.vertical, 4)
        // Alerts rather than confirmation dialogs, so the cancel choice is always shown.
        .alert(
            "Cancel this request?",
            isPresented: $showCancelConfirmation
        ) {
            Button("Cancel Request", role: .destructive, action: cancelRequest)
            Button("Keep Request", role: .cancel) {}
        } message: {
            Text("Your village will be told. Any hours it used are given back, and it moves to Past & Cancelled.")
        }
        .alert(
            "Delete this request?",
            isPresented: $showDeleteConfirmation
        ) {
            Button("Delete Request", role: .destructive) {
                context.delete(request)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes it and its messages for everyone.")
        }
    }

    /// Edit, cancel or delete, depending on where the request stands.
    private var optionsMenu: some View {
        Menu {
            if request.canEdit {
                Button("Edit", systemImage: "pencil", action: onEdit)
            }
            if request.isActive {
                Button("Cancel Request", systemImage: "xmark.circle", role: .destructive) {
                    showCancelConfirmation = true
                }
            } else {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    showDeleteConfirmation = true
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
        }
        // Borderless so it's tappable on its own inside a list row.
        .buttonStyle(.borderless)
        .accessibilityLabel("Request options")
    }

    private func cancelRequest() {
        request.cancel()
    }

    private var statusText: String {
        switch request.status {
        case .accepted, .completed:
            "\(request.status.label) by \(request.acceptedNames.formatted(.list(type: .and)))"
        case .pending, .declined, .cancelled, .expired:
            request.status.label
        }
    }

    private var statusColor: Color {
        switch request.status {
        case .accepted, .completed: Color.brandTealText
        case .declined: .red
        case .pending: Color.brandOrangeText
        case .cancelled, .expired: .secondary
        }
    }
}

// MARK: - Edit a sent request

/// Change a request that nobody has accepted yet. Saving sends it to the village
/// again, so earlier answers are cleared.
private struct RequestEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @FetchRequest(sortDescriptors: []) private var requests: FetchedResults<CareRequest>
    @ObservedObject var request: CareRequest

    @State private var name: String
    @State private var notes: String
    @State private var startDate: Date
    @State private var endDate: Date
    @FocusState private var isTyping: Bool

    init(request: CareRequest) {
        self.request = request
        _name = State(initialValue: request.name)
        _notes = State(initialValue: request.notes)
        _startDate = State(initialValue: request.startDate)
        _endDate = State(initialValue: request.endDate)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Other requests at the same time as the edited request.
    private var scheduleConflicts: [String] {
        ScheduleConflicts.names(
            start: startDate,
            end: endDate,
            requests: requests.filter { $0.objectID != request.objectID }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .focused($isTyping)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                        .focused($isTyping)
                }

                Section {
                    DatePicker(
                        "Starts",
                        selection: $startDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    DatePicker(
                        "Ends",
                        selection: $endDate,
                        in: startDate...,
                        displayedComponents: [.date, .hourAndMinute]
                    )

                    if !scheduleConflicts.isEmpty {
                        Label(
                            "This overlaps \(scheduleConflicts.formatted(.list(type: .and))).",
                            systemImage: "calendar.badge.exclamationmark"
                        )
                        .font(.footnote)
                        .foregroundStyle(Color.brandOrangeText)
                    }
                } footer: {
                    Text("Saving sends the updated request to your village again and clears earlier responses.")
                }
            }
            .brandTabBackground()
            .navigationTitle("Edit Request")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isTyping = false }
                }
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
            // Keep the end from falling before the start.
            .onChange(of: startDate) { _, newStart in
                if endDate < newStart {
                    endDate = newStart.addingTimeInterval(3600)
                }
            }
        }
    }

    private func save() {
        request.name = name.trimmingCharacters(in: .whitespaces)
        request.notes = notes
        request.startDate = startDate
        request.endDate = endDate
        request.reopen()
        dismiss()
    }
}

// MARK: - Village Member

/// Village member's view: the PTO requests sent to them.
private struct VillageRequestsView: View {
    @AppStorage(UserRole.memberNameKey) private var memberName = ""
    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "name", ascending: true)])
    private var village: FetchedResults<VillageMember>
    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "sentAt", ascending: false)])
    private var requests: FetchedResults<CareRequest>
    private let dataChanges = DataChanges.shared

    private var me: VillageMember? {
        village.first { $0.name == memberName }
    }

    /// Requests that were sent to this person. Once someone accepts, only that
    /// person (and the parent) keeps it; it drops out of everyone else's list. If
    /// the accepter backs out, it comes back for everyone.
    private var myRequests: [CareRequest] {
        requests.filter { request in
            guard request.responses.contains(where: { $0.memberName == memberName }) else {
                return false
            }
            let acceptedBy = request.acceptedNames
            return acceptedBy.isEmpty || acceptedBy.contains(memberName)
        }
    }

    private var currentRequests: [CareRequest] { myRequests.filter(\.isActive) }
    private var pastRequests: [CareRequest] { myRequests.filter { !$0.isActive } }

    var body: some View {
        let _ = dataChanges.revision  // redraw when any data changes
        NavigationStack {
            List {
                if me == nil {
                    ContentUnavailableView(
                        "Choose who you are",
                        systemImage: "person.crop.circle.badge.questionmark",
                        description: Text("Pick your name in the Profile tab to see your PTO requests.")
                    )
                } else if me?.isActive == false {
                    ContentUnavailableView(
                        "Account deactivated",
                        systemImage: "pause.circle",
                        description: Text("Reactivate your account in the Profile tab to respond to PTO requests.")
                    )
                } else if myRequests.isEmpty {
                    ContentUnavailableView(
                        "No PTO Requests",
                        systemImage: "tray",
                        description: Text("Requests sent to you will show up here.")
                    )
                } else {
                    requestsSection("Requests", currentRequests)
                    requestsSection("Past & Cancelled", pastRequests)
                }
            }
            .brandTabBackground()
            .navigationTitle("PTO Requests")
        }
    }

    @ViewBuilder
    private func requestsSection(_ title: String, _ items: [CareRequest]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items, id: \.objectID) { request in
                    IncomingRequestCard(
                        request: request,
                        memberName: memberName,
                        availableHours: me?.availableHours(in: requests) ?? 0,
                        clashingRequestNames: requests
                            .filter {
                                $0.objectID != request.objectID
                                    && $0.isActive
                                    && $0.acceptedNames.contains(memberName)
                                    && $0.overlaps(start: request.startDate, end: request.endDate)
                            }
                            .map(\.name)
                    )
                }
            }
        }
    }
}

/// A request sent to this village member, with Accept / Decline for them only.
private struct IncomingRequestCard: View {
    @ObservedObject var request: CareRequest
    let memberName: String
    /// Hours this person has free to cover a request. Passed in as a plain value so
    /// the card redraws when it changes.
    let availableHours: Double
    /// Names of other requests this person already accepted at the same time.
    let clashingRequestNames: [String]

    /// This person's own response; they can't change anyone else's.
    private var myResponse: RequestResponse? {
        request.responses.first { $0.memberName == memberName }
    }

    /// What this person may do, and why not if they can't. They can always tap
    /// again to clear their own acceptance, unless the request is closed.
    private var responseState: (canAccept: Bool, canDecline: Bool, hint: String) {
        guard let myResponse else { return (false, false, "") }

        // Cancelled or over: nothing left to answer.
        if !request.isActive {
            let reason = request.status == .cancelled
                ? "The parent cancelled this request"
                : "This request has ended"
            return (false, false, reason)
        }
        if myResponse.status == .accepted {
            return (true, true, "")
        }
        if request.responses.contains(where: { $0.status == .accepted }) {
            return (false, true, "Another attendee has already accepted")
        }
        // Accepting uses up hours this person gave, so they need enough left.
        if availableHours < request.durationHours {
            return (false, true, "Not enough hours available. This request needs \(request.durationHours.hoursText).")
        }
        return (true, true, "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(request.name)
                        .font(.headline)
                    Spacer()
                    // Say so when it's no longer open.
                    if !request.isActive {
                        Text(request.status.label)
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                }

                Text(timeDescription(for: request))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if !request.notes.isEmpty {
                    Text(request.notes)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                // Let them know when someone else has already taken it.
                if request.isActive, let taken = takenByOthers {
                    Text("Accepted by \(taken)")
                        .font(.footnote)
                        .foregroundStyle(Color.brandTealText)
                }

                // Heads-up before they double-book themselves.
                if request.isActive, myResponse?.status != .accepted,
                   !clashingRequestNames.isEmpty {
                    Label(
                        "You already accepted \(clashingRequestNames.map { "\"\($0)\"" }.formatted(.list(type: .and))) at this time.",
                        systemImage: "calendar.badge.exclamationmark"
                    )
                    .font(.footnote)
                    .foregroundStyle(Color.brandOrangeText)
                }
            }
            .accessibilityElement(children: .combine)

            if let myResponse {
                AttendeeRow(
                    name: myResponse.memberName,
                    status: myResponse.status,
                    canAccept: responseState.canAccept,
                    lockedHint: responseState.hint,
                    canDecline: responseState.canDecline,
                    setStatus: { myResponse.status = $0 }
                )
            }

            RequestMessagesButton(
                request: request,
                senderName: memberName,
                senderRole: .villageMember
            )
        }
        .padding(.vertical, 4)
    }

    private var takenByOthers: String? {
        let others = request.responses
            .filter { $0.status == .accepted && $0.memberName != memberName }
            .map(\.memberName)
        return others.isEmpty ? nil : others.formatted(.list(type: .and))
    }
}

// MARK: - Shared helpers

/// Finds what already runs at a given time, so people can be warned about clashes.
private enum ScheduleConflicts {
    /// Quoted names of the active requests that overlap the time range, at most three.
    static func names(
        start: Date,
        end: Date,
        requests: [CareRequest]
    ) -> [String] {
        let requestNames = requests
            .filter { $0.isActive && $0.overlaps(start: start, end: end) }
            .map { "\"\($0.name)\"" }
        return Array(requestNames.prefix(3))
    }
}

/// e.g. "Dec 21, 2026 at 1:00 PM – Dec 21, 2026 at 3:00 PM (2 hrs)"
private func timeDescription(for request: CareRequest) -> String {
    let start = request.startDate.formatted(date: .abbreviated, time: .shortened)
    let end = request.endDate.formatted(date: .abbreviated, time: .shortened)
    return "\(start) – \(end) (\(request.durationHours.hoursText))"
}

private extension CareRequest {
    /// What to show for a person's answer. Once someone has accepted, everyone who
    /// hadn't answered is "Covered" instead of "Pending", since nothing is waiting
    /// on them. Their stored answer stays pending, so the request goes back to
    /// open for everyone if the person who accepted backs out.
    func displayLabel(for response: RequestResponse) -> String {
        let isCovered = isActive
            && response.status == .pending
            && responses.contains { $0.status == .accepted }
        return isCovered ? "Covered" : response.status.label
    }
}

private extension RSVPStatus {
    var color: Color {
        switch self {
        case .pending, .cancelled: .secondary
        case .accepted: Color.brandTealText
        case .declined: .red
        }
    }
}

#Preview {
    RequestsView()
        .brandScreen()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}

#Preview("Populated") {
    RequestsView()
        .brandScreen()
        .environment(\.managedObjectContext, PersistenceController.populated.container.viewContext)
}
