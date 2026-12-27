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
    @State private var newEmail = ""
    @State private var newPhone = ""
    @State private var memberBeingEdited: VillageMember?
    @State private var skippedContacts: [String] = []
    @FocusState private var focusedField: Field?

    private enum Field {
        case name, email, phone
    }

    /// A person needs a name plus a valid email or phone number to join the village.
    private var canAdd: Bool {
        !newName.trimmingCharacters(in: .whitespaces).isEmpty
            && (ContactInfo.isValidEmail(newEmail) || ContactInfo.isValidPhone(newPhone))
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
                        if role == .parent {
                            // Tap to add or change how to reach this person.
                            Button {
                                memberBeingEdited = member
                            } label: {
                                MemberRow(member: member, showsContactPrompt: true)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens their contact info")
                        } else {
                            MemberRow(member: member, showsContactPrompt: false)
                        }
                    }
                    // Only the parent manages who is in the village.
                    .onDelete { offsets in
                        for index in offsets {
                            context.delete(members[index])
                        }
                    }
                    .deleteDisabled(role != .parent)

                    if role == .parent {
                        // Add people straight from the phone's contacts.
                        ChooseFromContactsButton(onPick: addContacts)

                        VStack(alignment: .leading) {
                            TextField("Enter name", text: $newName)
                                .focused($focusedField, equals: .name)
                            TextField("Enter email", text: $newEmail)
                                .textContentType(.emailAddress)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .focused($focusedField, equals: .email)
                            TextField("Enter phone", text: $newPhone)
                                .textContentType(.telephoneNumber)
                                .keyboardType(.phonePad)
                                .focused($focusedField, equals: .phone)
                            Text("Add an email or phone number so they can join your village.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Button("Add Person", systemImage: "plus.circle.fill", action: addMember)
                                .disabled(!canAdd)
                        }
                    }
                } footer: {
                    Text(role == .parent
                         ? "Here's everyone in your village. You can add or remove people at any time."
                         : "Here's everyone in your village. This list is managed by the parent.")
                }
            }
            .brandTabBackground()
            .navigationTitle("Village")
            .scrollDismissesKeyboard(.interactively)
            // The phone pad has no Return key, so give it a way to close.
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                }
            }
            .sheet(item: $memberBeingEdited) { member in
                MemberContactEditor(member: member)
            }
            .alert(
                "Couldn't add everyone",
                isPresented: Binding(
                    get: { !skippedContacts.isEmpty },
                    set: { if !$0 { skippedContacts = [] } }
                )
            ) {
                Button("OK") { skippedContacts = [] }
            } message: {
                Text("\(skippedContacts.formatted(.list(type: .and))) have no email or phone number in Contacts. Add one and try again.")
            }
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
                VillageInviteButton(existingShare: share) {
                    Label(
                        share == nil ? "Invite to Village" : "Manage Invitations",
                        systemImage: "person.badge.plus"
                    )
                }
            } footer: {
                if let share {
                    Text("\(joinedCount(in: share)) joined. People you invite can see your requests, respond to them, give hours and message.")
                } else {
                    Text("Invite your village to join on their phones so they can view your requests and allocate your PTO hours.")
                }
            }
        }
    }

    private func addMember() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        // Requests find people by name, so each name can only be in the village once.
        guard canAdd, !members.contains(where: { $0.name == name }) else { return }
        VillageMember.create(
            in: context,
            name: name,
            email: newEmail.trimmingCharacters(in: .whitespaces),
            phone: newPhone.trimmingCharacters(in: .whitespaces)
        )
        newName = ""
        newEmail = ""
        newPhone = ""
        focusedField = nil
    }

    /// Adds the chosen contacts, skipping anyone already in the village. Contacts
    /// with no email or phone number can't be invited, so they're skipped too.
    private func addContacts(_ contacts: [PickedContact]) {
        var skipped: [String] = []
        for contact in contacts where !members.contains(where: { $0.name == contact.name }) {
            guard ContactInfo.isValidEmail(contact.email) || ContactInfo.isValidPhone(contact.phone) else {
                skipped.append(contact.name)
                continue
            }
            let member = VillageMember.create(
                in: context,
                name: contact.name,
                email: contact.email,
                phone: contact.phone
            )
            member.imageData = contact.imageData
        }
        skippedContacts = skipped
        focusedField = nil
    }
}

/// One person in the village list.
private struct MemberRow: View {
    @ObservedObject var member: VillageMember
    /// The parent is nudged to add contact info for people who don't have any yet.
    let showsContactPrompt: Bool

    var body: some View {
        HStack {
            HStack(spacing: 12) {
                // Contact photo if there is one, otherwise a placeholder.
                ProfileAvatar(imageData: member.imageData, size: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading) {
                    Text(member.name)
                    if showsContactPrompt && !member.hasContactInfo {
                        Label("Add contact info", systemImage: "exclamationmark.circle")
                            .font(.caption)
                            .foregroundStyle(Color.brandOrangeText)
                    }
                }
            }
            Spacer()
            if !member.isActive {
                Text("Deactivated")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(.rect)
        .foregroundStyle(member.isActive ? .primary : .secondary)
    }
}

/// Sheet for adding or changing the email and phone number of someone in the village.
private struct MemberContactEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var member: VillageMember

    @State private var email: String
    @State private var phone: String

    init(member: VillageMember) {
        self.member = member
        _email = State(initialValue: member.email)
        _phone = State(initialValue: member.phone)
    }

    private var canSave: Bool {
        ContactInfo.isValidEmail(email) || ContactInfo.isValidPhone(phone)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Email", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Phone", text: $phone)
                        .textContentType(.telephoneNumber)
                        .keyboardType(.phonePad)
                } footer: {
                    Text("An email or phone number is needed so \(member.name) can join your village.")
                }
            }
            .brandListBackground()
            .navigationTitle(member.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        member.email = email.trimmingCharacters(in: .whitespaces)
                        member.phone = phone.trimmingCharacters(in: .whitespaces)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
        }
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
