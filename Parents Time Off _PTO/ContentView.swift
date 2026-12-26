import SwiftUI
import CoreData
import Playgrounds
#if canImport(UIKit)
import UIKit
#endif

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
    @State private var selectedTab: AppTab = .home
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isDemo) private var isDemo
    private let dataChanges = DataChanges.shared
    private let membership = VillageMembership.shared
    private let auth = AuthSession.shared

    var body: some View {
        let _ = dataChanges.revision  // redraw when any data changes
        Group {
            if !isDemo && auth.state == .signedOut {
                // The demo has its own sample account, so it never asks to sign in.
                AuthView()
            } else if hasCompletedOnboarding {
                mainTabs
            } else {
                OnboardingView()
            }
        }
        // The logo's plum is the accent color for buttons, links and selection.
        .tint(Color.brandAccent)
        .overlay {
            if showSplash && !isDemo {
                SplashView()
                    .transition(.opacity)
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation(.easeOut(duration: 0.4)) { showSplash = false }
        }
        // Check with Apple that the saved sign-in is still good.
        .task {
            guard !isDemo else { return }
            await auth.refresh()
        }
        // Notice if the parent removed this person from the village.
        // (The demo has no real village to be removed from.)
        .onAppear { checkMembership() }
        .onChange(of: dataChanges.revision) { checkMembership() }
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

    private func checkMembership() {
        guard !isDemo else { return }
        membership.checkStillMember(in: context)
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

    private enum AppTab: Hashable {
        case home, requests, balance, village, profile
    }

    private var mainTabs: some View {
        // The tabItem / tag form (rather than Tab) so it also works before iOS 18.
        TabView(selection: $selectedTab) {
            HomeView().brandScreen()
                .tabItem { tabLabel("Home", systemImage: "house", tab: .home) }
                .tag(AppTab.home)

            RequestsView().brandScreen()
                .tabItem { tabLabel("Requests", systemImage: "clock.badge.checkmark", tab: .requests) }
                .badge(unreadMessageCount)
                .tag(AppTab.requests)

            BalanceView().brandScreen()
                .tabItem { tabLabel("Balance", systemImage: "circle.hexagonpath", tab: .balance) }
                .tag(AppTab.balance)

            VillageView().brandScreen()
                .tabItem { tabLabel("Village", systemImage: "figure.2.circle", tab: .village) }
                .tag(AppTab.village)

            NavigationStack {
                ProfileView().brandScreen()
            }
            .tabItem { tabLabel("Profile", systemImage: "person.crop.circle", tab: .profile) }
            .tag(AppTab.profile)
        }
        // The selected tab takes the plum accent from the tint above.
        .safeAreaInset(edge: .top, spacing: 0) {
            if isDemo {
                DemoBanner()
            }
        }
    }

    /// A tab's label. The selected tab's icon follows the accent; the others use a
    /// pre-colored icon, because the glass tab bar ignores a color set on the bar
    /// itself.
    private func tabLabel(_ title: LocalizedStringKey, systemImage: String, tab: AppTab) -> some View {
        Label {
            Text(title)
        } icon: {
            if selectedTab == tab {
                Image(systemName: systemImage)
            } else {
                unselectedIcon(systemImage)
            }
        }
    }

    /// An SF Symbol drawn in black, or white in dark mode where black would
    /// vanish. `.alwaysOriginal` stops the tab bar from recoloring it.
    private func unselectedIcon(_ systemImage: String) -> Image {
        #if canImport(UIKit)
        let color: UIColor = colorScheme == .dark ? .white : .black
        if let image = UIImage(systemName: systemImage)?
            .withTintColor(color, renderingMode: .alwaysOriginal) {
            return Image(uiImage: image)
        }
        #endif
        return Image(systemName: systemImage)
    }
}

#Preview {
    ContentView()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}

#Playground {
    _ = 1 + 2
}
