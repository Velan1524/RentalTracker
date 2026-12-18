//
//  LoginView.swift
//  RentalTracker
//
//  Email and Password sign-in screen integrated with FirebaseAuth.
//

import SwiftUI

struct LoginView: View {
    @ObservedObject var viewModel: AuthenticationViewModel
    @ObservedObject var manager: AuthenticationManager
    @State private var showPassword = false
    @FocusState private var focusedField: Field?

    private enum Field {
        case email
        case password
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
                .padding(.top, 20)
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
            Image(systemName: "envelope.fill")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.35), lineWidth: 1)
                )

            Text("Sign In with Email")
                .font(.system(.title, design: .rounded).weight(.bold))
                .foregroundStyle(.white)

            Text("Enter your email address and password to access your portfolio.")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.86))
                .multilineTextAlignment(.center)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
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
                .textContentType(.password)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .password)
                .submitLabel(.go)
                .onSubmit {
                    focusedField = nil
                    Task { await viewModel.loginWithEmail() }
                }

                Button {
                    showPassword.toggle()
                } label: {
                    Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(showPassword ? "Hide password" : "Show password")
            }

            HStack {
                Spacer()
                Button("Forgot Password?") {
                    focusedField = nil
                    viewModel.navigateToForgotPassword()
                }
                .font(.subheadline.weight(.semibold))
                .tint(Theme.primary)
            }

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
                Task { await viewModel.loginWithEmail() }
            } label: {
                HStack(spacing: 10) {
                    if viewModel.activeMethod == .emailLogin {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(viewModel.activeMethod == .emailLogin ? "Signing In..." : "Login")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(viewModel.isBusy)
            .padding(.top, 4)

            HStack(spacing: 4) {
                Text("Don't have an account?")
                    .foregroundStyle(.secondary)
                Button("Create Account") {
                    focusedField = nil
                    viewModel.navigateToSignUp()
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
