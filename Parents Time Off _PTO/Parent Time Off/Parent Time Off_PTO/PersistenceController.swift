//
//  PersistenceController.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import CloudKit
import CoreData
import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// Publishes whenever anything in the data changes.
///
/// A screen that adds up values from several objects (hours available, who has
/// accepted what) doesn't redraw by itself when one of those objects changes, so
/// it watches this to refresh.
@Observable
final class DataChanges {
    static let shared = DataChanges()

    /// Goes up by one on every change. A screen reads this in its `body`, which
    /// makes it redraw when anything changes.
    private(set) var revision = 0

    private init() {
        NotificationCenter.default.addObserver(
            forName: .NSManagedObjectContextObjectsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.revision += 1
            }
        }
    }
}

/// Sets up Core Data, keeps it saved, and handles sharing the village.
///
/// The data lives in two stores, both mirrored to iCloud by
/// `NSPersistentCloudKitContainer`:
/// - the **private** store holds the village this person owns (the parent's);
/// - the **shared** store holds a village someone else shared with this person.
///
/// If iCloud can't start (for example a missing entitlement) the app falls back to
/// a single local store, and sharing isn't available.
final class PersistenceController {
    static let shared = PersistenceController()

    /// In-memory copy for previews.
    static let preview = PersistenceController(inMemory: true)

    /// The iCloud container to sync with. Nil keeps everything on this device only.
    /// It must match the container in the app's iCloud entitlement.
    static let cloudKitContainerIdentifier: String? = "iCloud.traciewebster.parenttimeoff"

    static let privateStoreFile = "Village.sqlite"
    static let sharedStoreFile = "Village-shared.sqlite"

    /// The data model from Village.xcdatamodeld. It's loaded from the bundle this
    /// code lives in rather than the main bundle, because Xcode previews run the
    /// app from a different main bundle and wouldn't find it there.
    private static let model: NSManagedObjectModel = {
        let bundle = Bundle(for: PersistenceController.self)
        guard
            let url = bundle.url(forResource: "Village", withExtension: "momd"),
            let model = NSManagedObjectModel(contentsOf: url)
        else {
            fatalError("Couldn't load the Village data model")
        }
        return model
    }()

    let container: NSPersistentCloudKitContainer

    /// Pending autosave, so a burst of edits becomes one save.
    private var saveTask: Task<Void, Never>?

    /// Posts notifications for changes other people make (only with iCloud syncing).
    private var remoteChangeNotifier: RemoteChangeNotifier?

