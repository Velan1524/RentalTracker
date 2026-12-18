//
//  PropertyRowView.swift
//  RentalTracker
//

import SwiftUI

/// Card shown for each property in lists: name, unit/location, tenant tag and status.
struct PropertyRowView: View {
    let property: Property

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            CategoryBadge(category: property.category)

            VStack(alignment: .leading, spacing: 5) {
                Text(property.name)
                    .font(.headline)
                    .lineLimit(1)

                Label(property.locationDescription, systemImage: "mappin.and.ellipse")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Label(property.leaseTag, systemImage: "person.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                StatusBadge(status: property.status)
                    .padding(.top, 2)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}
