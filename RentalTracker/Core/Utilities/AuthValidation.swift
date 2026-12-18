//
//  AuthValidation.swift
//  RentalTracker
//
//  Shared email and password security policy validation helpers.
//

import Foundation

enum AuthValidation {
    struct PasswordRequirement: Identifiable {
        let id: String
        let title: String
        let isMet: Bool
    }

    static func isValidEmail(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.range(
            of: "^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$",
            options: .regularExpression
        ) != nil
    }

    static func passwordRequirements(for password: String) -> [PasswordRequirement] {
        [
            PasswordRequirement(
                id: "length",
                title: "At least 8 characters",
                isMet: password.count >= 8
            ),
            PasswordRequirement(
                id: "uppercase",
                title: "One uppercase letter (A-Z)",
                isMet: password.contains(where: { $0.isUppercase })
            ),
            PasswordRequirement(
                id: "lowercase",
                title: "One lowercase letter (a-z)",
                isMet: password.contains(where: { $0.isLowercase })
            ),
            PasswordRequirement(
                id: "digit",
                title: "One number (0-9)",
                isMet: password.contains(where: { $0.isNumber })
            ),
            PasswordRequirement(
                id: "special",
                title: "One special character (!@#$...)",
                isMet: password.contains(where: { !$0.isLetter && !$0.isNumber })
            )
        ]
    }

    static func validatePassword(_ password: String) -> String? {
        guard !password.isEmpty else {
            return "Password cannot be empty."
        }
        guard password.count >= 8 else {
            return "Password must be at least 8 characters long."
        }
        guard password.contains(where: { $0.isUppercase }) else {
            return "Password must include at least one uppercase letter."
        }
        guard password.contains(where: { $0.isLowercase }) else {
            return "Password must include at least one lowercase letter."
        }
        guard password.contains(where: { $0.isNumber }) else {
            return "Password must include at least one number."
        }
        guard password.contains(where: { !$0.isLetter && !$0.isNumber }) else {
            return "Password must include at least one special character."
        }
        return nil
    }
}
