//
//  GoogleSignInManager.swift
//  RentalTracker
//
//  Native Google Sign-In flow producing a Firebase GoogleAuthProvider credential.
//

import Foundation
import UIKit
import FirebaseAuth
import GoogleSignIn

enum SocialSignInError: LocalizedError {
    case cancelled
    case missingPresentationContext
    case missingCredential(String)

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return nil
        case .missingPresentationContext:
            return "Unable to find an active window to present sign-in."
        case .missingCredential(let message):
            return message
        }
    }
}

struct GoogleSignInPayload {
    let credential: AuthCredential
    let fullName: String?
    let email: String?
    let profileImageURL: String?
}

@MainActor
final class GoogleSignInManager {
    private let authService: FirebaseAuthService

    init(authService: FirebaseAuthService = FirebaseAuthService()) {
        self.authService = authService
    }

    func handle(_ url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    func signOut() {
        GIDSignIn.sharedInstance.signOut()
    }

    func signIn() async throws -> GoogleSignInPayload {
        guard let clientID = authService.clientID else {
            throw FirebaseAuthError.notConfigured
        }

        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

        guard let presentingVC = topViewController() else {
            throw SocialSignInError.missingPresentationContext
        }

        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presentingVC)
            guard let idToken = result.user.idToken?.tokenString else {
                throw SocialSignInError.missingCredential("Google Sign-In did not return an ID token.")
            }

            let accessToken = result.user.accessToken.tokenString
            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: accessToken
            )

            return GoogleSignInPayload(
                credential: credential,
                fullName: result.user.profile?.name,
                email: result.user.profile?.email,
                profileImageURL: result.user.profile?.imageURL(withDimension: 200)?.absoluteString
            )
        } catch let error as SocialSignInError {
            throw error
        } catch {
            let nsError = error as NSError
            if nsError.domain == kGIDSignInErrorDomain && nsError.code == GIDSignInError.canceled.rawValue {
                throw SocialSignInError.cancelled
            }
            throw error
        }
    }

    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }

        let keyWindow = scenes
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
            ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow)

        var controller = keyWindow?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }
}
