//
//  FirebaseAuthService.swift
//  RentalTracker
//
//  Thin async/await wrapper over FirebaseCore and FirebaseAuth,
//  providing consistent error mapping and Firebase configuration.
//

import Foundation
import FirebaseCore
import FirebaseAuth

enum FirebaseAuthError: LocalizedError {
    case notConfigured
    case message(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Firebase is not configured. Verify GoogleService-Info.plist is included in the app target."
        case .message(let text):
            return text
        }
    }
}

final class FirebaseAuthService {
    private static let configureLock = NSLock()
    private static var hasConfigured = false

    static func configureIfNeeded() {
        configureLock.lock()
        defer { configureLock.unlock() }
        guard !hasConfigured else { return }
        hasConfigured = true
        FirebaseApp.configure()
    }

    var currentUser: User? {
        Self.configureIfNeeded()
        return Auth.auth().currentUser
    }

    var clientID: String? {
        Self.configureIfNeeded()
        return FirebaseApp.app()?.options.clientID
    }

    func addStateDidChangeListener(_ listener: @escaping (User?) -> Void) -> AuthStateDidChangeListenerHandle {
        Self.configureIfNeeded()
        return Auth.auth().addStateDidChangeListener { _, user in
            listener(user)
        }
    }

    func removeStateDidChangeListener(_ handle: AuthStateDidChangeListenerHandle) {
        Auth.auth().removeStateDidChangeListener(handle)
    }

    func signIn(email: String, password: String) async throws -> User {
        Self.configureIfNeeded()
        do {
            let result = try await Auth.auth().signIn(withEmail: email, password: password)
            return result.user
        } catch {
            throw mapFirebaseError(error)
        }
    }

    func createUser(fullName: String, email: String, password: String) async throws -> User {
        Self.configureIfNeeded()
        do {
            let result = try await Auth.auth().createUser(withEmail: email, password: password)
            let trimmedName = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedName.isEmpty {
                let changeRequest = result.user.createProfileChangeRequest()
                changeRequest.displayName = trimmedName
                try? await changeRequest.commitChanges()
                try? await result.user.reload()
            }
            return Auth.auth().currentUser ?? result.user
        } catch {
            throw mapFirebaseError(error)
        }
    }

    func signIn(with credential: AuthCredential) async throws -> User {
        Self.configureIfNeeded()
        do {
            let result = try await Auth.auth().signIn(with: credential)
            return result.user
        } catch {
            throw mapFirebaseError(error)
        }
    }

    func updateDisplayNameIfEmpty(_ fullName: String, for user: User) async {
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, (user.displayName ?? "").isEmpty else { return }
        let changeRequest = user.createProfileChangeRequest()
        changeRequest.displayName = trimmed
        try? await changeRequest.commitChanges()
    }

    func sendPasswordReset(email: String) async throws {
        Self.configureIfNeeded()
        do {
            try await Auth.auth().sendPasswordReset(withEmail: email)
        } catch {
            throw mapFirebaseError(error)
        }
    }

    func idToken(for user: User) async -> String? {
        try? await user.getIDToken()
    }

    func signOut() throws {
        Self.configureIfNeeded()
        try Auth.auth().signOut()
    }

    func providerType(for user: User) -> AuthProviderType {
        for info in user.providerData {
            if info.providerID == GoogleAuthProviderID {
                return .google
            }
            if info.providerID == "apple.com" {
                return .apple
            }
        }
        return .password
    }

    // MARK: - Error Mapping

    private func mapFirebaseError(_ error: Error) -> FirebaseAuthError {
        let nsError = error as NSError
        guard nsError.domain == AuthErrorDomain,
              let code = AuthErrorCode(rawValue: nsError.code) else {
            return .message(error.localizedDescription)
        }

        switch code {
        case .invalidEmail:
            return .message("Please enter a valid email address.")
        case .wrongPassword, .invalidCredential:
            return .message("Incorrect email or password. Please check your credentials and try again.")
        case .userNotFound:
            return .message("No account was found with that email address.")
        case .emailAlreadyInUse:
            return .message("An account with this email address already exists. Please sign in instead.")
        case .weakPassword:
            return .message("Password is too weak. Please choose a stronger password.")
        case .userDisabled:
            return .message("This account has been disabled. Please contact support.")
        case .tooManyRequests:
            return .message("Too many attempts. Please wait a few moments and try again.")
        case .networkError:
            return .message("Network error occurred. Please check your internet connection and try again.")
        case .accountExistsWithDifferentCredential:
            return .message("An account already exists with the same email using a different sign-in method.")
        case .operationNotAllowed:
            return .message("This sign-in method is not enabled in Firebase Authentication Console.")
        default:
            return .message(nsError.localizedDescription)
        }
    }
}
