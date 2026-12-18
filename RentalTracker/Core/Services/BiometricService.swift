//
//  BiometricService.swift
//  RentalTracker
//
//  Thin wrapper around LocalAuthentication.
//

import LocalAuthentication

enum BiometricKind {
    case faceID
    case touchID
    case none

    var title: String {
        switch self {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .none: return "Biometrics"
        }
    }

    var symbolName: String {
        switch self {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .none: return "lock.fill"
        }
    }
}

enum BiometricResult {
    case success
    case cancelled
    case failed(String)
}

struct BiometricService {
    /// The biometric type usable right now, or `.none` if unavailable / not enrolled.
    func availableKind() -> BiometricKind {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return .none
        }
        if context.biometryType == .faceID { return .faceID }
        if context.biometryType == .touchID { return .touchID }
        return .none
    }

    func authenticate(reason: String) async -> BiometricResult {
        let context = LAContext()
        context.localizedCancelTitle = "Use Password"

        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: reason
            )
            return success ? .success : .failed("Authentication failed. Please try again.")
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .appCancel, .systemCancel, .userFallback:
                return .cancelled
            default:
                return .failed(error.localizedDescription)
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
