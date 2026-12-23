import SwiftUI
import CoreData
#if os(iOS)
import UIKit
#endif

@main struct MyApp: App {
    private let persistence = PersistenceController.shared
    @Environment(\.scenePhase) private var scenePhase

    #if os(iOS)
    // Lets the app receive village invitations (see ShareAcceptance.swift).
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    init() {
        // Lets notification banners show while the app is open.
        NotificationManager.shared.configure()

    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Calendar events, village members, requests and profiles are
                // stored with Core Data.
                .environment(\.managedObjectContext, persistence.container.viewContext)
        }
        // Don't lose recent changes when the app leaves the screen.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                persistence.saveIfNeeded()
            }
        }
    }
}
