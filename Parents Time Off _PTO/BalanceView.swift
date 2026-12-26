import SwiftUI
import CoreData

// MARK: - Balance Tab

/// Balance tab: hours the village has given the parent, and how many are left
/// after accepted requests.
struct BalanceView: View {
    @AppStorage(UserRole.storageKey) private var role: UserRole = .parent
    @AppStorage(UserRole.memberNameKey) private var memberName = ""
    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "name", ascending: true)])
    private var village: FetchedResults<VillageMember>
    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "startDate", ascending: true)])
    private var requests: FetchedResults<CareRequest>
    // Totals are worked out from several objects, so refresh when any change.
    private let dataChanges = DataChanges.shared

    /// The village member using the app, when they've picked who they are.
    private var me: VillageMember? {
        village.first { $0.name == memberName }
    }

    /// Whose hours are shown: the whole village for the parent, and only their own
    /// hours for a village member.
    private var visibleMembers: [VillageMember] {
        switch role {
        case .parent: Array(village)
        case .villageMember: me.map { [$0] } ?? []
        }
    }

    /// Hours left across the people shown.
    private var totalAvailable: Double {
        // Deactivated members' hours don't count.
        visibleMembers
            .filter(\.isActive)
            .reduce(0) { $0 + max(0, $1.availableHours(in: requests)) }
    }

    /// Requests that used up hours: any accepted request for the parent, and only
    /// the ones this member accepted for a village member.
    private var acceptedRequests: [CareRequest] {
        requests.filter { request in
            let acceptedBy = request.acceptedNames
            switch role {
            case .parent: return !acceptedBy.isEmpty
            case .villageMember: return acceptedBy.contains(memberName)
            }
        }
    }

    var body: some View {
        let _ = dataChanges.revision  // redraw when any data changes
        NavigationStack {
            List {
                totalSection
                villageSection
                usedSection
            }
            .brandTabBackground()
            .navigationTitle("Balance")
        }
    }

    // MARK: - Sections

    private var totalSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(role == .villageMember ? "Your hours available" : "Hours available")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(totalAvailable.hoursText)
                    .font(.largeTitle.bold())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var villageSection: some View {
        Section {
            if role == .villageMember && me == nil {
                Label("Choose who you are in the Profile tab to see your hours.", systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if village.isEmpty {
                Label("Add people in the Village tab to receive hours.", systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(visibleMembers, id: \.objectID) { member in
                    MemberBalanceRow(
                        member: member,
                        hoursUsed: member.hoursUsed(in: requests),
                        // Village members assign hours from their own row only.
                        canEdit: role == .villageMember && member.name == memberName
                            && member.isActive
                    )
                }
            }
        } header: {
            Text(role == .villageMember ? "Hours you give" : "From your village")
        } footer: {
            Text(role == .villageMember
                 ? "Use the stepper on your row to assign PTO hours to the parent, up to \(MemberBalanceRow.maxHoursGiven.hoursText)."
                 : "Village members assign PTO hours here. Hours are used up when a member accepts a request.")
        }
    }

    @ViewBuilder
    private var usedSection: some View {
        if !acceptedRequests.isEmpty {
            Section("Used") {
                ForEach(acceptedRequests, id: \.objectID) { request in
                    UsedRequestRow(request: request)
                }
            }
        }
    }
}

// MARK: - Used Row

/// A request that used up hours, and who they came from.
private struct UsedRequestRow: View {
    @ObservedObject var request: CareRequest

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(request.name)
                Text("From \(request.acceptedNames.formatted(.list(type: .and)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("−\(request.durationHours.hoursText)")
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Member Row

/// One person's hours: what's left, what they gave, and a stepper to change it.
private struct MemberBalanceRow: View {
    @ObservedObject var member: VillageMember
    let hoursUsed: Double
    /// Only the village member whose row this is can change the hours.
    let canEdit: Bool

    /// The most hours one village member can give.
    static let maxHoursGiven = 100.0

    private var available: Double {
        member.hoursGiven - hoursUsed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(member.name)
                    .font(.headline)
                Spacer()
                Text("\(available.hoursText) available")
                    .foregroundStyle(available > 0 ? Color.primary : Color.secondary)
            }

            Text("\(member.hoursGiven.hoursText) given · \(hoursUsed.hoursText) used")
                .font(.caption)
                .foregroundStyle(.secondary)

            // Assign PTO hours. Can't go below what's already been used on
            // accepted requests, or above the cap. Someone already over the cap
            // keeps what they gave but can't add more.
            if canEdit {
                Stepper(
                    "Hours given by \(member.name)",
                    value: $member.hoursGiven,
                    in: min(member.hoursGiven, hoursUsed)...max(Self.maxHoursGiven, member.hoursGiven),
                    step: 0.5
                )
                .labelsHidden()
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    BalanceView()
        .brandScreen()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}

#Preview("Populated") {
    BalanceView()
        .brandScreen()
        .environment(\.managedObjectContext, PersistenceController.populated.container.viewContext)
}
