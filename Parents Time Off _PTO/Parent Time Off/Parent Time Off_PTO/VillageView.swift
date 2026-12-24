//
//  VillageView.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import SwiftUI
import CloudKit
import CoreData

// MARK: - Village Tab

/// Village tab: the people who receive the parent's requests.
struct VillageView: View {
    @AppStorage(UserRole.storageKey) private var role: UserRole = .parent
    @Environment(\.isDemo) private var isDemo
    @Environment(\.managedObjectContext) private var context
    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "name", ascending: true)])
    private var members: FetchedResults<VillageMember>

    @State private var newName = ""

    private var canAdd: Bool {
        !newName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// How many people have accepted the parent's invitation.
    private func joinedCount(in share: CKShare) -> Int {
        share.participants.filter { $0.role != .owner && $0.acceptanceStatus == .accepted }.count
    }

    var body: some View {
        NavigationStack {
            List {
                inviteSection

                Section {
                    ForEach(members, id: \.objectID) { member in
                        MemberRow(member: member)
                    }
                    // Only the parent manages who is in the village.
                    .onDelete { offsets in
                        for index in offsets {
                            context.delete(members[index])
                        }
                    }
                    .deleteDisabled(role != .parent)

                    if role == .parent {
                        HStack {
                            TextField("Add person", text: $newName)
                                .onSubmit(addMember)
                            Button("Add", systemImage: "plus.circle.fill", action: addMember)
                                .labelStyle(.iconOnly)
                                .disabled(!canAdd)
                        }

                        // Add people straight from the phone's contacts.
                        ChooseFromContactsButton(onPick: addContacts)
                    }
                } footer: {
                    Text(role == .parent
                         ? "PTO requests you send go to everyone in your village."
                         : "These are the people in the village. The parent manages this list.")
                }
            }
            .brandTabBackground()
            .navigationTitle("Village")
        }
    }

    /// The parent invites people with the system share sheet, which sends an iCloud
    /// link and also shows who has joined.
    @ViewBuilder
    private var inviteSection: some View {
        let persistence = PersistenceController.shared
        if isDemo {
            // Sharing would act on the real village, so the demo only shows the row.
            if role == .parent {
                Section {
                    Label("Invite to Village", systemImage: "person.badge.plus")
                        .foregroundStyle(.secondary)
                } footer: {
                    Text("Invitations are turned off in the demo.")
                }
            }
        } else if role == .parent, persistence.canShare {
            let share = persistence.existingShare(for: Village.current(in: context))
            Section {
                ShareLink(
                    item: VillageInvite(existingShare: share),
                    preview: SharePreview("Join my village on Parents Time Off")
                ) {
                    Label(
                        share == nil ? "Invite to Village" : "Manage Invitations",
                        systemImage: "person.badge.plus"
                    )
                }
            } footer: {
                if let share {
                    Text("\(joinedCount(in: share)) joined. People you invite can see your requests, respond to them, give hours and message.")
                } else {
                    Text("Send an invitation so people can use the app on their own phone. They'll be able to see your requests, respond to them, give hours and message.")
                }
            }
        }
    }

    private func addMember() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        // Requests find people by name, so each name can only be in the village once.
        guard !name.isEmpty, !members.contains(where: { $0.name == name }) else { return }
        VillageMember.create(in: context, name: name)
        newName = ""
    }

    /// Adds the chosen contacts, skipping anyone already in the village.
    private func addContacts(_ contacts: [PickedContact]) {
        for contact in contacts where !members.contains(where: { $0.name == contact.name }) {
            let member = VillageMember.create(in: context, name: contact.name)
            member.imageData = contact.imageData
        }
    }
}

/// One person in the village list.
private struct MemberRow: View {
    @ObservedObject var member: VillageMember

    var body: some View {
        HStack {
            HStack(spacing: 12) {
                // Contact photo if there is one, otherwise a placeholder.
                ProfileAvatar(imageData: member.imageData, size: 32)
                    .accessibilityHidden(true)
                Text(member.name)
            }
            if !member.isActive {
                Spacer()
                Text("Deactivated")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(member.isActive ? .primary : .secondary)
    }
}

#Preview {
    VillageView()
        .brandScreen()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}

#Preview("Populated") {
    VillageView()
        .brandScreen()
        .environment(\.managedObjectContext, PersistenceController.populated.container.viewContext)
}
