//
//  VillageMembership.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import CloudKit
import CoreData
import Foundation
import Observation

/// Handles joining and leaving a village, including the awkward cases: tapping
/// your own invitation, already being in a village, a parent who already has a
/// village of their own, and being removed by the parent.
@Observable
final class VillageMembership {
    static let shared = VillageMembership()

    /// Set once this device has seen the village someone shared with it. If that
    /// village later disappears, the person was removed from it.
    private static let seenSharedVillageKey = "hasSeenSharedVillage"

    /// Something to tell the person. If `joinMetadata` is set they can choose to join.
    struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        var joinMetadata: CKShare.Metadata?
    }

    var notice: Notice?

    private init() {}

    // MARK: - Joining

    /// Called when someone taps an invitation link.
    func handle(_ metadata: CKShare.Metadata) {
        let persistence = PersistenceController.shared
        let context = persistence.container.viewContext

        guard let sharedStore = persistence.sharedStore else {
            notice = Notice(
                title: "Can't Join Yet",
                message: "Joining a village needs iCloud. Check that you're signed in to iCloud and try the link again."
            )
            return
        }

        // The parent opened their own invitation.
        if metadata.participantRole == .owner {
            notice = Notice(
                title: "This Is Your Village",
                message: "You created this invitation, so you're already in this village. Send the link to the people you want to invite."
            )
            return
        }

        // Already in a village: the same one, or a different one.
        let joined = (try? persistence.container.fetchShares(in: sharedStore)) ?? []
        if joined.contains(where: { $0.recordID == metadata.share.recordID }) {
            notice = Notice(title: "Already Joined", message: "You're already in this village.")
            return
        }
        if !joined.isEmpty {
            notice = Notice(
                title: "You're Already in a Village",
                message: "You can be in one village at a time. To join this one, first leave your current village from the Profile tab (Delete My Data), then tap the link again."
            )
            return
        }

        // A parent with a village of their own would stop seeing it while they're
        // a member of another, so make sure that's what they want.
        if hasOwnVillageData(in: context) {
            notice = Notice(
                title: "Join Another Village?",
                message: "You already have a village of your own. While you're in this one you'll see it instead, and your own village is hidden. Your own data stays safe in iCloud and comes back if you leave.",
                joinMetadata: metadata
            )
            return
        }

        join(metadata)
    }

    /// Joins after the person confirmed.
    func join(_ metadata: CKShare.Metadata) {
        PersistenceController.shared.acceptShare(metadata) { [weak self] error in
            guard let self, let error else { return }
            self.notice = Notice(
                title: "Couldn't Join",
                message: "The invitation couldn't be accepted. Check your connection and that the invitation is still valid, then try again.\n\n\(error.localizedDescription)"
            )
        }
    }

    /// Whether this person's own village has anything in it.
    private func hasOwnVillageData(in context: NSManagedObjectContext) -> Bool {
        guard let privateStore = context.privateStore else { return false }
        for entity in ["VillageMember", "CareRequest", "CalendarEvent"] {
            let fetch = NSFetchRequest<NSManagedObject>(entityName: entity)
            fetch.affectedStores = [privateStore]
            if ((try? context.count(for: fetch)) ?? 0) > 0 { return true }
        }
        return false
    }

    // MARK: - Being removed

    /// Whether a village that someone else shared is on this device.
    func sharedVillageExists(in context: NSManagedObjectContext) -> Bool {
        guard let sharedStore = context.sharedStore else { return false }
        let fetch = NSFetchRequest<Village>(entityName: "Village")
        fetch.affectedStores = [sharedStore]
        return ((try? context.count(for: fetch)) ?? 0) > 0
    }

    /// A village member whose village has gone (the parent removed them or deleted
    /// the village) is sent back to the start.
    func checkStillMember(in context: NSManagedObjectContext) {
        let defaults = UserDefaults.standard
        guard UserRole(rawValue: defaults.string(forKey: UserRole.storageKey) ?? "") == .villageMember else {
            return
        }

        if sharedVillageExists(in: context) {
            defaults.set(true, forKey: Self.seenSharedVillageKey)
        } else if defaults.bool(forKey: Self.seenSharedVillageKey) {
            resetToNewPerson()
            notice = Notice(
                title: "You're No Longer in This Village",
                message: "The parent removed you or deleted the village."
            )
        }
    }

    /// Back to the first-time setup, as if the app were newly installed.
    func resetToNewPerson() {
        let defaults = UserDefaults.standard
        defaults.set(UserRole.parent.rawValue, forKey: UserRole.storageKey)
        defaults.set("", forKey: UserRole.memberNameKey)
        defaults.set(false, forKey: OnboardingView.completedKey)
        defaults.set(false, forKey: OnboardingView.joinedKey)
        defaults.removeObject(forKey: Self.seenSharedVillageKey)
    }
}
