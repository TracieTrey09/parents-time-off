import AuthenticationServices
import Foundation
import Observation
import Security

/// Who is signed in, with Sign in with Apple.
///
/// There's no server: the only thing kept is Apple's opaque user identifier, in
/// the Keychain, so the app can ask Apple whether this person is still signed in.
/// The village's data stays in iCloud and is unaffected by signing in or out.
@Observable
final class AuthSession {
    static let shared = AuthSession()

    enum State {
        case signedOut
        case signedIn
    }

    private(set) var state: State
    /// The name Apple shared at first sign-in, used to pre-fill the profile. Apple
    /// only sends it once, so it's remembered until the person signs out.
    private(set) var name: String

    private static let userKey = "appleUserID"
    private static let nameKey = "signedInName"

    private init() {
        name = UserDefaults.standard.string(forKey: Self.nameKey) ?? ""
        state = Keychain.get(Self.userKey) == nil ? .signedOut : .signedIn

        // The person revoked this app's access from their Apple ID settings.
        // This is a singleton that lives as long as the app, so it's fine to keep it.
        Task {
            let revoked = NotificationCenter.default.notifications(
                named: ASAuthorizationAppleIDProvider.credentialRevokedNotification
            )
            for await _ in revoked {
                signOut()
            }
        }
    }

    /// Asks Apple whether the saved sign-in is still good, e.g. at launch.
    func refresh() async {
        guard let userID = Keychain.get(Self.userKey) else {
            state = .signedOut
            return
        }
        do {
            let credentialState = try await ASAuthorizationAppleIDProvider()
                .credentialState(forUserID: userID)
            switch credentialState {
            case .authorized:
                state = .signedIn
            case .revoked, .notFound, .transferred:
                signOut()
            @unknown default:
                break
            }
        } catch {
            // Can't reach Apple (offline, say). Don't lock someone out for that.
        }
    }

    /// Handles the result of the Sign in with Apple button. Returns a message to
    /// show when something went wrong, or nil on success or when the person
    /// simply cancelled.
    func complete(_ result: Result<ASAuthorization, Error>) -> String? {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                return "Apple sent back something unexpected. Please try again."
            }
            Keychain.set(credential.user, for: Self.userKey)

            if let fullName = credential.fullName {
                let formatted = PersonNameComponentsFormatter.localizedString(from: fullName, style: .default)
                if !formatted.isEmpty {
                    name = formatted
                    UserDefaults.standard.set(formatted, forKey: Self.nameKey)
                }
            }
            state = .signedIn
            return nil

        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return nil }
            return "Couldn't sign in with Apple. Check your connection and try again."
        }
    }

    func signOut() {
        Keychain.delete(Self.userKey)
        UserDefaults.standard.removeObject(forKey: Self.nameKey)
        name = ""
        state = .signedOut
    }
}

/// A minimal Keychain wrapper for one small string per key.
private enum Keychain {
    private static var service: String {
        Bundle.main.bundleIdentifier ?? "parenttimeoff"
    }

    private static func query(for key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }

    static func get(_ key: String) -> String? {
        var query = query(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String, for key: String) {
        delete(key)
        var query = query(for: key)
        query[kSecValueData as String] = Data(value.utf8)
        // Readable after the first unlock so a background launch can still check it.
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(query as CFDictionary, nil)
    }

    static func delete(_ key: String) {
        SecItemDelete(query(for: key) as CFDictionary)
    }
}
