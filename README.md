# Lease Tracker – Rental Property & Lease Tracker (Project #26)

SwiftUI + MVVM iPhone app (portrait only, iOS 16+). Open `RentalTracker.xcodeproj` in **Xcode 16 or later**,
pick an iPhone simulator (or your device) and press **Run**.

## Authentication & Security Features
1. **Firebase Authentication** (`lease-tracker-4529b`, Bundle ID `com.company.leaseTracker`)
   - **Continue with Google** via `GoogleSignIn` + `FirebaseAuth` (`GoogleAuthProvider`)
   - **Continue with Apple** via `AuthenticationServices` (`ASAuthorizationAppleIDProvider`, CSPRNG SHA-256 nonce, `OAuthProvider.appleCredential`, Private Relay & first-sign-in name persistence)
   - **Email & Password** Sign In, Sign Up (Full Name, Email, Password policy, Confirm Password), and **Forgot Password** (`Auth.auth().sendPasswordReset(withEmail:)`)
2. **Session & Biometric Lock**: Firebase Auth session restoration on launch, Keychain-backed user profile storage (`UserProfile`), and Face ID / Touch ID lock (`BiometricService`)
3. **Backend Profile Sync (`backend/`)**: FastAPI + SQLite endpoint `POST /api/users/firebase-sync` syncing `firebase_uid`, `full_name`, `email`, `auth_provider`, `profile_image_url`, and `created_at` without duplicate records

## Features
1. Dashboard – total properties, active leases, vacant / notice counts, income, upcoming rent due, recently added, account/sign-out menu, lock toggle
2. Property list with cards, swipe to edit / delete
3. Add / Edit / Delete property & lease
4. Search by name / location, filter by category and by status
5. Occupancy status: Occupied, Vacant, Notice Period

## Architecture
```
RentalTracker/
├── App/                 RentalTrackerApp, RootView, MainTabView
├── Core/
│   ├── Models/          Property, PropertyCategory, OccupancyStatus, UserProfile
│   ├── Services/        AuthenticationManager, FirebaseAuthService, GoogleSignInManager,
│   │                    AppleSignInManager, UserProfileService, KeychainStore,
│   │                    BiometricService, PropertyStore, PropertyRepository, SampleData
│   ├── Design/          Theme, cards, badges, chips, background
│   └── Utilities/       AuthValidation, Formatters, Haptics
├── Features/
│   ├── Authentication/  AuthView, LoginView, SignUpView, ForgotPasswordView, AuthenticationViewModel
│   ├── Dashboard/       DashboardView, DashboardViewModel
│   ├── PropertyList/    PropertyListView, PropertyListViewModel
│   ├── PropertyForm/    PropertyFormView, PropertyFormViewModel
│   └── PropertyDetail/  PropertyDetailView, PropertyDetailViewModel
├── GoogleService-Info.plist
├── Info.plist
└── RentalTracker.entitlements
```

Testing biometrics: Simulator > Features > Face ID > Enrolled.
