//
//  ReportDateFormatter.swift
//  RentalTracker
//
//  Consistent date formatting utilities for tenant history tables and PDF exports.
//

import Foundation

enum ReportDateFormatter {
    private static let monthYearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_IN")
        formatter.dateFormat = "MMMM yyyy"
        return formatter
    }()

    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_IN")
        formatter.dateFormat = "dd MMM yyyy"
        return formatter
    }()

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_IN")
        formatter.dateFormat = "dd MMM yyyy, h:mm a"
        return formatter
    }()

    private static let yearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy"
        return formatter
    }()

    private static let compactDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd"
        return formatter
    }()

    static func monthYear(_ date: Date) -> String {
        monthYearFormatter.string(from: date)
    }

    static func shortDate(_ date: Date) -> String {
        shortDateFormatter.string(from: date)
    }

    static func optionalDate(_ date: Date?, fallback: String = "Not Provided") -> String {
        guard let date else { return fallback }
        return shortDate(date)
    }

    static func timestamp(_ date: Date) -> String {
        timestampFormatter.string(from: date)
    }

    static func year(_ date: Date) -> String {
        yearFormatter.string(from: date)
    }

    static func compactDate(_ date: Date) -> String {
        compactDateFormatter.string(from: date)
    }
}
