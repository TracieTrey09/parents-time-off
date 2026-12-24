//
//  ShareAcceptance.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

#if os(iOS)
import CloudKit
import UIKit

/// SwiftUI apps don't have a scene delegate by default, but iOS delivers
/// CloudKit invitations to one. This hooks one up so tapping an invitation link
/// opens the app and joins the village.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: nil,
            sessionRole: connectingSceneSession.role
        )
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    /// The app was already open when the link was tapped.
    func windowScene(
        _ windowScene: UIWindowScene,
        userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata
    ) {
        VillageMembership.shared.handle(cloudKitShareMetadata)
    }

    /// The link launched the app.
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            VillageMembership.shared.handle(metadata)
        }
    }
}
#endif
