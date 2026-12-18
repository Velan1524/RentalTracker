//
//  PDFFormatter.swift
//  RentalTracker
//
//  Formatting, filename sanitization, and status presentation helpers for PDF reports.
//

import Foundation
import UIKit

enum PDFFormatter {
    /// Generates a safe filename like `PalmGroveVilla_RahulMenon_Rental_History_2026.pdf`.
    static func fileName(
        propertyName: String,
        tenantName: String,
        reportType: String,
        date: Date = Date()
    ) -> String {
        let cleanProperty = sanitizeToken(propertyName, fallback: "Property")
        let cleanTenant = sanitizeToken(tenantName, fallback: "Tenant")
        let cleanType = sanitizeToken(reportType, fallback: "Rental_History", preserveUnderscores: true)
        let year = ReportDateFormatter.year(date)
        return "\(cleanProperty)_\(cleanTenant)_\(cleanType)_\(year).pdf"
    }

    static func nonEmpty(_ value: String?, fallback: String = "Not Provided") -> String {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? fallback : trimmed
    }

    static func currency(_ amount: Double) -> String {
        CurrencyFormatter.string(from: amount)
    }

    static func sanitizeToken(
        _ raw: String,
        fallback: String,
        preserveUnderscores: Bool = false
    ) -> String {
        let words = raw
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return fallback }
        if preserveUnderscores {
            return words.joined(separator: "_")
        }
        return words.map { word in
            word.prefix(1).uppercased() + word.dropFirst()
        }.joined()
    }

    static func color(for status: MonthlyRentStatus) -> UIColor {
        switch status {
        case .paid:
            return UIColor(red: 0.10, green: 0.56, blue: 0.34, alpha: 1.0)
        case .partiallyPaid:
            return UIColor(red: 0.85, green: 0.48, blue: 0.05, alpha: 1.0)
        case .overdue:
            return UIColor(red: 0.80, green: 0.16, blue: 0.24, alpha: 1.0)
        case .pending:
            return UIColor(red: 0.18, green: 0.36, blue: 0.66, alpha: 1.0)
        }
    }

    static func backgroundColor(for status: MonthlyRentStatus) -> UIColor {
        color(for: status).withAlphaComponent(0.12)
    }

    static func color(for status: TransactionStatus) -> UIColor {
        switch status {
        case .paid, .refunded:
            return UIColor(red: 0.10, green: 0.56, blue: 0.34, alpha: 1.0)
        case .partiallyPaid:
            return UIColor(red: 0.85, green: 0.48, blue: 0.05, alpha: 1.0)
        case .pending:
            return UIColor(red: 0.18, green: 0.36, blue: 0.66, alpha: 1.0)
        case .failed:
            return UIColor(red: 0.80, green: 0.16, blue: 0.24, alpha: 1.0)
        }
    }
}
