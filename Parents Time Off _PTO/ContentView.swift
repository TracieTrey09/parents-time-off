import SwiftUI
import CoreData
import Playgrounds

/// The app's main screen. First launch shows onboarding; after that it's a
/// five-tab bar, each tab showing an SF Symbol with its label underneath.
/// Home (the shared calendar) is the first tab.
struct ContentView: View {
    @AppStorage(OnboardingView.completedKey) private var hasCompletedOnboarding = false
    @AppStorage(UserRole.storageKey) private var role: UserRole = .parent
    @AppStorage(UserRole.memberNameKey) private var memberName = ""

    @FetchRequest(sortDescriptors: []) private var requests: FetchedResults<CareRequest>
    @FetchRequest(sortDescriptors: []) private var parentProfiles: FetchedResults<ParentProfile>
    @Environment(\.managedObjectContext) private var context
    /// The splash shows for a moment when the app opens.
    @State private var showSplash = true
    private let dataChanges = DataChanges.shared
    private let membership = VillageMembership.shared

    var body: some View {
        let _ = dataChanges.revision  // redraw when any data changes
        Group {
            if hasCompletedOnboarding {
                mainTabs
            } else {
                OnboardingView()
            }
        }
        // The logo's plum is the accent color for buttons, links and selection.
        .tint(Color.brandAccent)
        .overlay {
            if showSplash {
                SplashView()
                    .transition(.opacity)
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation(.easeOut(duration: 0.4)) { showSplash = false }
        }
        // Notice if the parent removed this person from the village.
        .onAppear { membership.checkStillMember(in: context) }
        .onChange(of: dataChanges.revision) { membership.checkStillMember(in: context) }
        // Tell the person about joining problems, or ask before joining.
        .alert(
            membership.notice?.title ?? "",
            isPresented: Binding(
                get: { membership.notice != nil },
                set: { if !$0 { membership.notice = nil } }
            ),
            presenting: membership.notice
        ) { notice in
            if let metadata = notice.joinMetadata {
                Button("Join Village") { membership.join(metadata) }
                Button("Cancel", role: .cancel) {}
            } else {
                Button("OK") {}
            }
        } message: { notice in
            Text(notice.message)
        }
    }

    /// The name this person's messages are sent under.
    private var senderName: String {
        switch role {
        case .parent:
            let name = parentProfiles.first?.name ?? ""
            return name.isEmpty ? "Parent" : name
        case .villageMember:
            return memberName
        }
    }

    /// New messages across the requests this person is part of, for the badge on
    /// the Requests tab.
    private var unreadMessageCount: Int {
        let mine = requests.filter { request in
            switch role {
            case .parent: true
            case .villageMember: request.responses.contains { $0.memberName == memberName }
            }
        }
        return mine.reduce(0) {
            $0 + MessageReadTracker.shared.unreadCount(in: $1, as: senderName, role: role)
        }
    }

    private var mainTabs: some View {
        TabView {
            Tab("Home", systemImage: "house") {
                HomeView().brandScreen()
            }

            Tab("Requests", systemImage: "clock.badge.checkmark") {
                RequestsView().brandScreen()
            }
            .badge(unreadMessageCount)

            Tab("Balance", systemImage: "circle.hexagonpath") {
                BalanceView().brandScreen()
            }

            Tab("Village", systemImage: "figure.2.circle") {
                VillageView().brandScreen()
            }

            Tab("Profile", systemImage: "person.crop.circle") {
                NavigationStack {
                    ProfileView().brandScreen()
                }
            }
        }
        // The tab icons use the logo's orange.
        .tint(Color.brandOrange)
    }
}

#Preview {
    ContentView()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}

#Playground {
    _ = 1 + 2
}
