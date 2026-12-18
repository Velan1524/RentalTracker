//
//  RentalTrackerApp.swift
//  RentalTracker
//
//  App entry point. Configures Firebase on launch, handles Google Sign-In
//  redirect URLs, and composes `RootView`.
//

import SwiftUI
import FirebaseCore
import GoogleSignIn

@main
struct RentalTrackerApp: App {
    @StateObject private var authenticationManager: AuthenticationManager

    init() {
        FirebaseAuthService.configureIfNeeded()
        _authenticationManager = StateObject(wrappedValue: AuthenticationManager())
    }

    var body: some Scene {
        WindowGroup {
            RootView(authenticationManager: authenticationManager)
                .onOpenURL { url in
                    _ = GIDSignIn.sharedInstance.handle(url)
                }
        }
    }
}
