//
//  AppleSignInManager.swift
//  RentalTracker
//
//  Sign in with Apple coordinator using AuthenticationServices,
//  a CSPRNG SHA-256 nonce, and Firebase OAuthProvider credentials.
//

import AuthenticationServices
import CryptoKit
import FirebaseAuth
import Foundation
import Security
import UIKit

struct AppleSignInPayload {
    let credential: AuthCredential
    let fullName: String?
    let email: String?
}

@MainActor
final class AppleSignInManager: NSObject {
    private var continuation: CheckedContinuation<AppleSignInPayload, Error>?
    private var currentNonce: String?
    private let keychain: KeychainStore

    init(keychain: KeychainStore = KeychainStore()) {
        self.keychain = keychain
    }

    func signIn() async throws -> AppleSignInPayload {
        guard continuation == nil else {
            throw SocialSignInError.missingCredential("An Apple Sign-In request is already in progress.")
        }

        let rawNonce = randomNonceString()
        currentNonce = rawNonce

        let provider = ASAuthorizationAppleIDProvider()
        let request = provider.createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = sha256(rawNonce)

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            controller.performRequests()
        }
    }

    // MARK: - Cryptographic Nonce

    func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        var randomBytes = [UInt8](repeating: 0, count: length)
        let errorCode = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        if errorCode != errSecSuccess {
            // Fallback to SystemRandomNumberGenerator if SecRandomCopyBytes fails unexpectedly.
            var rng = SystemRandomNumberGenerator()
            for idx in randomBytes.indices {
                randomBytes[idx] = UInt8.random(in: 0...255, using: &rng)
            }
        }

        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        let nonce = randomBytes.map { byte in
            charset[Int(byte) % charset.count]
        }
        return String(nonce)
    }

    func sha256(_ input: String) -> String {
        let inputData = Data(input.utf8)
        let hashedData = SHA256.hash(data: inputData)
        return hashedData.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - ASAuthorizationControllerDelegate

extension AppleSignInManager: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let appleCredential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            finish(with: .failure(SocialSignInError.missingCredential("Invalid Apple authorization credential.")))
            return
        }

        guard let rawNonce = currentNonce else {
            finish(with: .failure(SocialSignInError.missingCredential("Missing cryptographic nonce for Apple Sign-In.")))
            return
        }

        guard let appleIDToken = appleCredential.identityToken,
              let idTokenString = String(data: appleIDToken, encoding: .utf8) else {
            finish(with: .failure(SocialSignInError.missingCredential("Unable to fetch Apple identity token.")))
            return
        }

        // Apple only sends fullName and email on the first authorization.
        // Cache the formatted name by Apple user identifier so subsequent logins retain it.
        var resolvedName: String?
        if let components = appleCredential.fullName {
            let formatted = PersonNameComponentsFormatter.localizedString(from: components, style: .default)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !formatted.isEmpty {
                resolvedName = formatted
                keychain.saveAppleFullName(formatted, key: "apple.\(appleCredential.user)")
            }
        }
        if resolvedName == nil {
            resolvedName = keychain.loadAppleFullName(key: "apple.\(appleCredential.user)")
        }

        let firebaseCredential = OAuthProvider.appleCredential(
            withIDToken: idTokenString,
            rawNonce: rawNonce,
            fullName: appleCredential.fullName
        )

        let payload = AppleSignInPayload(
            credential: firebaseCredential,
            fullName: resolvedName,
            email: appleCredential.email
        )
        finish(with: .success(payload))
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        if let authError = error as? ASAuthorizationError, authError.code == .canceled {
            finish(with: .failure(SocialSignInError.cancelled))
            return
        }
        finish(with: .failure(error))
    }

    private func finish(with result: Result<AppleSignInPayload, Error>) {
        currentNonce = nil
        let pending = continuation
        continuation = nil
        pending?.resume(with: result)
    }
}

// MARK: - ASAuthorizationControllerPresentationContextProviding

extension AppleSignInManager: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }

        if let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
            return window
        }
        if let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first {
            return window
        }
        return ASPresentationAnchor()
    }
}
