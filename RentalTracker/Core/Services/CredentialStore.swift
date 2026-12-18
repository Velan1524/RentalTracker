//
//  CredentialStore.swift
//  RentalTracker
//
//  Local (on-device) credentials used when biometrics are unavailable.
//  Only a salted SHA-256 hash of the password is stored.
//

import Foundation
import CryptoKit

struct CredentialStore {
    private enum Key {
        static let email = "auth.email"
        static let hash = "auth.passwordHash"
        static let salt = "auth.salt"
    }

    private let defaults = UserDefaults.standard

    var hasAccount: Bool {
        defaults.string(forKey: Key.hash) != nil
    }

    var storedEmail: String? {
        defaults.string(forKey: Key.email)
    }

    func register(email: String, password: String) {
        let salt = UUID().uuidString
        defaults.set(email.lowercased(), forKey: Key.email)
        defaults.set(salt, forKey: Key.salt)
        defaults.set(hash(password, salt: salt), forKey: Key.hash)
    }

    func verify(email: String, password: String) -> Bool {
        guard
            let savedEmail = defaults.string(forKey: Key.email),
            let savedHash = defaults.string(forKey: Key.hash),
            let salt = defaults.string(forKey: Key.salt)
        else { return false }

        return savedEmail == email.lowercased() && savedHash == hash(password, salt: salt)
    }

    private func hash(_ password: String, salt: String) -> String {
        let digest = SHA256.hash(data: Data((salt + password).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
