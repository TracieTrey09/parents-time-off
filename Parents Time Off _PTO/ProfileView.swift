import SwiftUI
import CoreData
import PhotosUI

// MARK: - Profile Page

/// Profile tab: update your name, photo and user type, save the changes, or
/// deactivate your account.
struct ProfileView: View {
    @Environment(\.managedObjectContext) private var context

    // Who is using the app right now (the saved values).
    @AppStorage(UserRole.storageKey) private var role: UserRole = .parent
    @AppStorage(UserRole.memberNameKey) private var memberName = ""

    @Environment(\.isDemo) private var isDemo
    @AppStorage(NotificationManager.enabledKey) private var notificationsEnabled = true

    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "name", ascending: true)])
    private var village: FetchedResults<VillageMember>
    @FetchRequest(sortDescriptors: [])
    private var parentProfiles: FetchedResults<ParentProfile>
    @FetchRequest(sortDescriptors: [])
    private var requests: FetchedResults<CareRequest>
    private let dataChanges = DataChanges.shared

    // Edits are held here and only written when "Save Changes" is tapped.
    @State private var draftName = ""
    @State private var draftImageData: Data?
    @State private var draftRole: UserRole = .parent
    @State private var draftMemberName = ""

    @State private var photoItem: PhotosPickerItem?
    @AppStorage(OnboardingView.completedKey) private var hasCompletedOnboarding = false

    @State private var showGuide = false
    @State private var showPrivacyPolicy = false
    @State private var showDeleteConfirmation = false
    @State private var showDeactivateConfirmation = false
    @State private var showSignOutConfirmation = false
    /// The notifications setting waiting for a confirmation; nil when none is.
    @State private var pendingNotificationsChoice: Bool?
    /// What to tell the person once the notifications change has finished.
    @State private var notificationsResult: (title: String, message: String)?
    @State private var showSavedMessage = false
    @State private var errorMessage: String?
    @State private var isLeaving = false

    private var parentProfile: ParentProfile? { parentProfiles.first }

    /// The village person this user is, when they're a village member.
    private var currentMember: VillageMember? {
        village.first { $0.name == memberName }
    }

    /// Name and photo currently saved for the account being edited.
    private var savedFields: (name: String, image: Data?) {
        switch draftRole {
        case .parent:
            return (parentProfile?.name ?? "", parentProfile?.imageData)
        case .villageMember:
            let member = village.first { $0.name == draftMemberName }
            return (member?.name ?? "", member?.imageData)
        }
    }

    /// Village members have to pick who they are before a name can be edited.
    private var isNameEditable: Bool {
        draftRole == .parent || !draftMemberName.isEmpty
    }

    private var trimmedName: String {
        draftName.trimmingCharacters(in: .whitespaces)
    }

    private var hasChanges: Bool {
        draftRole != role
            || (draftRole == .villageMember && draftMemberName != memberName)
            || draftName != savedFields.name
            || draftImageData != savedFields.image
    }

    private var canSave: Bool {
        hasChanges && (!isNameEditable || !trimmedName.isEmpty)
    }

    /// Whether the saved account (not the draft) is active.
    private var isAccountActive: Bool {
        switch role {
        case .parent: parentProfile?.isActive ?? true
        case .villageMember: currentMember?.isActive ?? true
        }
    }

    /// A village member who hasn't picked who they are has no account to deactivate.
    private var canChangeActiveState: Bool {
        role == .parent || currentMember != nil
    }

    var body: some View {
        let _ = dataChanges.revision  // redraw when any data changes
        Form {
            photoSection
            detailsSection
            saveSection
            notificationsSection
            signInSection
            guideSection
            dataSection
            accountSection
        }
        .sheet(isPresented: $showGuide) {
            AppGuideView(role: role)
        }
        .sheet(isPresented: $showPrivacyPolicy) {
            PrivacyPolicyView()
        }
        // Alerts rather than confirmation dialogs, so Cancel is always shown.
        .alert(
            "Delete your data?",
            isPresented: $showDeleteConfirmation
        ) {
            Button("Delete My Data", role: .destructive, action: deleteMyData)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(role == .parent
                 ? "This deletes your whole village: its people, requests, messages, hours and calendar events. It can't be undone."
                 : "This removes you from the village, along with your responses, messages and the hours you gave. It can't be undone.")
        }
        .brandTabBackground()
        .navigationTitle("Profile")
        .onAppear(perform: loadDraft)
        .onChange(of: draftRole) { loadFields() }
        .onChange(of: draftMemberName) { loadFields() }
        .onChange(of: photoItem) { _, item in
            loadPhoto(from: item)
        }
        .alert(
            "Something Went Wrong",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        // An alert rather than a confirmation dialog, so Cancel is always shown.
        .alert(
            pendingNotificationsChoice == true ? "Turn on notifications?" : "Turn off notifications?",
            isPresented: Binding(
                get: { pendingNotificationsChoice != nil },
                set: { if !$0 { pendingNotificationsChoice = nil } }
            )
        ) {
            Button(pendingNotificationsChoice == true ? "Turn On" : "Turn Off") {
                applyNotificationsChoice()
            }
            Button("Cancel", role: .cancel) {
                pendingNotificationsChoice = nil
            }
        } message: {
            Text(pendingNotificationsChoice == true
                 ? "You'll hear about new PTO requests, responses and messages, plus reminders before accepted requests."
                 : "You won't hear about new PTO requests, responses, messages or reminders until you turn them back on.")
        }
        .alert(
            notificationsResult?.title ?? "",
            isPresented: Binding(
                get: { notificationsResult != nil },
                set: { if !$0 { notificationsResult = nil } }
            )
        ) {
            Button("OK") { notificationsResult = nil }
        } message: {
            Text(notificationsResult?.message ?? "")
        }
        .alert(
            "Sign out?",
            isPresented: $showSignOutConfirmation
        ) {
            Button("Sign Out", role: .destructive) { AuthSession.shared.signOut() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You'll need to sign in with Apple again. Your village, requests and hours stay saved in iCloud.")
        }
        .alert(
            "Deactivate your account?",
            isPresented: $showDeactivateConfirmation
        ) {
            Button("Deactivate Account", role: .destructive, action: deactivate)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(role == .parent
                 ? "You won't be able to send PTO requests until you reactivate."
                 : "You'll stop receiving PTO requests and your hours won't count until you reactivate.")
        }
    }

    // MARK: - Sections

    private var photoSection: some View {
        Section {
            VStack(spacing: 12) {
                ProfileAvatar(imageData: draftImageData, size: 112)

                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(
                        draftImageData == nil ? "Choose Photo" : "Change Photo",
                        systemImage: "photo"
                    )
                }

                if draftImageData != nil {
                    Button("Remove Photo", role: .destructive) {
                        draftImageData = nil
                        photoItem = nil
                    }
                    .buttonStyle(.borderless)
                    .font(.footnote)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var detailsSection: some View {
        Section("Details") {
            TextField("Name", text: $draftName)
                .disabled(!isNameEditable)

            // For testing only: switches between the parent and a village member on
            // one device. In the real app your role comes from the invitation, so
            // this isn't shown.
            #if DEBUG
            VStack(alignment: .leading, spacing: 8) {
                Text("User type (testing)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Picker("User type", selection: $draftRole) {
                    ForEach(UserRole.allCases) { role in
                        Text(role.label).tag(role)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            #endif

            // Village members say which person in the village they are.
            if draftRole == .villageMember {
                if village.isEmpty {
                    Text("The parent needs to add you in the Village tab first.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("I am", selection: $draftMemberName) {
                        Text("Choose…").tag("")
                        ForEach(village, id: \.objectID) { member in
                            Text(member.name).tag(member.name)
                        }
                    }
                }
            }
        }
    }

    private var saveSection: some View {
        Section {
            Button(action: save) {
                Text("Save Changes")
                    .fontWeight(.semibold)
                    // White on the plum button when there's something to save; dark
                    // when it's not available, so it's still easy to read.
                    .foregroundStyle(canSave ? Color.white : Color.primary)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canSave)

            if showSavedMessage {
                Label("Changes saved", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.brandTealText)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    /// Re-read the how-to guide for this user type, and the privacy policy.
    private var guideSection: some View {
        Section {
            Button("How the app works", systemImage: "questionmark.circle") {
                showGuide = true
            }

            Button("Privacy Policy", systemImage: "hand.raised") {
                showPrivacyPolicy = true
            }
        }
    }

    private var notificationsSection: some View {
        Section {
            // The switch only moves once the change is confirmed in the dialog.
            Toggle("Notifications", isOn: Binding(
                get: { notificationsEnabled },
                set: { pendingNotificationsChoice = $0 }
            ))
        } footer: {
            Text("Get notified about new PTO requests, responses and messages.")
        }
    }

    /// The Sign in with Apple login. The demo has no real account to sign out of.
    @ViewBuilder
    private var signInSection: some View {
        if !isDemo {
            Section {
                Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right") {
                    showSignOutConfirmation = true
                }
            } footer: {
                Text("You're signed in with Apple. Signing out doesn't delete your village or requests.")
            }
        }
    }

    private var accountSection: some View {
        Section {
            if isAccountActive {
                Button("Deactivate Account", role: .destructive) {
                    showDeactivateConfirmation = true
                }
                .disabled(!canChangeActiveState)
            } else {
                Label("Your account is deactivated.", systemImage: "pause.circle")
                    .foregroundStyle(.secondary)
                Button("Reactivate Account", action: reactivate)
            }
        }
    }

    /// Permanently deleting your data (unlike deactivating, which can be undone).
    private var dataSection: some View {
        Section {
            Button("Delete My Data", systemImage: "trash", role: .destructive) {
                showDeleteConfirmation = true
            }
            // Deleting acts on the real data and settings, so it's off in the demo.
            .disabled(isDemo || isLeaving || (!canChangeActiveState && !isInSharedVillage))
        } header: {
            Text("Delete Data")
        } footer: {
            Text(isDemo
                 ? "Deleting data is turned off in the demo."
                 : "Deleting your data is permanent. To pause your account instead, use Deactivate Account.")
        }
    }

    /// Whether this person has joined a village someone else shared.
    private var isInSharedVillage: Bool {
        VillageMembership.shared.sharedVillageExists(in: context)
    }

    // MARK: - Loading

    /// Starts the draft from what's currently saved.
    private func loadDraft() {
        draftRole = role
        draftMemberName = memberName
        loadFields()
    }

    /// Fills the name and photo for whichever account the draft points at.
    private func loadFields() {
        draftName = savedFields.name
        draftImageData = savedFields.image
    }

    private func loadPhoto(from item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard
                let data = try? await item.loadTransferable(type: Data.self),
                let thumbnail = ProfileImage.thumbnailData(from: data)
            else { return }
            draftImageData = thumbnail
        }
    }

    // MARK: - Actions

    private func save() {
        switch draftRole {
        case .parent:
            let profile = parentProfile ?? insertParentProfile()
            profile.name = trimmedName
            profile.imageData = draftImageData

        case .villageMember:
            // No one picked yet: just switch the user type.
            guard let member = village.first(where: { $0.name == draftMemberName }) else {
                memberName = ""
                break
            }

            // Requests find people by name, so two people can't share one.
            if trimmedName != member.name,
               village.contains(where: { $0.name == trimmedName && $0 !== member }) {
                errorMessage = "Someone in the village is already named \"\(trimmedName)\"."
                return
            }

            // Keep this person's responses on existing requests in step with the new name.
            if trimmedName != member.name {
                for request in requests {
                    for response in request.responses where response.memberName == member.name {
                        response.memberName = trimmedName
                    }
                }
                member.name = trimmedName
            }
            member.imageData = draftImageData
            memberName = member.name
            draftMemberName = member.name
        }

        role = draftRole
        confirmSaved()
    }

    /// Permanently removes this person's data, then returns to the first-time setup.
    private func deleteMyData() {
        guard !isDemo else { return }
        switch role {
        case .parent:
            // The parent owns the village, so deleting their data deletes all of it.
            deleteEverythingOwnedByParent()
            PersistenceController.shared.saveIfNeeded()
            finishDeletion()

        case .villageMember:
            if let member = currentMember {
                // Remove their responses and messages from every request.
                for request in requests {
                    for response in request.responses where response.memberName == member.name {
                        context.delete(response)
                    }
                    for message in request.messages
                    where message.senderRole == .villageMember && message.senderName == member.name {
                        context.delete(message)
                    }
                    request.touch()
                }
                context.delete(member)
            }
            PersistenceController.shared.saveIfNeeded()

            // Someone who joined by invitation also leaves the shared village.
            guard isInSharedVillage else {
                finishDeletion()
                return
            }
            isLeaving = true
            Task {
                do {
                    try await PersistenceController.shared.leaveSharedVillage()
                    finishDeletion()
                } catch {
                    errorMessage = "Your data was removed, but leaving the village didn't finish. Check your connection and choose Delete My Data again."
                }
                isLeaving = false
            }
        }
    }

    /// Deletes every record in the parent's own store, not only what hangs off the
    /// village, so nothing (such as a person left over from older data) survives.
    private func deleteEverythingOwnedByParent() {
        let stores = context.privateStore.map { [$0] }
        let entityNames = context.persistentStoreCoordinator?.managedObjectModel.entitiesByName.keys ?? [String: NSEntityDescription]().keys
        for name in entityNames {
            let fetch = NSFetchRequest<NSManagedObject>(entityName: name)
            fetch.affectedStores = stores
            for object in (try? context.fetch(fetch)) ?? [] {
                context.delete(object)
            }
        }
    }

    /// Back to the start, as if the app were newly installed.
    private func finishDeletion() {
        VillageMembership.shared.resetToNewPerson()
        role = .parent
        memberName = ""
        hasCompletedOnboarding = false
    }

    /// Applies the confirmed notifications choice, then says how it went.
    private func applyNotificationsChoice() {
        guard let choice = pendingNotificationsChoice else { return }
        pendingNotificationsChoice = nil
        notificationsEnabled = choice

        guard choice else {
            notificationsResult = (
                "Notifications Off",
                "You won't be notified about PTO requests, responses, messages or reminders."
            )
            return
        }
        // Turning on asks iOS for permission the first time. If it was refused,
        // say so instead of claiming they're on.
        Task {
            let allowed = await NotificationManager.shared.requestAuthorization()
            notificationsResult = allowed
                ? (
                    "Notifications On",
                    "You'll be notified about new PTO requests, responses and messages, plus reminders before accepted requests."
                )
                : (
                    "Notifications Are Blocked",
                    "iOS isn't allowing notifications for this app. To get them, open Settings, tap Notifications, and switch on Allow Notifications."
                )
        }
    }

    private func deactivate() {
        setActive(false)
    }

    private func reactivate() {
        setActive(true)
    }

    private func setActive(_ isActive: Bool) {
        switch role {
        case .parent:
            (parentProfile ?? insertParentProfile()).isActive = isActive
        case .villageMember:
            currentMember?.isActive = isActive
        }
    }

    private func insertParentProfile() -> ParentProfile {
        ParentProfile.create(in: context)
    }

    /// Shows "Changes saved" for a couple of seconds.
    private func confirmSaved() {
        showSavedMessage = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            showSavedMessage = false
        }
    }
}

#Preview {
    NavigationStack {
        ProfileView()
            .brandScreen()
    }
    .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
