//
//  UserRole.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import Foundation

/// The two kinds of app users.
/// - Parents send PTO requests and can see every request they've sent.
/// - Village members accept or decline PTO requests and assign PTO hours.
enum UserRole: String, Codable, CaseIterable, Identifiable {
    case parent
    case villageMember

    var id: String { rawValue }

    var label: String {
        switch self {
        case .parent: "Parent"
        case .villageMember: "Village Member"
        }
    }

    /// `@AppStorage` keys for the current user, chosen on the Profile tab.
    static let storageKey = "userRole"
    /// For village members: which person in the village they are.
    static let memberNameKey = "villageMemberName"
}
