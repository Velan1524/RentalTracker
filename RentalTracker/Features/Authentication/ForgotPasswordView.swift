//
//  ForgotPasswordView.swift
//  RentalTracker
//
//  Sends Firebase password reset emails and allows opening Gmail
//  or returning to Login.
//

import SwiftUI

struct ForgotPasswordView: View {
    @ObservedObject var viewModel: AuthenticationViewModel
    @FocusState private var isEmailFocused: Bool
    @Environment(\.dismiss) private var dismiss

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
                .padding(.top, 24)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .tint(.white)
    }

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "envelope.badge.shield.half.filled")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 80, height: 80)
                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.35), lineWidth: 1)
                )

            Text("Forgot Password?")
                .font(.system(.title, design: .rounded).weight(.bold))
                .foregroundStyle(.white)

            Text("Enter your registered email address. Firebase will send a secure password reset link to your inbox.")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.88))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Registered Email Address")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    Image(systemName: "envelope.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 22)
                    TextField("name@gmail.com", text: $viewModel.resetEmail)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($isEmailFocused)
                        .submitLabel(.send)
                        .onSubmit {
                            isEmailFocused = false
                            Task { await viewModel.sendPasswordReset() }
                        }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .background(
                    Color(.tertiarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
            }

            if let errorMessage = viewModel.resetErrorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.red)
            }

            if let successMessage = viewModel.resetSuccessMessage {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Reset Email Sent", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(OccupancyStatus.occupied.color)

                    Text(successMessage)
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        viewModel.openGmailApp()
                    } label: {
                        Label("Open Gmail", systemImage: "envelope.open.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Theme.primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .tint(Theme.primary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    OccupancyStatus.occupied.color.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
            }

            Button {
                isEmailFocused = false
                Task { await viewModel.sendPasswordReset() }
            } label: {
                HStack(spacing: 10) {
                    if viewModel.isSendingReset {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(viewModel.isSendingReset ? "Sending Reset Email..." : "Send Reset Link")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(viewModel.isSendingReset || viewModel.resetEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(viewModel.isSendingReset || viewModel.resetEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.65 : 1)

            Button("Back to Login") {
                dismiss()
            }
            .font(.subheadline.weight(.semibold))
            .tint(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}
