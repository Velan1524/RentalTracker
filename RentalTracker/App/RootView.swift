//
//  RootView.swift
//  RentalTracker
//
//  Owns the app-wide state (authentication + property store) and decides
//  whether to show the auth/lock screen or the main tab interface.
//

import SwiftUI
import UIKit

struct RootView: View {
    @ObservedObject var authenticationManager: AuthenticationManager
    @StateObject private var store = PropertyStore()

    var body: some View {
        ZStack {
            if authenticationManager.isRestoringSession {
                sessionRestoreSplash
                    .transition(.opacity)
            } else if authenticationManager.isAuthenticated && authenticationManager.isUnlocked {
                MainTabView(
                    store: store,
                    userProfile: authenticationManager.currentUserProfile,
                    onLock: authenticationManager.lock,
                    onSignOut: authenticationManager.signOut
                )
                .transition(.opacity)
            } else {
                AuthView(manager: authenticationManager)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: authenticationManager.isAuthenticated)
        .animation(.easeInOut(duration: 0.3), value: authenticationManager.isUnlocked)
        .animation(.easeInOut(duration: 0.25), value: authenticationManager.isRestoringSession)
        // Re-lock whenever the app is sent to the background.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            authenticationManager.lock()
        }
    }

    private var sessionRestoreSplash: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.13, blue: 0.55), Theme.primary, Theme.secondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "key.horizontal.fill")
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 84, height: 84)
                    .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                ProgressView()
                    .tint(.white)
            }
        }
    }
}
