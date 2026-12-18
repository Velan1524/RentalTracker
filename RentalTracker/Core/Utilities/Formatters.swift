//
//  Formatters.swift
//  RentalTracker
//

import Foundation

enum CurrencyFormatter {
    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "en_IN")
        formatter.currencyCode = "INR"
        formatter.currencySymbol = "₹"
        formatter.maximumFractionDigits = 0
        formatter.minimumFractionDigits = 0
        return formatter
    }()

    private static let decimalFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "en_IN")
        formatter.currencyCode = "INR"
        formatter.currencySymbol = "₹"
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2
        return formatter
    }()

    static func string(from amount: Double, includeDecimals: Bool = false) -> String {
        let activeFormatter = includeDecimals ? decimalFormatter : formatter
        return activeFormatter.string(from: NSNumber(value: amount)) ?? "₹\(Int(amount))"
    }
}

enum OrdinalFormatter {
    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return formatter
    }()

    static func string(from number: Int) -> String {
        formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }
}

extension Date {
    /// e.g. "12 Mar 2026"
    var mediumString: String {
        formatted(date: .abbreviated, time: .omitted)
    }
}

enum DueDateText {
    /// "Today", "Tomorrow" or "In 5 days".
    static func relative(days: Int) -> String {
        switch days {
        case ..<0: return "Overdue"
        case 0: return "Today"
        case 1: return "Tomorrow"
        default: return "In \(days) days"
        }
    }
}
