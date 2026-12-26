import SwiftUI
import CoreData
import PhotosUI

// MARK: - How-to Content

/// One screen of the "how the app works" guide.
struct GuidePage: Identifiable {
    let id = UUID()
    let systemImage: String
    let title: String
    let text: String
}

/// The guide shown during onboarding and from the Profile tab. It's different
/// for parents and village members.
enum AppGuide {
    static func pages(for role: UserRole) -> [GuidePage] {
        switch role {
        case .parent:
            [
                GuidePage(
                    systemImage: "figure.2.circle",
                    title: "Your village gets your requests",
                    text: "Invite the people you trust from the Village tab at any time. Every PTO request you send goes to everyone in your village, and they answer on their own phone."
                ),
                GuidePage(
                    systemImage: "clock.badge.checkmark",
                    title: "Send PTO requests",
                    text: "In the Requests tab, name what you need, add notes, and choose a start and end time. Tap Send, then track every request you've sent, whether it's pending, accepted or declined."
                ),
                GuidePage(
                    systemImage: "circle.hexagonpath",
                    title: "Use your hours",
                    text: "Village members give you PTO hours. The Balance tab shows how many are left. When someone accepts a request, its hours come out of the balance they gave."
                ),
                GuidePage(
                    systemImage: "calendar",
                    title: "Stay on schedule",
                    text: "Accepted requests appear on your Home calendar, and you'll get reminders 3 days before, the day before and the day of. Use the message button on a request to ask a question."
                )
            ]
        case .villageMember:
            [
                GuidePage(
                    systemImage: "clock.badge.checkmark",
                    title: "Review PTO requests",
                    text: "When the parent sends a PTO request, it shows up in your Requests tab. Read the details, then tap the check to accept it or the X to decline."
                ),
                GuidePage(
                    systemImage: "circle.hexagonpath",
                    title: "Give PTO hours",
                    text: "In the Balance tab, use the stepper on your row to give the parent hours, like time off. Accepting a request uses up your hours, and you can only accept if you have enough left."
                ),
                GuidePage(
                    systemImage: "person.crop.circle.badge.checkmark",
                    title: "One person per request",
                    text: "Only one person can accept each request. Once someone has accepted, it's covered and the others don't need to do anything."
                ),
                GuidePage(
                    systemImage: "calendar",
                    title: "Ask questions and stay on schedule",
                    text: "Use the message button on a request to ask a question. Requests you accept appear on your Home calendar, with reminders 3 days before, the day before and the day of."
                )
            ]
        }
    }
}

/// The guide as a scrolling list, for re-reading from the Profile tab.
struct AppGuideView: View {
    /// Icon column width, growing with the text size.
    @ScaledMetric private var iconWidth = 36.0
    @Environment(\.dismiss) private var dismiss
    let role: UserRole

