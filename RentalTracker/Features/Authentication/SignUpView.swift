//
//  SignUpView.swift
//  RentalTracker
//
//  Account registration screen using Firebase Email/Password authentication.
//

import SwiftUI

struct SignUpView: View {
    @ObservedObject var viewModel: AuthenticationViewModel
    @ObservedObject var manager: AuthenticationManager
    @State private var showPassword = false
    @State private var showConfirmPassword = false
    @FocusState private var focusedField: Field?

    private enum Field {
        case fullName
        case email
        case password
        case confirmPassword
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
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .tint(.white)
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.badge.plus.fill")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.35), lineWidth: 1)
                )

            Text("Create Account")
                .font(.system(.title, design: .rounded).weight(.bold))
                .foregroundStyle(.white)

            Text("Create your account to securely manage properties, tenants, and leases.")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.86))
                .multilineTextAlignment(.center)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            inputContainer(symbolName: "person.fill") {
                TextField("Full Name", text: $viewModel.fullName)
                    .textContentType(.name)
                    .textInputAutocapitalization(.words)
                    .focused($focusedField, equals: .fullName)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .email }
            }

            inputContainer(symbolName: "envelope.fill") {
                TextField("Email Address", text: $viewModel.email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .password }
            }

            inputContainer(symbolName: "lock.fill") {
                Group {
                    if showPassword {
                        TextField("Password", text: $viewModel.password)
                    } else {
                        SecureField("Password", text: $viewModel.password)
                    }
                }
                .textContentType(.newPassword)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .password)
                .submitLabel(.next)
                .onSubmit { focusedField = .confirmPassword }

                Button {
                    showPassword.toggle()
                } label: {
                    Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(showPassword ? "Hide password" : "Show password")
            }

            inputContainer(symbolName: "lock.rotation") {
                Group {
                    if showConfirmPassword {
                        TextField("Confirm Password", text: $viewModel.confirmPassword)
                    } else {
                        SecureField("Confirm Password", text: $viewModel.confirmPassword)
                    }
                }
                .textContentType(.newPassword)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .confirmPassword)
                .submitLabel(.go)
                .onSubmit {
                    focusedField = nil
                    Task { await viewModel.signUpWithEmail() }
                }

                Button {
                    showConfirmPassword.toggle()
                } label: {
                    Image(systemName: showConfirmPassword ? "eye.slash.fill" : "eye.fill")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(showConfirmPassword ? "Hide confirm password" : "Show confirm password")
            }

            VStack(alignment: .leading, spacing: 5) {
                ForEach(AuthValidation.passwordRequirements(for: viewModel.password)) { req in
                    Label(req.title, systemImage: req.isMet ? "checkmark.circle.fill" : "circle")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(req.isMet ? OccupancyStatus.occupied.color : .secondary)
                }

                if !viewModel.confirmPassword.isEmpty {
                    let matches = viewModel.password == viewModel.confirmPassword
                    Label(
                        matches ? "Passwords match" : "Passwords do not match",
                        systemImage: matches ? "checkmark.circle.fill" : "xmark.circle.fill"
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(matches ? OccupancyStatus.occupied.color : .red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if manager.canUseBiometrics {
                Toggle(isOn: $manager.enableBiometricsOnSignIn) {
                    Label("Enable \(manager.biometricKind.title) unlock", systemImage: manager.biometricKind.symbolName)
                        .font(.subheadline.weight(.medium))
                }
                .tint(Theme.primary)
            }

            if let errorMessage = viewModel.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.red)
            }

            Button {
                focusedField = nil
                Task { await viewModel.signUpWithEmail() }
            } label: {
                HStack(spacing: 10) {
                    if viewModel.activeMethod == .emailSignUp {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(viewModel.activeMethod == .emailSignUp ? "Creating Account..." : "Create Account")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(viewModel.isBusy)
            .padding(.top, 4)

            HStack(spacing: 4) {
                Text("Already have an account?")
                    .foregroundStyle(.secondary)
                Button("Login") {
                    focusedField = nil
                    viewModel.navigateToLogin()
                }
                .fontWeight(.semibold)
                .tint(Theme.primary)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func inputContainer<Content: View>(symbolName: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbolName)
                .foregroundStyle(.secondary)
                .frame(width: 22)
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(
            Color(.tertiarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }
}
