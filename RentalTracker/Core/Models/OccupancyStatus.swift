//
//  OccupancyStatus.swift
//  RentalTracker
//

import Foundation

/// Current leasing status of a property.
enum OccupancyStatus: String, CaseIterable, Codable, Identifiable {
    case occupied = "Occupied"
    case vacant = "Vacant"
    case noticePeriod = "Notice Period"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .occupied: return "checkmark.circle.fill"
        case .vacant: return "door.left.hand.open"
        case .noticePeriod: return "hourglass"
        }
    }

    /// A lease is considered active while the unit is occupied or serving notice.
    var hasActiveLease: Bool {
        self != .vacant
    }
}
