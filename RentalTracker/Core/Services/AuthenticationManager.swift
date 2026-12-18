//
//  AuthenticationManager.swift
//  RentalTracker
//
//  Single source of truth for Firebase Authentication session state,
//  profile synchronization, and Face ID / Touch ID app lock.
//

import Foundation
import FirebaseAuth

@MainActor
final class AuthenticationManager: ObservableObject {
    @Published private(set) var isAuthenticated = false
    @Published private(set) var isUnlocked = false
    @Published private(set) var isRestoringSession = true
    @Published private(set) var currentUserProfile: UserProfile?
    @Published private(set) var biometricKind: BiometricKind
    @Published var enableBiometricsOnSignIn = true

    private let firebaseAuth: FirebaseAuthService
    private let googleSignIn: GoogleSignInManager
    private let appleSignIn: AppleSignInManager
    private let biometrics: BiometricService
    private let keychain: KeychainStore
    private let profileService: UserProfileService

    private var authStateHandle: AuthStateDidChangeListenerHandle?
    private var isInteractiveSignIn = false
    private var pendingAppleName: String?

    init(
        firebaseAuth: FirebaseAuthService = FirebaseAuthService(),
        googleSignIn: GoogleSignInManager? = nil,
        appleSignIn: AppleSignInManager? = nil,
        biometrics: BiometricService = BiometricService(),
        keychain: KeychainStore = KeychainStore(),
        profileService: UserProfileService = UserProfileService()
    ) {
        self.firebaseAuth = firebaseAuth
        self.googleSignIn = googleSignIn ?? GoogleSignInManager(authService: firebaseAuth)
        self.appleSignIn = appleSignIn ?? AppleSignInManager(keychain: keychain)
        self.biometrics = biometrics
        self.keychain = keychain
        self.profileService = profileService
        self.biometricKind = biometrics.availableKind()

        FirebaseAuthService.configureIfNeeded()
        observeFirebaseSession()
    }

    deinit {
        if let handle = authStateHandle {
            Auth.auth().removeStateDidChangeListener(handle)
        }
    }

    var canUseBiometrics: Bool {
        biometricKind != .none
    }

    var isBiometricUnlockEnabled: Bool {
        guard canUseBiometrics, let uid = currentUserProfile?.firebaseUID ?? firebaseAuth.currentUser?.uid else {
            return false
        }
        return keychain.isBiometricEnabled(for: uid)
    }

    var lastEmail: String {
        currentUserProfile?.email ?? keychain.lastEmail ?? ""
    }

    // MARK: - Sign-in methods

    func signInWithGoogle() async throws {
        isInteractiveSignIn = true
        defer { isInteractiveSignIn = false }

        let payload = try await googleSignIn.signIn()
        let user = try await firebaseAuth.signIn(with: payload.credential)
        await finalizeInteractiveSignIn(
            user: user,
            overrideName: payload.fullName,
            overrideEmail: payload.email,
            provider: .google,
            overrideImageURL: payload.profileImageURL
        )
    }

    func signInWithApple() async throws {
        isInteractiveSignIn = true
        defer { isInteractiveSignIn = false }

        let payload = try await appleSignIn.signIn()
        pendingAppleName = payload.fullName
        let user = try await firebaseAuth.signIn(with: payload.credential)
        if let name = payload.fullName {
            await firebaseAuth.updateDisplayNameIfEmpty(name, for: user)
        }
        await finalizeInteractiveSignIn(
            user: user,
            overrideName: payload.fullName,
            overrideEmail: payload.email,
            provider: .apple,
            overrideImageURL: nil
        )
        pendingAppleName = nil
    }

    func signInWithEmail(email: String, password: String) async throws {
        isInteractiveSignIn = true
        defer { isInteractiveSignIn = false }

        let user = try await firebaseAuth.signIn(email: email, password: password)
        await finalizeInteractiveSignIn(
            user: user,
            overrideName: user.displayName,
            overrideEmail: user.email ?? email,
            provider: .password,
            overrideImageURL: user.photoURL?.absoluteString
        )
    }

