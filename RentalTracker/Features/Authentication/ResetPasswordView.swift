//
//  ResetPasswordView.swift
//  RentalTracker
//
//  Deep-link destination screen where the user sets a new password
//  using a single-use reset token from Gmail.
//

import SwiftUI

struct ResetPasswordView: View {
    @StateObject private var viewModel: PasswordResetViewModel
    @State private var showNewPassword = false
    @State private var showConfirmPassword = false
    @FocusState private var focusedField: Field?

    let onBackToLogin: () -> Void
    let onPasswordResetCompleted: () -> Void

    private enum Field {
        case newPassword
        case confirmPassword
    }

    init(
        token: String,
        authService: AuthenticationServing = AuthenticationService(),
        onPasswordResetCompleted: @escaping () -> Void,
        onBackToLogin: @escaping () -> Void
    ) {
        _viewModel = StateObject(
            wrappedValue: PasswordResetViewModel(token: token, authService: authService)
        )
        self.onPasswordResetCompleted = onPasswordResetCompleted
        self.onBackToLogin = onBackToLogin
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.13, blue: 0.55), Theme.primary, Theme.secondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    header
                    card
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, 36)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .task {
            await viewModel.verifyTokenOnAppear()
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: viewModel.isResetComplete ? "checkmark.shield.fill" : "lock.rotation")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 80, height: 80)
                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.35), lineWidth: 1)
                )

            Text("Create New Password")
                .font(.system(.title, design: .rounded).weight(.bold))
                .foregroundStyle(Color.white)

            Text("Choose a strong password to protect your rental properties and leases.")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.88))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
        }
    }

    // MARK: - Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 16) {
            if viewModel.isVerifyingToken {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Verifying reset link...")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 24)
            } else if viewModel.isResetComplete {
                successContent
            } else if viewModel.isTokenInvalidOrExpired {
                invalidTokenContent
            } else {
                formContent
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var formContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            passwordField(
                title: "New Password",
                placeholder: "Enter new password",
                text: $viewModel.newPassword,
                isRevealed: $showNewPassword,
                field: .newPassword,
                submitLabel: .next
            ) {
                focusedField = .confirmPassword
            }

            passwordField(
                title: "Confirm New Password",
                placeholder: "Re-enter new password",
                text: $viewModel.confirmPassword,
                isRevealed: $showConfirmPassword,
                field: .confirmPassword,
                submitLabel: .go
            ) {
                focusedField = nil
                Task {
                    if await viewModel.submitNewPassword() {
                        onPasswordResetCompleted()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                ForEach(viewModel.passwordRequirements) { item in
                    Label(
                        item.title,
                        systemImage: item.isMet ? "checkmark.circle.fill" : "circle"
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(item.isMet ? OccupancyStatus.occupied.color : .secondary)
                }

                if !viewModel.confirmPassword.isEmpty {
                    Label(
                        viewModel.passwordsMatch ? "Passwords match" : "Passwords do not match",
                        systemImage: viewModel.passwordsMatch ? "checkmark.circle.fill" : "xmark.circle.fill"
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(viewModel.passwordsMatch ? OccupancyStatus.occupied.color : .red)
                }
            }
            .padding(.top, 2)

            if let resetError = viewModel.resetError {
                Label(resetError, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.red)
            }

            Button {
                focusedField = nil
                Task {
                    if await viewModel.submitNewPassword() {
                        onPasswordResetCompleted()
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    if viewModel.isResettingPassword {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(viewModel.isResettingPassword ? "Updating Password..." : "Reset Password")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!viewModel.canSubmitNewPassword)
            .opacity(viewModel.canSubmitNewPassword ? 1 : 0.65)
            .padding(.top, 4)

            Button("Cancel") {
                onBackToLogin()
            }
            .font(.subheadline.weight(.semibold))
            .tint(.secondary)
            .frame(maxWidth: .infinity)
        }
    }

    private var invalidTokenContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Reset Link Unavailable", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(Color.red)

            Text(viewModel.tokenStatusError ?? "This password reset link is invalid, expired, or has already been used.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button("Back to Login") {
                onBackToLogin()
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }

    private var successContent: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 46))
                .foregroundStyle(OccupancyStatus.occupied.color)

            Text(viewModel.resetSuccessMessage ?? "Your password has been successfully reset!")
                .font(.headline)
                .multilineTextAlignment(.center)

            Text("For your security, previous sessions and biometric unlock credentials were cleared. Please sign in with your new password.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Back to Login") {
                onBackToLogin()
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func passwordField(
        title: String,
        placeholder: String,
        text: Binding<String>,
        isRevealed: Binding<Bool>,
        field: Field,
        submitLabel: SubmitLabel,
        onSubmit: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.secondary)
                    .frame(width: 22)

                Group {
                    if isRevealed.wrappedValue {
                        TextField(placeholder, text: text)
                    } else {
                        SecureField(placeholder, text: text)
                    }
                }
                .textContentType(.newPassword)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: field)
                .submitLabel(submitLabel)
                .onSubmit(onSubmit)

                Button {
                    isRevealed.wrappedValue.toggle()
                } label: {
                    Image(systemName: isRevealed.wrappedValue ? "eye.slash.fill" : "eye.fill")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(isRevealed.wrappedValue ? "Hide password" : "Show password")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .background(
                Color(.tertiarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
        }
    }
}
