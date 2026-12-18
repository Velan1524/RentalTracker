//
//  PasswordResetViewModel.swift
//  RentalTracker
//
//  ViewModel driving both the Forgot Password request flow (with resend cooldown)
//  and the Reset Password confirmation flow.
//

import Foundation

@MainActor
final class PasswordResetViewModel: ObservableObject {
    // MARK: - Forgot Password state

    @Published var email = ""
    @Published private(set) var isRequestingReset = false
    @Published var forgotPasswordError: String?
    @Published private(set) var forgotPasswordSuccessMessage: String?
    @Published private(set) var resendCooldownSeconds = 0

    // MARK: - Reset Password state

    let token: String
    @Published var newPassword = ""
    @Published var confirmPassword = ""
    @Published private(set) var isVerifyingToken = false
    @Published private(set) var isTokenInvalidOrExpired = false
    @Published var tokenStatusError: String?
    @Published private(set) var isResettingPassword = false
    @Published var resetError: String?
    @Published private(set) var isResetComplete = false
    @Published private(set) var resetSuccessMessage: String?

    private let authService: AuthenticationServing
    private let cooldownDurationSeconds: Int
    private var cooldownTask: Task<Void, Never>?

    init(
        token: String = "",
        initialEmail: String = "",
        authService: AuthenticationServing = AuthenticationService(),
        cooldownDurationSeconds: Int = 60
    ) {
        self.token = token
        self.email = initialEmail
        self.authService = authService
        self.cooldownDurationSeconds = cooldownDurationSeconds
    }

    deinit {
        cooldownTask?.cancel()
    }

    // MARK: - Computed validation

    var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canSubmitForgotPassword: Bool {
        !trimmedEmail.isEmpty && AuthValidation.isValidEmail(trimmedEmail) && !isRequestingReset
    }

    var canResendEmail: Bool {
        !trimmedEmail.isEmpty && AuthValidation.isValidEmail(trimmedEmail) && !isRequestingReset && resendCooldownSeconds == 0
    }

    var passwordRequirements: [AuthValidation.PasswordRequirement] {
        AuthValidation.passwordRequirements(for: newPassword)
    }

    var passwordsMatch: Bool {
        !confirmPassword.isEmpty && newPassword == confirmPassword
    }

    var canSubmitNewPassword: Bool {
        !newPassword.isEmpty
            && !confirmPassword.isEmpty
            && AuthValidation.validatePassword(newPassword) == nil
            && passwordsMatch
            && !isResettingPassword
            && !isTokenInvalidOrExpired
            && !isVerifyingToken
    }

    // MARK: - Forgot Password actions

    func sendResetLink() async {
        forgotPasswordError = nil
        let targetEmail = trimmedEmail

        guard !targetEmail.isEmpty else {
            failForgotPassword("Please enter your registered email address.")
            return
        }
        guard AuthValidation.isValidEmail(targetEmail) else {
            failForgotPassword("Please enter a valid email address.")
            return
        }

        isRequestingReset = true
        defer { isRequestingReset = false }

        do {
            let message = try await authService.requestPasswordReset(email: targetEmail)
            forgotPasswordSuccessMessage = message
            startResendCooldown()
            Haptics.success()
        } catch {
            failForgotPassword(error.localizedDescription)
        }
    }

    func resendResetLink() async {
        guard resendCooldownSeconds == 0 else { return }
        await sendResetLink()
    }

    // MARK: - Reset Password actions

    func verifyTokenOnAppear() async {
        let cleanedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedToken.isEmpty else {
            isTokenInvalidOrExpired = true
            tokenStatusError = "This password reset link is missing a valid token."
            return
        }

        isVerifyingToken = true
        tokenStatusError = nil
        defer { isVerifyingToken = false }

        do {
            try await authService.verifyResetToken(cleanedToken)
            isTokenInvalidOrExpired = false
        } catch {
            isTokenInvalidOrExpired = true
            tokenStatusError = error.localizedDescription
            Haptics.warning()
        }
    }

    @discardableResult
    func submitNewPassword() async -> Bool {
        resetError = nil

        guard !newPassword.isEmpty, !confirmPassword.isEmpty else {
            failReset("Please enter and confirm your new password.")
            return false
        }
        if let policyError = AuthValidation.validatePassword(newPassword) {
            failReset(policyError)
            return false
        }
        guard newPassword == confirmPassword else {
            failReset("New password and confirm password do not match.")
            return false
        }

        isResettingPassword = true
        defer { isResettingPassword = false }

        do {
            let message = try await authService.resetPassword(token: token, newPassword: newPassword)
            newPassword = ""
            confirmPassword = ""
            resetSuccessMessage = message
            isResetComplete = true
            Haptics.success()
            return true
        } catch {
            if let authError = error as? AuthServiceError,
               case .serverError(400, let detail) = authError,
               detail.localizedCaseInsensitiveContains("expired") || detail.localizedCaseInsensitiveContains("used") || detail.localizedCaseInsensitiveContains("invalid") {
                isTokenInvalidOrExpired = true
                tokenStatusError = detail
            }
            failReset(error.localizedDescription)
            return false
        }
    }

    // MARK: - Helpers

    private func startResendCooldown() {
        cooldownTask?.cancel()
        resendCooldownSeconds = cooldownDurationSeconds
        cooldownTask = Task { [weak self] in
            while let self, !Task.isCancelled, self.resendCooldownSeconds > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                if self.resendCooldownSeconds > 0 {
                    self.resendCooldownSeconds -= 1
                }
            }
        }
    }

    private func failForgotPassword(_ message: String) {
        Haptics.warning()
        forgotPasswordError = message
    }

    private func failReset(_ message: String) {
        Haptics.warning()
        resetError = message
    }
}
