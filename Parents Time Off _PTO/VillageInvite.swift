import CloudKit
import SwiftUI
import UIKit

/// Presents the system iCloud sharing screen so the parent can invite people into
/// the village, see who has joined and remove people.
///
/// It's presented straight from UIKit rather than through SwiftUI's `ShareLink`.
/// A `ShareLink` is rebuilt whenever the view refreshes (which the share itself
/// triggers), and that could leave the sheet on screen with no way to close it.
/// Here the system controller owns its own Done and Cancel buttons.
@MainActor
final class VillageInvitePresenter: NSObject, UICloudSharingControllerDelegate {
    static let shared = VillageInvitePresenter()

    private nonisolated static let title = "Join my village on Parents Time Off"

    func present(existingShare: CKShare?) {
        guard let identifier = PersistenceController.cloudKitContainerIdentifier,
              let presenter = Self.topViewController(),
              !(presenter is UICloudSharingController)
        else { return }

        let container = CKContainer(identifier: identifier)
        let controller: UICloudSharingController
        if let existingShare {
            controller = UICloudSharingController(share: existingShare, container: container)
        } else {
            controller = UICloudSharingController { _, completion in
                Task { @MainActor in
                    do {
                        let share = try await PersistenceController.shared.prepareShare()
                        completion(share, container, nil)
                    } catch {
                        completion(nil, nil, error)
                    }
                }
            }
        }
        // Village members need to be able to change things (respond to requests,
        // give hours, message), so invitations are always read-and-write.
        controller.availablePermissions = [.allowReadWrite, .allowPrivate, .allowPublic]
        controller.modalPresentationStyle = .formSheet
        controller.delegate = self
        presenter.present(controller, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }

    // MARK: UICloudSharingControllerDelegate

    nonisolated func itemTitle(for csc: UICloudSharingController) -> String? {
        Self.title
    }

    nonisolated func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {
        print("Couldn't save the village share: \(error)")
        Task { @MainActor in csc.dismiss(animated: true) }
    }

    nonisolated func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) {}

    nonisolated func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {}
}

/// A button that opens the invitation screen.
struct VillageInviteButton<Label: View>: View {
    let existingShare: CKShare?
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button {
            VillageInvitePresenter.shared.present(existingShare: existingShare)
        } label: {
            label()
        }
    }
}
