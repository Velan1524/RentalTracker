//
//  AuthenticationViewModel.swift
//  RentalTracker
//
//  Coordinates UI state and validation for Welcome/Social Auth,
//  LoginView, SignUpView, ForgotPasswordView, and Biometric Unlock.
//

import Foundation
import UIKit

@MainActor
final class AuthenticationViewModel: ObservableObject {
    enum AuthMethod {
        case google
        case apple
        case emailLogin
        case emailSignUp
        case biometric
    }

    enum EmailFlowRoute: Hashable {
        case login
        case signUp
        case forgotPassword
    }

    @Published var fullName = ""
    @Published var email = ""
    @Published var password = ""
    @Published var confirmPassword = ""
    @Published var resetEmail = ""

    @Published private(set) var activeMethod: AuthMethod?
    @Published private(set) var isSendingReset = false
    @Published var errorMessage: String?
    @Published var resetErrorMessage: String?
    @Published var resetSuccessMessage: String?

    @Published var emailPath: [EmailFlowRoute] = []
    @Published var selectedLandingTab: LandingMode = .login

    enum LandingMode: String, CaseIterable, Identifiable {
        case login = "Login"
        case signUp = "Sign Up"
        var id: String { rawValue }
    }

    let manager: AuthenticationManager
    private var hasAutoPromptedBiometrics = false

    init(manager: AuthenticationManager) {
        self.manager = manager
        self.email = manager.lastEmail
        self.resetEmail = manager.lastEmail
    }

    var isBusy: Bool {
        activeMethod != nil
    }

    // MARK: - Social Authentication

    func continueWithGoogle() async {
        guard !isBusy else { return }
        errorMessage = nil
        activeMethod = .google
        defer { activeMethod = nil }

        do {
            try await manager.signInWithGoogle()
            clearSensitiveFields()
        } catch SocialSignInError.cancelled {
            // User dismissed Google picker; keep UI quiet.
        } catch {
            fail(error.localizedDescription)
        }
    }

    func continueWithApple() async {
        guard !isBusy else { return }
        errorMessage = nil
        activeMethod = .apple
        defer { activeMethod = nil }

        do {
            try await manager.signInWithApple()
            clearSensitiveFields()
        } catch SocialSignInError.cancelled {
            // User cancelled Apple authorization sheet; keep UI quiet.
        } catch {
            fail(error.localizedDescription)
        }
    }

    // MARK: - Email / Password Navigation

    func openEmailFlow() {
        errorMessage = nil
        let target: EmailFlowRoute = (selectedLandingTab == .signUp) ? .signUp : .login
        emailPath = [target]
    }

    func navigateToSignUp() {
        errorMessage = nil
        password = ""
        confirmPassword = ""
        emailPath = [.signUp]
    }

    func navigateToLogin() {
        errorMessage = nil
        password = ""
        confirmPassword = ""
        emailPath = [.login]
    }

    func navigateToForgotPassword() {
        resetErrorMessage = nil
        resetSuccessMessage = nil
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedEmail.isEmpty {
            resetEmail = trimmedEmail
        }
        emailPath.append(.forgotPassword)
    }

    func switchLandingMode(to mode: LandingMode) {
        guard !isBusy else { return }
        selectedLandingTab = mode
        resetTransientFormState()
    }

    func resetTransientFormState() {
        errorMessage = nil
        password = ""
        confirmPassword = ""
    }

    // MARK: - Email / Password Actions

    func loginWithEmail() async {
        guard !isBusy else { return }
        errorMessage = nil

        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, AuthValidation.isValidEmail(trimmedEmail) else {
            fail("Please enter a valid email address.")
            return
        }
        guard !password.isEmpty else {
            fail("Please enter your password.")
            return
        }

        activeMethod = .emailLogin
        defer { activeMethod = nil }

        do {
            try await manager.signInWithEmail(email: trimmedEmail, password: password)
            clearSensitiveFields()
            emailPath.removeAll()
        } catch {
            fail(error.localizedDescription)
        }
    }

    func signUpWithEmail() async {
        guard !isBusy else { return }
        errorMessage = nil

        let trimmedName = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedName.isEmpty else {
            fail("Please enter your full name.")
            return
        }
        guard !trimmedEmail.isEmpty, AuthValidation.isValidEmail(trimmedEmail) else {
            fail("Please enter a valid email address.")
            return
        }
        if let policyError = AuthValidation.validatePassword(password) {
            fail(policyError)
            return
        }
        guard password == confirmPassword else {
            fail("Passwords do not match.")
            return
        }

        activeMethod = .emailSignUp
        defer { activeMethod = nil }

        do {
            try await manager.registerWithEmail(
                fullName: trimmedName,
                email: trimmedEmail,
                password: password
            )
            clearSensitiveFields()
            emailPath.removeAll()
        } catch {
            fail(error.localizedDescription)
        }
    }

    // MARK: - Firebase Password Reset

    func sendPasswordReset() async {
        guard !isSendingReset else { return }
        resetErrorMessage = nil
        resetSuccessMessage = nil

        let trimmedEmail = resetEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty else {
            Haptics.warning()
            resetErrorMessage = "Please enter your registered email address."
            return
        }
        guard AuthValidation.isValidEmail(trimmedEmail) else {
            Haptics.warning()
            resetErrorMessage = "Please enter a valid email address."
            return
        }

        isSendingReset = true
        defer { isSendingReset = false }

        do {
            try await manager.sendPasswordReset(email: trimmedEmail)
            resetSuccessMessage = "Password reset instructions have been sent to \(trimmedEmail). Please check your Gmail inbox."
            Haptics.success()
        } catch {
            Haptics.warning()
            resetErrorMessage = error.localizedDescription
        }
    }

    func openGmailApp() {
        if let gmailURL = URL(string: "googlegmail://"), UIApplication.shared.canOpenURL(gmailURL) {
            UIApplication.shared.open(gmailURL)
        } else if let webURL = URL(string: "https://mail.google.com") {
            UIApplication.shared.open(webURL)
        }
    }

    // MARK: - Biometric Unlock

    func autoPromptBiometricsIfNeeded() async {
        guard manager.isAuthenticated,
              !manager.isUnlocked,
              !hasAutoPromptedBiometrics,
              UIApplication.shared.applicationState == .active else {
            return
        }
        hasAutoPromptedBiometrics = true
        await unlockWithBiometrics()
    }

    func unlockWithBiometrics() async {
        guard !isBusy else { return }
        errorMessage = nil
        activeMethod = .biometric
        defer { activeMethod = nil }

        let result = await manager.unlockWithBiometrics()
        switch result {
        case .success:
            hasAutoPromptedBiometrics = false
        case .cancelled:
            break
        case .failed(let message):
            fail(message)
        }
    }

    func signOut() {
        hasAutoPromptedBiometrics = false
        clearSensitiveFields()
        emailPath.removeAll()
        manager.signOut()
    }

    // MARK: - Helpers

    private func clearSensitiveFields() {
        password = ""
        confirmPassword = ""
        errorMessage = nil
    }

    private func fail(_ message: String) {
        Haptics.warning()
        errorMessage = message
    }
}