    func registerWithEmail(fullName: String, email: String, password: String) async throws {
        isInteractiveSignIn = true
        defer { isInteractiveSignIn = false }

        let user = try await firebaseAuth.createUser(fullName: fullName, email: email, password: password)
        await finalizeInteractiveSignIn(
            user: user,
            overrideName: fullName,
            overrideEmail: user.email ?? email,
            provider: .password,
            overrideImageURL: user.photoURL?.absoluteString
        )
    }

    func sendPasswordReset(email: String) async throws {
        try await firebaseAuth.sendPasswordReset(email: email)
    }

    // MARK: - Biometrics, locking & sign out

    func unlockWithBiometrics() async -> BiometricResult {
        guard isAuthenticated else {
            return .failed("Please sign in to your account first.")
        }

        let result = await biometrics.authenticate(
            reason: "Unlock to view your rental properties and leases."
        )
        if case .success = result {
            isUnlocked = true
            Haptics.success()
        }
        return result
    }

    func setBiometricPreference(_ enabled: Bool) {
        enableBiometricsOnSignIn = enabled
        if let uid = currentUserProfile?.firebaseUID ?? firebaseAuth.currentUser?.uid {
            keychain.setBiometricEnabled(enabled && canUseBiometrics, for: uid)
        }
    }

    func lock() {
        guard isAuthenticated, isUnlocked else { return }
        biometricKind = biometrics.availableKind()

        if canUseBiometrics && isBiometricUnlockEnabled {
            isUnlocked = false
        } else {
            // If biometrics aren't enabled on this device, require re-authentication when locking.
            signOut()
        }
    }

    func signOut() {
        try? firebaseAuth.signOut()
        googleSignIn.signOut()
        keychain.clearActiveSession()
        currentUserProfile = nil
        isAuthenticated = false
        isUnlocked = false
    }

    // MARK: - Firebase Auth State Listener

    private func observeFirebaseSession() {
        authStateHandle = firebaseAuth.addStateDidChangeListener { [weak self] user in
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.handleAuthStateChange(user: user)
            }
        }
    }

    private func handleAuthStateChange(user: User?) async {
        biometricKind = biometrics.availableKind()

        guard let user else {
            isAuthenticated = false
            isUnlocked = false
            currentUserProfile = nil
            isRestoringSession = false
            return
        }

        let provider = firebaseAuth.providerType(for: user)
        if let cached = profileService.cachedProfile(for: user.uid) {
            currentUserProfile = cached
        }

        isAuthenticated = true

        if isRestoringSession && !isInteractiveSignIn {
            // Restoring an existing Firebase session on app launch:
            // require Face ID / Touch ID if enabled; otherwise grant direct restored access.
            let requiresBiometricUnlock = canUseBiometrics && keychain.isBiometricEnabled(for: user.uid)
            isUnlocked = !requiresBiometricUnlock
        }

        let token = await firebaseAuth.idToken(for: user)
        let synced = await profileService.upsertAndSyncProfile(
            firebaseUID: user.uid,
            fullName: user.displayName ?? pendingAppleName,
            email: user.email,
            authProvider: provider,
            profileImageURL: user.photoURL?.absoluteString,
            creationDate: user.metadata.creationDate,
            firebaseIDToken: token
        )
        currentUserProfile = synced
        isRestoringSession = false
    }

    private func finalizeInteractiveSignIn(
        user: User,
        overrideName: String?,
        overrideEmail: String?,
        provider: AuthProviderType,
        overrideImageURL: String?
    ) async {
        biometricKind = biometrics.availableKind()
        keychain.setBiometricEnabled(canUseBiometrics && enableBiometricsOnSignIn, for: user.uid)

        let token = await firebaseAuth.idToken(for: user)
        let profile = await profileService.upsertAndSyncProfile(
            firebaseUID: user.uid,
            fullName: overrideName ?? user.displayName,
            email: overrideEmail ?? user.email,
            authProvider: provider,
            profileImageURL: overrideImageURL ?? user.photoURL?.absoluteString,
            creationDate: user.metadata.creationDate,
            firebaseIDToken: token
        )
        currentUserProfile = profile
        isAuthenticated = true
        isUnlocked = true
        isRestoringSession = false
        Haptics.success()
    }
}
