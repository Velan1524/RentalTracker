//
//  UserProfile.swift
//  RentalTracker
//
//  Canonical user profile synchronized across Firebase Authentication,
//  Keychain persistence, and the application database.
//

import Foundation

enum AuthProviderType: String, Codable, Equatable {
    case google
    case apple
    case password

    var displayName: String {
        switch self {
        case .google: return "Google"
        case .apple: return "Apple"
        case .password: return "Email & Password"
        }
    }
}

struct UserProfile: Codable, Equatable {
    let firebaseUID: String
    var fullName: String
    var email: String
    let authProvider: AuthProviderType
    var profileImageURL: String?
    let createdAt: Date
    var updatedAt: Date
}