    var body: some View {
        NavigationStack {
            List(AppGuide.pages(for: role)) { page in
                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: page.systemImage)
                        .font(.title)
                        .foregroundStyle(.tint)
                        .frame(width: iconWidth)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(page.title)
                            .font(.headline)
                        Text(page.text)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
            .brandTabBackground()
            .navigationTitle("How the app works")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Onboarding

/// First-launch setup. Walks the user through choosing Parent or Village Member,
/// setting up their profile, and how to use the app for that user type.
struct OnboardingView: View {
    // Sizes that grow with the text size.
    @ScaledMetric private var logoSize = 140.0
    @ScaledMetric private var roleIconWidth = 48.0
    @ScaledMetric private var stepIconSize = 72.0
    /// `@AppStorage` key; once true, the app opens straight to the tabs.
    static let completedKey = "hasCompletedOnboarding"
    /// `@AppStorage` key set when someone joins a village by tapping an invitation.
    /// They skip choosing a user type, since they're a village member.
    static let joinedKey = "joinedViaInvite"

    @Environment(\.managedObjectContext) private var context
    @AppStorage(UserRole.storageKey) private var role: UserRole = .parent
    @AppStorage(UserRole.memberNameKey) private var memberName = ""
    @AppStorage(NotificationManager.enabledKey) private var notificationsEnabled = true
    @AppStorage(OnboardingView.completedKey) private var hasCompleted = false
    @AppStorage(OnboardingView.joinedKey) private var joinedViaInvite = false

    @FetchRequest(sortDescriptors: [])
    private var parentProfiles: FetchedResults<ParentProfile>
    @FetchRequest(sortDescriptors: [])
    private var village: FetchedResults<VillageMember>
    @FetchRequest(sortDescriptors: [])
    private var villages: FetchedResults<Village>

    /// The screens, in order. The list depends on the chosen user type.
    private enum Step: Hashable {
        case welcome
        case userType
        case profile
        case village          // parents only
        case guide(Int)
        case notifications
    }

    @State private var stepIndex = 0
    @State private var selectedRole: UserRole?
    @State private var name = ""
    @State private var imageData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var villageNames: [String] = []
    @State private var newVillageName = ""
    /// Photos for village people picked from contacts, by name.
    @State private var villagePhotos: [String: Data] = [:]
    /// Set when the system refused notification permission, so the last step can
    /// explain how to turn them on in Settings.
    @State private var notificationsDenied = false
    @Environment(\.openURL) private var openURL
    private let demo = DemoSession.shared

    /// People who joined by invitation are village members.
    private var chosenRole: UserRole { joinedViaInvite ? .villageMember : (selectedRole ?? .parent) }

    /// For someone joining by invitation: the shared village has arrived from
    /// iCloud, so their name can be added to it.
    private var sharedVillageReady: Bool {
        villages.contains { $0.isSharedWithMe }
    }
    private var guidePages: [GuidePage] { AppGuide.pages(for: chosenRole) }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    /// The name from a profile that already synced from iCloud (a reinstall or a
    /// new device). Only for parents: a member's store can hold the parent's profile.
    private var savedName: String {
        guard chosenRole == .parent else { return "" }
        return (parentProfiles.first?.name ?? "").trimmingCharacters(in: .whitespaces)
    }

    /// Pre-fills the name field, without overwriting anything already typed.
    private func prefillName() {
        guard trimmedName.isEmpty else { return }
        if !savedName.isEmpty {
            name = savedName
        } else if chosenRole == .parent {
            // Otherwise the name Apple shared when they signed in.
            name = AuthSession.shared.name
        }
    }

    private var steps: [Step] {
        var steps: [Step] = joinedViaInvite ? [.welcome, .profile] : [.welcome, .userType, .profile]
        if chosenRole == .parent {
            steps.append(.village)
        }
        steps += guidePages.indices.map { Step.guide($0) }
        steps.append(.notifications)
        return steps
    }

    private var step: Step {
        steps[min(stepIndex, steps.count - 1)]
    }

    private var canContinue: Bool {
        switch step {
        case .userType: selectedRole != nil
        case .profile: !trimmedName.isEmpty && (!joinedViaInvite || sharedVillageReady)
        default: true
        }
    }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ember)
                .ignoresSafeArea()
            .accessibilityHidden(true)

            VStack(spacing: 0) {
                ScrollView {
                    content
                        .padding(.horizontal, 24)
                        .padding(.top, 40)
                        .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)

                controls
            }
        }
        .onChange(of: photoItem) { _, item in
            loadPhoto(from: item)
        }
    }