    init(inMemory: Bool = false) {
        // The data model lives in Village.xcdatamodeld.
        //
        // Changing it after the app is released: never edit the current version.
        // Choose Editor > Add Model Version, make the change in the new version,
        // and set it as current. Keep changes additive (new optional attributes or
        // entities) so existing data migrates automatically and the CloudKit schema
        // stays compatible. Deploy the schema changes in the CloudKit Dashboard
        // before shipping the update.
        container = NSPersistentCloudKitContainer(name: "Village", managedObjectModel: Self.model)

        let privateDescription = Self.makeDescription(file: Self.privateStoreFile, inMemory: inMemory)
        var descriptions = [privateDescription]

        // Previews and tests stay local; the real app syncs with iCloud and can
        // receive a village shared by someone else.
        if let identifier = Self.cloudKitContainerIdentifier, !inMemory {
            privateDescription.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
                containerIdentifier: identifier
            )

            let sharedDescription = Self.makeDescription(file: Self.sharedStoreFile, inMemory: false)
            let sharedOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: identifier)
            sharedOptions.databaseScope = .shared
            sharedDescription.cloudKitContainerOptions = sharedOptions
            descriptions.append(sharedDescription)
        }
        container.persistentStoreDescriptions = descriptions

        var loadError: Error?
        container.loadPersistentStores { _, error in
            if let error { loadError = error }
        }

        // If the iCloud-backed stores can't start, keep working on this device only
        // instead of failing.
        if loadError != nil, Self.cloudKitContainerIdentifier != nil, !inMemory {
            print("iCloud sync unavailable, using local storage only: \(String(describing: loadError))")
            for store in container.persistentStoreCoordinator.persistentStores {
                try? container.persistentStoreCoordinator.remove(store)
            }
            let local = Self.makeDescription(file: Self.privateStoreFile, inMemory: inMemory)
            container.persistentStoreDescriptions = [local]
            loadError = nil
            container.loadPersistentStores { _, error in
                if let error { loadError = error }
            }
        }
        #if DEBUG
        // While developing, a store from an older, incompatible model can't be
        // opened. Start fresh instead of crashing. Release builds never do this.
        if let error = loadError as NSError?,
           error.domain == NSCocoaErrorDomain,
           [NSPersistentStoreIncompatibleVersionHashError, NSMigrationMissingSourceModelError].contains(error.code) {
            print("Data model changed during development, resetting the local store.")
            for description in container.persistentStoreDescriptions {
                guard let url = description.url else { continue }
                try? container.persistentStoreCoordinator.destroyPersistentStore(
                    at: url, ofType: NSSQLiteStoreType
                )
            }
            loadError = nil
            container.loadPersistentStores { _, error in
                if let error { loadError = error }
            }
        }
        #endif
        if let loadError {
            assertionFailure("Couldn't load the data store: \(loadError)")
        }

        let context = container.viewContext
        context.automaticallyMergesChangesFromParent = true
        context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy

        // Make sure the app has a village before any screen needs it.
        _ = Village.current(in: context)
        saveIfNeeded()

        // With iCloud syncing, tell the person when someone else changes something.
        if sharedStore != nil {
            remoteChangeNotifier = RemoteChangeNotifier(container: container)
        }

        // Core Data doesn't save by itself, so save shortly after any change.
        NotificationCenter.default.addObserver(
            forName: .NSManagedObjectContextObjectsDidChange,
            object: context,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.scheduleSave()
            }
        }
    }

    private static func makeDescription(file: String, inMemory: Bool) -> NSPersistentStoreDescription {
        let description = NSPersistentStoreDescription()
        if inMemory {
            description.url = URL(fileURLWithPath: "/dev/null")
        } else {
            let directory = URL.applicationSupportDirectory
            try? FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            description.url = directory.appending(path: file)
        }

        // Needed to pick up changes made by iCloud sync.
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(
            true as NSNumber,
            forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey
        )
        return description
    }

    /// Saves any pending changes right away, e.g. when the app goes to the background.
    func saveIfNeeded() {
        let context = container.viewContext
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            assertionFailure("Couldn't save: \(error)")
        }
    }

    private func scheduleSave() {
        guard saveTask == nil else { return }
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            saveTask = nil
            saveIfNeeded()
        }
    }

    // MARK: - Sharing

    /// The store holding a village that someone else shared with this person.
    var sharedStore: NSPersistentStore? {
        container.viewContext.sharedStore
    }

    /// Whether sharing is available, which needs the iCloud-backed stores.
    var canShare: Bool {
        sharedStore != nil
    }

    /// The share for a village, if its owner has already invited people.
    func existingShare(for village: Village) -> CKShare? {
        guard canShare else { return nil }
        return (try? container.fetchShares(matching: [village.objectID]))?[village.objectID]
    }

    /// The app logo, shrunk to a small image for the invitation preview.
    private static func shareLogoData() -> Data? {
        #if canImport(UIKit)
        guard let png = UIImage(named: "AppLogo")?.pngData() else { return nil }
        return ProfileImage.thumbnailData(from: png, maxPixel: 256)
        #else
        return nil
        #endif
    }

    /// The share for this app's village, created the first time it's needed.
    func prepareShare() async throws -> CKShare {
        let village = Village.current(in: container.viewContext)
        if let existing = existingShare(for: village) {
            return existing
        }

        // The village must be saved before it can be shared.
        saveIfNeeded()

        return try await withCheckedThrowingContinuation { continuation in
            container.share([village], to: nil) { _, share, _, error in
                if let share {
                    share[CKShare.SystemFieldKey.title] = "Join my village on Parents Time Off"
                    // The logo shows in the invitation preview instead of a placeholder.
                    if let logo = Self.shareLogoData() {
                        share[CKShare.SystemFieldKey.thumbnailImageData] = logo
                    }
                    continuation.resume(returning: share)
                } else {
                    continuation.resume(throwing: error ?? CKError(.internalError))
                }
            }
        }
    }

    /// Joins a village after someone taps an invitation link.
    func acceptShare(_ metadata: CKShare.Metadata, completion: @escaping @MainActor (Error?) -> Void) {
        guard let sharedStore else { return }

        container.acceptShareInvitations(from: [metadata], into: sharedStore) { _, error in
            if let error {
                print("Couldn't accept the village invitation: \(error)")
                Task { @MainActor in completion(error) }
                return
            }
            Task { @MainActor in
                completion(nil)
                // Someone joining by invitation is a village member, and goes
                // through a shortened setup.
                UserDefaults.standard.set(UserRole.villageMember.rawValue, forKey: UserRole.storageKey)
                UserDefaults.standard.set(true, forKey: OnboardingView.joinedKey)
                UserDefaults.standard.set(false, forKey: OnboardingView.completedKey)
            }
        }
    }
}

// MARK: - Leaving a village

extension PersistenceController {
    /// Removes this person from the village someone else shared, and clears its
    /// copy from this device. Throws if iCloud can't be reached, so nothing is
    /// half-done.
    func leaveSharedVillage() async throws {
        guard let store = sharedStore, let identifier = Self.cloudKitContainerIdentifier else { return }

        // Let the person's own deletions reach iCloud first, since clearing the
        // local copy drops anything that hasn't been sent.
        await waitForExport(timeout: .seconds(8))

        let database = CKContainer(identifier: identifier).sharedCloudDatabase
        for share in try container.fetchShares(in: store) {
            // A participant deleting the share record leaves the share.
            let result = try await database.modifyRecords(saving: [], deleting: [share.recordID])
            for (_, outcome) in result.deleteResults {
                do {
                    try outcome.get()
                } catch let error as CKError where error.code == .unknownItem {
                    // Already gone, which is what we wanted.
                }
            }
            try await purge(zone: share.recordID.zoneID, in: store)
        }
    }

    private func purge(zone: CKRecordZone.ID, in store: NSPersistentStore) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            container.purgeObjectsAndRecordsInZone(with: zone, in: store) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    /// Waits for the next upload to iCloud to finish, or gives up after `timeout`.
    private func waitForExport(timeout: Duration) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                let events = NotificationCenter.default.notifications(
                    named: NSPersistentCloudKitContainer.eventChangedNotification
                )
                for await notification in events {
                    let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                        as? NSPersistentCloudKitContainer.Event
                    if event?.type == .export, event?.endDate != nil { return }
                }
            }
            group.addTask { try? await Task.sleep(for: timeout) }
            await group.next()
            group.cancelAll()
        }
    }
}

// MARK: - Finding the stores

extension NSManagedObjectContext {
    /// The store holding a village that someone else shared with this person.
    var sharedStore: NSPersistentStore? {
        persistentStoreCoordinator?.persistentStores.first {
            $0.url?.lastPathComponent == PersistenceController.sharedStoreFile
        }
    }

    /// The store holding the village this person owns.
    var privateStore: NSPersistentStore? {
        persistentStoreCoordinator?.persistentStores.first {
            $0.url?.lastPathComponent == PersistenceController.privateStoreFile
        }
    }
}
