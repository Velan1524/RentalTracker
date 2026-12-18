//
//  PropertyCategory.swift
//  RentalTracker
//

import Foundation

/// The kind of rental unit being tracked.
enum PropertyCategory: String, CaseIterable, Codable, Identifiable {
    case apartment = "Apartment"
    case villa = "Villa"
    case commercial = "Commercial"
    case studio = "Studio"

    var id: String { rawValue }

    /// SF Symbol used wherever the category is shown.
    var symbolName: String {
        switch self {
        case .apartment: return "building.2.fill"
        case .villa: return "house.fill"
        case .commercial: return "storefront.fill"
        case .studio: return "bed.double.fill"
        }
    }

    /// Name of the lightweight thumbnail in the asset catalog.
    var thumbnailName: String {
        "thumb_" + rawValue.lowercased()
    }
}
