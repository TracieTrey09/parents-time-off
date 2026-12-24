//
//  RemoteChangeNotifier.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import CoreData
import Foundation

/// Turns changes that arrive from other people, through iCloud, into notifications.
///
/// When someone else sends a request, answers one, or writes a message, CloudKit
/// wakes this device in the background and imports the change. This watches for
/// those imports and posts a notification. Changes this device made itself aren't
/// included, so you never get a notification for your own action.
final class RemoteChangeNotifier {
    /// Who Core Data records as the author of changes it imports from iCloud.
    private static let importAuthor = "NSCloudKitMirroringDelegate.import"
    private static let tokenKey = "remoteChangeHistoryToken"

    /// Ignore anything older than this, so setting up on a new phone, which pulls
    /// down the whole village at once, doesn't produce a flood of old notifications.
    private static let recentWindow: TimeInterval = 10 * 60

    private let container: NSPersistentCloudKitContainer
    private var token: NSPersistentHistoryToken?
    private var isProcessing = false

    init(container: NSPersistentCloudKitContainer) {
        self.container = container

        // Start from where we left off, or from now on a first launch.
        token = Self.loadToken()
            ?? container.persistentStoreCoordinator.currentPersistentHistoryToken(fromStores: nil)
        Self.saveToken(token)

        NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange,
            object: container.persistentStoreCoordinator,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.processNewChanges()
            }
        }
    }

    // MARK: - Reading what changed

    private func processNewChanges() {
        guard !isProcessing else { return }
        isProcessing = true
        defer { isProcessing = false }

        let context = container.viewContext
        let request = NSPersistentHistoryChangeRequest.fetchHistory(after: token)

        // Only changes that came from iCloud.
        if let fetch = NSPersistentHistoryTransaction.fetchRequest {
            fetch.predicate = NSPredicate(format: "author == %@", Self.importAuthor)
            request.fetchRequest = fetch
        }

        guard
            let result = try? context.execute(request) as? NSPersistentHistoryResult,
            let transactions = result.result as? [NSPersistentHistoryTransaction],
            !transactions.isEmpty
        else { return }

        for transaction in transactions {
            for change in transaction.changes ?? [] {
                handle(change, in: context)
            }
        }

        if let last = transactions.last {
            token = last.token
            Self.saveToken(token)
        }
    }

    private func handle(_ change: NSPersistentHistoryChange, in context: NSManagedObjectContext) {
        guard
            change.changeType != .delete,
            let object = try? context.existingObject(with: change.changedObjectID)
        else { return }

        switch (change.changedObjectID.entity.name, change.changeType) {
        case ("RequestResponse", .insert):
            if let response = object as? RequestResponse {
                notifyNewRequest(for: response)
            }

        case ("RequestResponse", .update):
            // Only when the answer itself changed.
            let changedStatus = change.updatedProperties?.contains { $0.name == "statusRaw" } ?? false
            if changedStatus, let response = object as? RequestResponse {
                notifyAnswer(response)
            }

        case ("RequestMessage", .insert):
            if let message = object as? RequestMessage {
                notifyMessage(message, in: context)
            }

        default:
            break
        }
    }

    // MARK: - Who am I

    private var role: UserRole {
        UserRole(rawValue: UserDefaults.standard.string(forKey: UserRole.storageKey) ?? "") ?? .parent
    }

    private var memberName: String {
        UserDefaults.standard.string(forKey: UserRole.memberNameKey) ?? ""
    }

    private func parentName(in context: NSManagedObjectContext) -> String {
        let fetch = NSFetchRequest<ParentProfile>(entityName: "ParentProfile")
        fetch.fetchLimit = 1
        let name = (try? context.fetch(fetch).first)?.name ?? ""
        return name.isEmpty ? "Parent" : name
    }

    private func isRecent(_ date: Date) -> Bool {
        date > Date.now.addingTimeInterval(-Self.recentWindow)
    }

    // MARK: - Notifications

    /// A village member's own copy of a request was just created: it's for them.
    private func notifyNewRequest(for response: RequestResponse) {
        guard
            role == .villageMember,
            response.memberName == memberName,
            let request = response.request,
            isRecent(request.sentAt),
            request.isActive
        else { return }

        NotificationManager.shared.notify(
            title: "New PTO request",
            body: "\(request.name) · \(request.startDate.formatted(date: .abbreviated, time: .shortened)) (\(request.durationHours.hoursText))"
        )
    }

    /// Someone's answer changed. The parent hears about accepts and declines, and a
    /// village member hears when the parent cancels or changes a request sent to them.
    private func notifyAnswer(_ response: RequestResponse) {
        guard let request = response.request, isRecent(request.updatedAt) else { return }
        let status = response.status

        switch role {
        case .parent:
            guard status == .accepted || status == .declined else { return }
            NotificationManager.shared.notify(
                title: "PTO request \(status.label.lowercased())",
                body: "\(response.memberName) \(status.label.lowercased()) \"\(request.name)\""
            )

        case .villageMember:
            guard response.memberName == memberName else { return }
            switch status {
            case .cancelled:
                NotificationManager.shared.notify(
                    title: "PTO request cancelled",
                    body: "\"\(request.name)\" was cancelled"
                )
            case .pending:
                // The parent edited it and sent it out again.
                NotificationManager.shared.notify(
                    title: "PTO request updated",
                    body: "\(request.name) · \(request.startDate.formatted(date: .abbreviated, time: .shortened)) (\(request.durationHours.hoursText))"
                )
            case .accepted, .declined:
                break
            }
        }
    }

    /// A new message from someone else, in a conversation this person is part of.
    private func notifyMessage(_ message: RequestMessage, in context: NSManagedObjectContext) {
        guard let request = message.request, isRecent(message.sentAt) else { return }

        switch role {
        case .parent:
            // Skip messages the parent wrote themselves, from another device.
            let isMine = message.senderRole == .parent
                && message.senderName == parentName(in: context)
            guard !isMine else { return }

        case .villageMember:
            // Only conversations about requests sent to this person, and not their own.
            guard request.responses.contains(where: { $0.memberName == memberName }) else { return }
            let isMine = message.senderRole == .villageMember && message.senderName == memberName
            guard !isMine else { return }
        }

        NotificationManager.shared.notify(
            title: "New message · \(request.name)",
            body: "\(message.senderName): \(message.text)"
        )
    }

    // MARK: - Remembering where we left off

    private static func loadToken() -> NSPersistentHistoryToken? {
        guard let data = UserDefaults.standard.data(forKey: tokenKey) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(
            ofClass: NSPersistentHistoryToken.self,
            from: data
        )
    }

    private static func saveToken(_ token: NSPersistentHistoryToken?) {
        guard let token else { return }
        let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
        UserDefaults.standard.set(data, forKey: tokenKey)
    }
}
