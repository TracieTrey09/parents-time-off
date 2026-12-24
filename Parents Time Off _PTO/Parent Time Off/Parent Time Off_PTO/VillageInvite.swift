//
//  VillageInvite.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import CloudKit
import SwiftUI

/// What the parent sends to invite someone into the village. The system share
/// sheet turns it into an iCloud invitation link people can send in Messages,
/// Mail and so on, and lets the parent see who has joined and remove people.
struct VillageInvite: Transferable {
    /// The village's share if it already exists, so the share sheet shows who has
    /// joined instead of starting over.
    let existingShare: CKShare?

    /// Village members need to be able to change things (respond to requests, give
    /// hours, message), so invitations are always read-and-write.
    private static let sharingOptions = CKAllowedSharingOptions(
        allowedParticipantPermissionOptions: .readWrite,
        allowedParticipantAccessOptions: .any
    )

    static var transferRepresentation: some TransferRepresentation {
        CKShareTransferRepresentation { invite in
            guard let identifier = PersistenceController.cloudKitContainerIdentifier else {
                throw CKError(.notAuthenticated)
            }
            let container = CKContainer(identifier: identifier)

            if let share = invite.existingShare {
                return .existing(share, container: container, allowedSharingOptions: sharingOptions)
            }
            return .prepareShare(container: container, allowedSharingOptions: sharingOptions) {
                try await PersistenceController.shared.prepareShare()
            }
        }
    }
}
