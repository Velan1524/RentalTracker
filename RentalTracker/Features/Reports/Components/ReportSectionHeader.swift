//
//  ReportSectionHeader.swift
//  RentalTracker
//
//  Reusable section header for tenant details, financial history, and report options.
//

import SwiftUI

struct ReportSectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var symbolName: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            if let symbolName {
                Image(systemName: symbolName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(red: 0.08, green: 0.16, blue: 0.31))
                    .frame(width: 28, height: 28)
                    .background(
                        Color(red: 0.08, green: 0.16, blue: 0.31).opacity(0.09),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
    }
}