    // MARK: - Steps

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome: welcomeStep
        case .userType: userTypeStep
        case .profile: profileStep
        case .village: villageStep
        case .guide(let index): guideStep(guidePages[index], number: index + 1)
        case .notifications: notificationsStep
        }
    }

    private var welcomeStep: some View {
        VStack(spacing: 20) {
            Image("AppLogo")
                .resizable()
                .scaledToFit()
                .frame(width: logoSize, height: logoSize)
                .clipShape(.rect(cornerRadius: 32))
                .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                .accessibilityLabel("App logo")

            title(joinedViaInvite ? "You're invited" : "Welcome")

            subtitle(joinedViaInvite
                     ? "You've been invited to join a village. Let's get you set up."
                     : "Let's get you set up. It only takes a minute.")
        }
    }

    private var userTypeStep: some View {
        VStack(spacing: 20) {
            title("How will you use the app?")
            subtitle("Pick the one that fits you. We'll tailor the setup and show you how it works.")

            roleCard(
                .parent,
                systemImage: "figure.and.child.holdinghands",
                summary: "I send PTO requests to my village and track my hours."
            )
            roleCard(
                .villageMember,
                systemImage: "person.2.circle",
                summary: "I accept or decline PTO requests and give the parent hours."
            )
        }
    }

    private func roleCard(_ role: UserRole, systemImage: String, summary: String) -> some View {
        let isSelected = selectedRole == role
        return Button {
            selectedRole = role
        } label: {
            HStack(spacing: 16) {
                Image(systemName: systemImage)
                    .font(.largeTitle)
                    .frame(width: roleIconWidth)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(role.label)
                        .font(.headline)
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? Color.brandAccent : Color.secondary)
                    .accessibilityHidden(true)
            }
            .padding()
            .background(.regularMaterial, in: .rect(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .stroke(isSelected ? Color.white : Color.clear, lineWidth: 3)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var profileStep: some View {
        VStack(spacing: 20) {
            title("Set up your profile")
            subtitle(chosenRole == .parent
                     ? "This is how your village will see you."
                     : "This is how the parent and village will see you.")

            ProfileAvatar(imageData: imageData, size: 112)
                .background(.white, in: .circle)

            PhotosPicker(selection: $photoItem, matching: .images) {
                Label(
                    imageData == nil ? "Choose Photo" : "Change Photo",
                    systemImage: "photo"
                )
                .foregroundStyle(.white)
            }

            TextField("Your name", text: $name)
                .textContentType(.name)
                .padding()
                .background(.regularMaterial, in: .rect(cornerRadius: 14))

            // The village comes down from iCloud after accepting; wait for it.
            if joinedViaInvite && !sharedVillageReady {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(.white)
                    Text("Joining the village…")
                        .foregroundStyle(.white.opacity(0.9))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .onAppear(perform: prefillName)
        // The profile can arrive from iCloud after this step appears.
        .onChange(of: savedName) { prefillName() }
    }

    private var villageStep: some View {
        VStack(spacing: 20) {
            title("Invite your village")
            subtitle("Send an invitation to the people you trust. When they join, they can see your requests, respond to them, give hours and message you.")

            inviteButton

            // Invitations are the main way in; adding a name here is for people
            // who aren't on the app yet.
            Text("Or add people by name")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(villageNames, id: \.self) { villageName in
                    HStack {
                        Label(villageName, systemImage: "person.circle")
                        Spacer()
                        Button("Remove \(villageName)", systemImage: "minus.circle.fill") {
                            villageNames.removeAll { $0 == villageName }
                        }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                    }
                    .padding()
                    Divider()
                }

                HStack {
                    TextField("Type a name", text: $newVillageName)
                        .onSubmit(addVillageName)
                    // Only shown once there's a name to add, so it isn't mistaken
                    // for a way to pick people (that's Choose from Contacts).
                    if !newVillageName.trimmingCharacters(in: .whitespaces).isEmpty {
                        Button("Add", systemImage: "plus.circle.fill", action: addVillageName)
                            .labelStyle(.iconOnly)
                    }
                }
                .padding()
            }
            .background(.regularMaterial, in: .rect(cornerRadius: 14))

            // Add people straight from the phone's contacts.
            ChooseFromContactsButton(onPick: addContacts)
                .foregroundStyle(.white)

            Text("You can skip this and invite people later in the Village tab.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
        }
    }

    /// Opens the share sheet so the parent can send an invitation link. Needs iCloud.
    @ViewBuilder
    private var inviteButton: some View {
        let persistence = PersistenceController.shared
        if persistence.canShare {
            VillageInviteButton(
                existingShare: persistence.existingShare(for: Village.current(in: context))
            ) {
                Label("Send an Invitation", systemImage: "person.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.white)
            .foregroundStyle(Color.brandOnWhite)
        } else {
            Text("Sign in to iCloud in Settings to invite people. You can still add them by name below.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
                .multilineTextAlignment(.center)
        }
    }

    private func guideStep(_ page: GuidePage, number: Int) -> some View {
        VStack(spacing: 20) {
            Image(systemName: page.systemImage)
                .font(.system(size: stepIconSize))
                .foregroundStyle(.white)
                .accessibilityHidden(true)

            title(page.title)
            subtitle(page.text)
        }
    }

    private var notificationsStep: some View {
        VStack(spacing: 20) {
            Image(systemName: "bell.badge")
                .font(.system(size: stepIconSize))
                .foregroundStyle(.white)
                .accessibilityHidden(true)

            title("Stay in the loop")
            subtitle("Turn on notifications to hear about new PTO requests, responses and messages, plus reminders before accepted requests. You can change this later in your profile.")

            if notificationsDenied {
                Label(
                    "Notifications are turned off for this app. To turn them on, open Settings, tap Notifications, and switch on Allow Notifications.",
                    systemImage: "exclamationmark.circle"
                )
                .font(.callout)
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
                .padding()
                .background(.white.opacity(0.2), in: .rect(cornerRadius: 14))
            }
        }
    }

    // MARK: - Shared text styles

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.largeTitle.bold())
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }

    private func subtitle(_ text: String) -> some View {
        Text(text)
            .font(.title3)
            .foregroundStyle(.white.opacity(0.9))
            .multilineTextAlignment(.center)
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(spacing: 16) {
            // Progress dots; the current step is the wide one.
            HStack(spacing: 6) {
                ForEach(steps.indices, id: \.self) { index in
                    Capsule()
                        .fill(.white.opacity(index == stepIndex ? 1 : 0.4))
                        .frame(width: index == stepIndex ? 24 : 8, height: 8)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(stepIndex + 1) of \(steps.count)")

            if step == .notifications {
                VStack(spacing: 12) {
                    // After a refusal the system won't ask again, so send them to Settings.
                    Button(action: notificationsDenied ? openSettings : turnOnNotifications) {
                        Text(notificationsDenied ? "Open Settings" : "Turn On Notifications")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
                    .foregroundStyle(Color.brandOnWhite)

                    Button(action: maybeLater) {
                        Text(notificationsDenied ? "Continue Without Notifications" : "Maybe Later")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                }
            } else {
                HStack(spacing: 12) {
                    if stepIndex > 0 {
                        Button(action: goBack) {
                            Text("Back")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.white)
                    }

                    Button(action: goNext) {
                        Text("Continue")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    // A clearly visible, dimmed look when it isn't available yet.
                    .tint(canContinue ? .white : .white.opacity(0.3))
                    .foregroundStyle(canContinue ? Color.brandOnWhite : Color.white)
                    .disabled(!canContinue)
                }
            }

            // Lets someone try both sides of the app without inviting anyone.
            if step == .welcome && !joinedViaInvite {
                Button(action: demo.start) {
                    Text("Try a Demo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.white)
                .accessibilityHint("Explore the app with sample data. Nothing is saved.")
            }
        }
        .controlSize(.large)
        .padding(24)
    }

    // MARK: - Actions

    private func goNext() {
        withAnimation {
            stepIndex = min(stepIndex + 1, steps.count - 1)
        }
    }

    private func goBack() {
        withAnimation {
            stepIndex = max(stepIndex - 1, 0)
        }
    }

    private func addVillageName() {
        let villageName = newVillageName.trimmingCharacters(in: .whitespaces)
        guard !villageName.isEmpty, !villageNames.contains(villageName) else { return }
        villageNames.append(villageName)
        newVillageName = ""
    }

    /// Adds the chosen contacts to the village list, skipping anyone already there.
    private func addContacts(_ contacts: [PickedContact]) {
        for contact in contacts where !villageNames.contains(contact.name) {
            villageNames.append(contact.name)
            villagePhotos[contact.name] = contact.imageData
        }
    }

    private func loadPhoto(from item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard
                let data = try? await item.loadTransferable(type: Data.self),
                let thumbnail = ProfileImage.thumbnailData(from: data)
            else { return }
            imageData = thumbnail
        }
    }

    private func turnOnNotifications() {
        notificationsEnabled = true
        Task {
            if await NotificationManager.shared.requestAuthorization() {
                finish()
            } else {
                // Denied now or earlier. Stay here and explain how to fix it.
                notificationsEnabled = false
                notificationsDenied = true
            }
        }
    }

    private func openSettings() {
        #if canImport(UIKit)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
        #endif
    }

    private func maybeLater() {
        notificationsEnabled = false
        finish()
    }

    /// Saves the profile and opens the app.
    private func finish() {
        switch chosenRole {
        case .parent:
            let profile = parentProfiles.first ?? insertParentProfile()
            profile.name = trimmedName
            profile.imageData = imageData
            profile.isActive = true

            // The village people they added; skip anyone who's already there.
            for villageName in villageNames where !village.contains(where: { $0.name == villageName }) {
                let member = VillageMember.create(in: context, name: villageName)
                member.imageData = villagePhotos[villageName]
            }
            memberName = ""

        case .villageMember:
            // Join the village, or link to the entry the parent already made.
            let member = village.first { $0.name == trimmedName } ?? insertVillageMember()
            member.imageData = imageData
            member.isActive = true
            memberName = trimmedName
        }

        role = chosenRole
        joinedViaInvite = false
        hasCompleted = true
    }

    private func insertParentProfile() -> ParentProfile {
        ParentProfile.create(in: context)
    }

    private func insertVillageMember() -> VillageMember {
        VillageMember.create(in: context, name: trimmedName)
    }
}

#Preview {
    OnboardingView()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
