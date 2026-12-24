//
//  MessageReadTracker.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import Foundation
import Observation

/// Remembers, on this device, how far each conversation has been read, so the app
/// can show which requests have new messages.
@Observable
final class MessageReadTracker {
    static let shared = MessageReadTracker()

    private static let storageKey = "messagesLastRead"

    /// For each person and request, the time that conversation was last opened.
    /// Kept per person so that switching between the parent and a village member on
    /// one device doesn't mark things read for the other.
    private var lastRead: [String: Double]

    private init() {
        lastRead = UserDefaults.standard.dictionary(forKey: Self.storageKey) as? [String: Double] ?? [:]
    }

    private func key(for request: CareRequest, as name: String, role: UserRole) -> String {
        "\(role.rawValue)-\(name)-request-\(request.sentAt.timeIntervalSince1970)"
    }

    /// How many messages from other people arrived since this conversation was
    /// last opened. Messages you wrote yourself never count as new.
    func unreadCount(in request: CareRequest, as name: String, role: UserRole) -> Int {
        let since = lastRead[key(for: request, as: name, role: role)] ?? 0
        return request.messages.filter { message in
            message.sentAt.timeIntervalSince1970 > since
                && !(message.senderRole == role && message.senderName == name)
        }.count
    }

    /// Marks everything in the conversation as read, for this person.
    func markRead(_ request: CareRequest, as name: String, role: UserRole) {
        lastRead[key(for: request, as: name, role: role)] = Date.now.timeIntervalSince1970
        UserDefaults.standard.set(lastRead, forKey: Self.storageKey)
    }
}
