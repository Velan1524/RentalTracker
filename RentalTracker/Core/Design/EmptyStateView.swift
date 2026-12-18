//
//  EmptyStateView.swift
//  RentalTracker
//

import SwiftUI

struct EmptyStateView: View {
    let symbolName: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbolName)
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Theme.gradient)
                .padding(.bottom, 4)

            Text(title)
                .font(.headline)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 8)
                    .frame(maxWidth: 220)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}
