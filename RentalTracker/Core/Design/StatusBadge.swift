//
//  StatusBadge.swift
//  RentalTracker
//

import SwiftUI

/// Capsule showing a property's occupancy status.
struct StatusBadge: View {
    let status: OccupancyStatus

    var body: some View {
        Label(status.rawValue, systemImage: status.symbolName)
            .font(.caption.weight(.semibold))
            .foregroundStyle(status.color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(status.color.opacity(0.14), in: Capsule())
    }
}
