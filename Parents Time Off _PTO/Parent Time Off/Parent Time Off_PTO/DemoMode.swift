//
//  DemoMode.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import CoreData
import Observation
import SwiftUI

extension EnvironmentValues {
    /// True inside the demo. Anything that would reach outside it (invitations,
    /// reminders, the Calendar app, deleting data) checks this and stands down.
    @Entry var isDemo = false
}

/// Demo mode: the whole app on sample data, so someone can try both the parent
/// and village member sides without inviting anyone.
///
/// It runs on its own in-memory store and its own settings, so the person's real
/// data, role and setup are never touched, nothing syncs, and leaving the demo
/// wipes it.
@Observable
final class DemoSession {
    static let shared = DemoSession()

    private static let suiteName = "demo.traciewebster.parenttimeoff"

    /// The sample data. Nil when the demo isn't running.
    private(set) var persistence: PersistenceController?
    /// Settings (user type, member name) kept apart from the real ones.
    private(set) var defaults: UserDefaults?

    private init() {}

    func start() {
        guard let defaults = UserDefaults(suiteName: Self.suiteName) else { return }
        defaults.removePersistentDomain(forName: Self.suiteName)
        defaults.set(UserRole.parent.rawValue, forKey: UserRole.storageKey)
        defaults.set("", forKey: UserRole.memberNameKey)
        // Skip onboarding inside the demo.
        defaults.set(true, forKey: OnboardingView.completedKey)

        self.defaults = defaults
        persistence = DemoData.makeStore()
    }

    func exit() {
        persistence = nil
        defaults?.removePersistentDomain(forName: Self.suiteName)
        defaults = nil
    }
}

/// Chooses between the real app and the demo. The two are separate branches, so
/// switching starts the other one fresh.
struct AppRoot: View {
    let persistence: PersistenceController
    private let demo = DemoSession.shared

    var body: some View {
        if let store = demo.persistence, let defaults = demo.defaults {
            ContentView()
                .environment(\.managedObjectContext, store.container.viewContext)
                .environment(\.isDemo, true)
                .defaultAppStorage(defaults)
        } else {
            ContentView()
                // Calendar events, village members, requests and profiles are
                // stored with Core Data.
                .environment(\.managedObjectContext, persistence.container.viewContext)
        }
    }
}

/// The strip across the top of the demo: says it's a demo, switches between the
/// parent and a village member, and leaves.
struct DemoBanner: View {
    @AppStorage(UserRole.storageKey) private var role: UserRole = .parent
    @AppStorage(UserRole.memberNameKey) private var memberName = ""

    var body: some View {
        // Stacks when the text is large and a single row wouldn't fit.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                title
                Spacer()
                buttons
            }
            VStack(alignment: .leading, spacing: 8) {
                title
                buttons
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial)
    }

    private var title: some View {
        Label(
            role == .parent ? "Demo: viewing as the parent" : "Demo: viewing as \(memberName)",
            systemImage: "play.circle"
        )
        .font(.footnote.weight(.semibold))
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Button(action: switchRole) {
                Text(role == .parent ? "View as Village Member" : "View as Parent")
            }
            Button(action: DemoSession.shared.exit) {
                Text("Exit Demo")
            }
        }
        .font(.footnote)
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private func switchRole() {
        if role == .parent {
            memberName = DemoData.memberName
            role = .villageMember
        } else {
            memberName = ""
            role = .parent
        }
    }
}

#if DEBUG
#Preview("Demo") {
    // Same setup as AppRoot, with its own settings so the preview skips onboarding.
    let defaults = UserDefaults(suiteName: "preview.demo") ?? .standard
    defaults.set(true, forKey: OnboardingView.completedKey)
    defaults.set(UserRole.parent.rawValue, forKey: UserRole.storageKey)
    return ContentView()
        .environment(\.managedObjectContext, PersistenceController.populated.container.viewContext)
        .environment(\.isDemo, true)
        .defaultAppStorage(defaults)
}
#endif
