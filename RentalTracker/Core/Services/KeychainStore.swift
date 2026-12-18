//
//  KeychainStore.swift
//  RentalTracker
//
//  Secure Keychain storage for the user's synced profile, Apple first-time
//  display name cache, and biometric unlock preference.
//

import Foundation
import Security

struct KeychainStore {
    private enum Account {
        static let profilePrefix = "auth.profile.v2."
        static let activeUID = "auth.activeUID.v2"
        static let lastEmail = "auth.lastEmail.v2"
        static let biometricEnabledPrefix = "auth.biometric.v2."
        static let appleNamePrefix = "auth.appleName.v2."
    }

    private let service: String

    init(service: String = Bundle.main.bundleIdentifier ?? "com.company.leaseTracker") {
        self.service = service
    }

    // MARK: - Active user & email

    var activeFirebaseUID: String? {
        guard let data = readItem(account: Account.activeUID) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    var lastEmail: String? {
        guard let data = readItem(account: Account.lastEmail) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func setActiveFirebaseUID(_ uid: String?) {
        if let uid, let data = uid.data(using: .utf8) {
            upsertItem(data: data, account: Account.activeUID)
        } else {
            deleteItem(account: Account.activeUID)
        }
    }

    func setLastEmail(_ email: String) {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return }
        upsertItem(data: data, account: Account.lastEmail)
    }

    // MARK: - User profile (deduplicated by Firebase UID)

    func saveProfile(_ profile: UserProfile) {
        if let encoded = try? JSONEncoder().encode(profile) {
            upsertItem(data: encoded, account: Account.profilePrefix + profile.firebaseUID)
        }
        setActiveFirebaseUID(profile.firebaseUID)
        if !profile.email.isEmpty {
            setLastEmail(profile.email)
        }
    }

    func loadProfile(for uid: String) -> UserProfile? {
        guard let data = readItem(account: Account.profilePrefix + uid) else { return nil }
        return try? JSONDecoder().decode(UserProfile.self, from: data)
    }

    // MARK: - Apple first-sign-in name persistence

    func saveAppleFullName(_ fullName: String, key: String) {
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return }
        upsertItem(data: data, account: Account.appleNamePrefix + key)
    }

    func loadAppleFullName(key: String) -> String? {
        guard let data = readItem(account: Account.appleNamePrefix + key) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Biometric unlock preference

    func isBiometricEnabled(for uid: String) -> Bool {
        guard let data = readItem(account: Account.biometricEnabledPrefix + uid),
              let flag = String(data: data, encoding: .utf8) else {
            return false
        }
        return flag == "1"
    }

    func setBiometricEnabled(_ enabled: Bool, for uid: String) {
        let value = enabled ? "1" : "0"
        if let data = value.data(using: .utf8) {
            upsertItem(data: data, account: Account.biometricEnabledPrefix + uid)
        }
    }

    func clearActiveSession() {
        deleteItem(account: Account.activeUID)
    }

    // MARK: - Keychain primitives

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    private func readItem(account: String) -> Data? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }

    private func upsertItem(data: Data, account: String) {
        let query = baseQuery(account: account)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = data
            newItem[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            SecItemAdd(newItem as CFDictionary, nil)
        }
    }

    private func deleteItem(account: String) {
        SecItemDelete(baseQuery(account: account) as CFDictionary)
    }
}
