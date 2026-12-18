//
//  AuthView.swift
//  RentalTracker
//
//  Primary authentication gateway supporting Continue with Google,
//  Continue with Apple, inline Email & Password Login / Sign Up,
//  Forgot Password navigation, and Face ID / Touch ID unlock.
//

import SwiftUI
import UIKit

struct AuthView: View {
    @ObservedObject var manager: AuthenticationManager
    @StateObject private var viewModel: AuthenticationViewModel

    @State private var showPassword = false
    @State private var showConfirmPassword = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case fullName
        case email
        case password
        case confirmPassword
    }

    init(manager: AuthenticationManager) {
        self.manager = manager
        _viewModel = StateObject(wrappedValue: AuthenticationViewModel(manager: manager))
    }

    var body: some View {
        NavigationStack(path: $viewModel.emailPath) {
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.16, green: 0.13, blue: 0.55), Theme.primary, Theme.secondary],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        header
                        if manager.isAuthenticated && !manager.isUnlocked {
                            biometricUnlockCard
                        } else {
                            authOptionsCard
                        }
                    }
                    .padding(.horizontal, Theme.screenPadding)
                    .padding(.top, 28)
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationDestination(for: AuthenticationViewModel.EmailFlowRoute.self) { route in
                switch route {
                case .login:
                    LoginView(viewModel: viewModel, manager: manager)
                case .signUp:
                    SignUpView(viewModel: viewModel, manager: manager)
                case .forgotPassword:
                    ForgotPasswordView(viewModel: viewModel)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        focusedField = nil
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            .onChange(of: viewModel.selectedLandingTab) {
                focusedField = nil
                showPassword = false
                showConfirmPassword = false
                viewModel.resetTransientFormState()
            }
            .task {
                await viewModel.autoPromptBiometricsIfNeeded()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                Task { await viewModel.autoPromptBiometricsIfNeeded() }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "key.horizontal.fill")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.35), lineWidth: 1)
                )

            Text("Lease Tracker")
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .foregroundStyle(.white)

            Text("Rental properties & leases, organised")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.86))
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Unified Authentication Card

    private var authOptionsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(viewModel.selectedLandingTab == .login ? "Welcome Back" : "Create Account")
                    .font(.title2.weight(.bold))

                Text(
                    viewModel.selectedLandingTab == .login
                    ? "Sign in to manage your properties, tenants and rental finances."
                    : "Create your account to manage properties, tenants and rental finances."
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Picker("Authentication Mode", selection: $viewModel.selectedLandingTab) {
                ForEach(AuthenticationViewModel.LandingMode.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .disabled(viewModel.isBusy)

            VStack(spacing: 10) {
                googleSignInButton
                appleSignInButton
            }

            HStack(spacing: 12) {
                Rectangle()
                    .fill(Color(.separator).opacity(0.5))
                    .frame(height: 1)
                Text("or")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Rectangle()
                    .fill(Color(.separator).opacity(0.5))
                    .frame(height: 1)
            }
            .padding(.vertical, 2)

            if viewModel.selectedLandingTab == .login {
                loginForm
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            } else {
                signUpForm
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
        .animation(.easeInOut(duration: 0.22), value: viewModel.selectedLandingTab)
    }

    // MARK: - Inline Login Form

    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            emailInputField(submitLabel: .next) {
                focusedField = .password
            }

            passwordInputField(
                title: "Password",
                placeholder: "Enter your password",
                text: $viewModel.password,
                isVisible: $showPassword,
                field: .password,
                contentType: .password,
                submitLabel: .go
            ) {
                focusedField = nil
                Task { await viewModel.loginWithEmail() }
            }

            HStack {
                Spacer()
                Button("Forgot Password?") {
                    focusedField = nil
                    viewModel.navigateToForgotPassword()
                }
                .font(.subheadline.weight(.semibold))
                .tint(Theme.primary)
                .disabled(viewModel.isBusy)
            }

            biometricPreferenceToggle

            errorBanner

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
            .opacity(viewModel.isBusy && viewModel.activeMethod != .emailLogin ? 0.65 : 1)

            HStack(spacing: 4) {
                Text("Don't have an account?")
                    .foregroundStyle(.secondary)
                Button("Sign Up") {
                    focusedField = nil
                    Haptics.selection()
                    withAnimation(.easeInOut(duration: 0.22)) {
                        viewModel.switchLandingMode(to: .signUp)
                    }
                }
                .fontWeight(.semibold)
                .tint(Theme.primary)
                .disabled(viewModel.isBusy)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
        }
    }

    // MARK: - Inline Sign Up Form

    private var signUpForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            inputFieldGroup(
                title: "Full Name",
                symbolName: "person.fill",
                isFocused: focusedField == .fullName
            ) {
                TextField("Enter your full name", text: $viewModel.fullName)
                    .font(.subheadline)
                    .textContentType(.name)
                    .textInputAutocapitalization(.words)
                    .focused($focusedField, equals: .fullName)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .email }
            }

            emailInputField(submitLabel: .next) {
                focusedField = .password
            }

            passwordInputField(
                title: "Password",
                placeholder: "Enter your password",
                text: $viewModel.password,
                isVisible: $showPassword,
                field: .password,
                contentType: .newPassword,
                submitLabel: .next
            ) {
                focusedField = .confirmPassword
            }

            passwordInputField(
                title: "Confirm Password",
                placeholder: "Re-enter your password",
                text: $viewModel.confirmPassword,
                isVisible: $showConfirmPassword,
                field: .confirmPassword,
                contentType: .newPassword,
                submitLabel: .go
            ) {
                focusedField = nil
                Task { await viewModel.signUpWithEmail() }
            }

            if !viewModel.password.isEmpty || !viewModel.confirmPassword.isEmpty {
                passwordRequirementsCard
            }

            biometricPreferenceToggle

            errorBanner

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
            .opacity(viewModel.isBusy && viewModel.activeMethod != .emailSignUp ? 0.65 : 1)

            HStack(spacing: 4) {
                Text("Already have an account?")
                    .foregroundStyle(.secondary)
                Button("Login") {
                    focusedField = nil
                    Haptics.selection()
                    withAnimation(.easeInOut(duration: 0.22)) {
                        viewModel.switchLandingMode(to: .login)
                    }
                }
                .fontWeight(.semibold)
                .tint(Theme.primary)
                .disabled(viewModel.isBusy)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
        }
    }

    // MARK: - Reusable Input Fields

    private func emailInputField(submitLabel: SubmitLabel, onSubmit: @escaping () -> Void) -> some View {
        inputFieldGroup(
            title: "Email Address",
            symbolName: "envelope.fill",
            isFocused: focusedField == .email
        ) {
            TextField("Enter your email address", text: $viewModel.email)
                .font(.subheadline)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .email)
                .submitLabel(submitLabel)
                .onSubmit(onSubmit)
        }
    }

    private func passwordInputField(
        title: String,
        placeholder: String,
        text: Binding<String>,
        isVisible: Binding<Bool>,
        field: Field,
        contentType: UITextContentType,
        submitLabel: SubmitLabel,
        onSubmit: @escaping () -> Void
    ) -> some View {
        inputFieldGroup(
            title: title,
            symbolName: field == .confirmPassword ? "lock.rotation" : "lock.fill",
            isFocused: focusedField == field
        ) {
            Group {
                if isVisible.wrappedValue {
                    TextField(placeholder, text: text)
                } else {
                    SecureField(placeholder, text: text)
                }
            }
            .font(.subheadline)
            .textContentType(contentType)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focusedField, equals: field)
            .submitLabel(submitLabel)
            .onSubmit(onSubmit)

            Button {
                isVisible.wrappedValue.toggle()
            } label: {
                Image(systemName: isVisible.wrappedValue ? "eye.slash.fill" : "eye.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isVisible.wrappedValue ? "Hide \(title.lowercased())" : "Show \(title.lowercased())")
        }
    }

    private func inputFieldGroup<Content: View>(
        title: String,
        symbolName: String,
        isFocused: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Image(systemName: symbolName)
                    .font(.subheadline)
                    .foregroundStyle(isFocused ? Theme.primary : .secondary)
                    .frame(width: 20)

                content()
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background(
                Color(.tertiarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        isFocused ? Theme.primary.opacity(0.6) : Color(.separator).opacity(0.45),
                        lineWidth: isFocused ? 1.4 : 1
                    )
            )
            .shadow(
                color: Color.black.opacity(isFocused ? 0.06 : 0.02),
                radius: isFocused ? 6 : 3,
                x: 0,
                y: 2
            )
        }
    }

    private var passwordRequirementsCard: some View {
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
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(.tertiarySystemGroupedBackground).opacity(0.75),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    @ViewBuilder
    private var biometricPreferenceToggle: some View {
        if manager.canUseBiometrics {
            Toggle(isOn: $manager.enableBiometricsOnSignIn) {
                Label("Enable \(manager.biometricKind.title) unlock", systemImage: manager.biometricKind.symbolName)
                    .font(.subheadline.weight(.medium))
            }
            .tint(Theme.primary)
            .disabled(viewModel.isBusy)
        }
    }

    @ViewBuilder
    private var errorBanner: some View {
        if let errorMessage = viewModel.errorMessage {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.red)
                    .padding(.top, 1)
                Text(errorMessage)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.red.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.red.opacity(0.25), lineWidth: 1)
            )
        }
    }

    // MARK: - Branded Provider Buttons

    private var googleSignInButton: some View {
        Button {
            focusedField = nil
            Task { await viewModel.continueWithGoogle() }
        } label: {
            HStack(spacing: 12) {
                if viewModel.activeMethod == .google {
                    ProgressView()
                } else {
                    GoogleGLogo()
                        .frame(width: 20, height: 20)
                }
                Text(viewModel.activeMethod == .google ? "Connecting to Google..." : "Continue with Google")
                    .font(.headline)
                    .foregroundStyle(Color.primary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                Color(.systemBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color(.separator).opacity(0.75), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isBusy)
        .opacity(viewModel.isBusy && viewModel.activeMethod != .google ? 0.65 : 1)
    }

    private var appleSignInButton: some View {
        Button {
            focusedField = nil
            Task { await viewModel.continueWithApple() }
        } label: {
            HStack(spacing: 10) {
                if viewModel.activeMethod == .apple {
                    ProgressView()
                        .tint(Color(.systemBackground))
                } else {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 18, weight: .semibold))
                }
                Text(viewModel.activeMethod == .apple ? "Connecting to Apple..." : "Continue with Apple")
                    .font(.headline)
            }
            .foregroundStyle(Color(.systemBackground))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                Color(.label),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isBusy)
        .opacity(viewModel.isBusy && viewModel.activeMethod != .apple ? 0.65 : 1)
    }

    // MARK: - Biometric Unlock Card (Restored Session)

    private var biometricUnlockCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Welcome Back")
                    .font(.title2.weight(.bold))

                if let profile = manager.currentUserProfile {
                    Text(profile.fullName.isEmpty ? profile.email : "\(profile.fullName) (\(profile.email))")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Unlock with \(manager.biometricKind.title) to continue.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                Task { await viewModel.unlockWithBiometrics() }
            } label: {
                HStack(spacing: 10) {
                    if viewModel.activeMethod == .biometric {
                        ProgressView()
                            .tint(.white)
                    }
                    Label("Unlock with \(manager.biometricKind.title)", systemImage: manager.biometricKind.symbolName)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(viewModel.isBusy)

            Button("Sign Out & Switch Account") {
                viewModel.signOut()
            }
            .font(.subheadline.weight(.semibold))
            .tint(Theme.primary)
            .frame(maxWidth: .infinity)

            errorBanner
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}

// MARK: - Official Google "G" Mark

private struct GoogleGLogo: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let center = CGPoint(x: w / 2, y: h / 2)
            let radius = min(w, h) * 0.40
            let lineWidth = min(w, h) * 0.20

            func arc(start: Double, end: Double, color: Color) {
                var path = Path()
                path.addArc(
                    center: center,
                    radius: radius,
                    startAngle: .degrees(start),
                    endAngle: .degrees(end),
                    clockwise: false
                )
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
            }

            arc(start: -45, end: 42, color: Color(red: 0.26, green: 0.52, blue: 0.96))   // Blue
            arc(start: 42, end: 145, color: Color(red: 0.20, green: 0.66, blue: 0.33))  // Green
            arc(start: 145, end: 215, color: Color(red: 0.98, green: 0.74, blue: 0.02)) // Yellow
            arc(start: 215, end: 315, color: Color(red: 0.92, green: 0.26, blue: 0.21)) // Red

            var bar = Path()
            bar.move(to: CGPoint(x: center.x, y: center.y))
            bar.addLine(to: CGPoint(x: center.x + radius + lineWidth * 0.45, y: center.y))
            context.stroke(bar, with: .color(Color(red: 0.26, green: 0.52, blue: 0.96)), style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
        }
        .accessibilityHidden(true)
    }
}
