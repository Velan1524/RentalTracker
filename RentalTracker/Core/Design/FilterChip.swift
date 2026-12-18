//
//  FilterChip.swift
//  RentalTracker
//

import SwiftUI

/// Selectable pill used for category filters and form pickers.
struct FilterChip: View {
    let title: String
    var symbolName: String?
    var tint: Color = Theme.primary
    var isCompact = false
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbolName {
                    Image(systemName: symbolName)
                        .font(.caption.weight(.semibold))
                }
                Text(title)
                    .font((isCompact ? Font.footnote : Font.subheadline).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: isCompact ? CGFloat.infinity : nil)
            .padding(.horizontal, isCompact ? 8 : 14)
            .padding(.vertical, 9)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(
                Capsule().fill(isSelected ? tint : Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                Capsule().stroke(isSelected ? Color.clear : Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15), value: isSelected)
    }
}
