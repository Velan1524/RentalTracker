//
//  Theme.swift
//  RentalTracker
//
//  Shared colours, gradients, card style and button style.
//

import SwiftUI

enum Theme {
    static let primary = Color(red: 0.13, green: 0.36, blue: 0.88) // Royal Blue highlight
    static let secondary = Color(red: 0.06, green: 0.65, blue: 0.62)
    static let navy = Color(red: 0.08, green: 0.16, blue: 0.31)
    static let royalBlue = Color(red: 0.13, green: 0.36, blue: 0.88)

    static let financeGreen = Color(red: 0.10, green: 0.56, blue: 0.34)
    static let financeOrange = Color(red: 0.88, green: 0.49, blue: 0.06)
    static let financeRed = Color(red: 0.80, green: 0.16, blue: 0.24)
    static let financeBlue = Color(red: 0.13, green: 0.36, blue: 0.88)

    static let gradient = LinearGradient(
        colors: [navy, royalBlue],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let cardRadius: CGFloat = 18
    static let screenPadding: CGFloat = 18
}

// MARK: - Card style

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .stroke(Color.primary.opacity(0.05), lineWidth: 0.8)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

extension View {
    func cardStyle() -> some View {
        modifier(CardStyle())
    }
}

// MARK: - Button style

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .opacity(configuration.isPressed ? 0.86 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Status / category styling

extension OccupancyStatus {
    var color: Color {
        switch self {
        case .occupied: return Theme.financeGreen
        case .vacant: return Theme.financeOrange
        case .noticePeriod: return Theme.financeRed
        }
    }
}

extension PropertyCategory {
    var gradient: LinearGradient {
        LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var gradientColors: [Color] {
        switch self {
        case .apartment:
            return [Color(red: 0.13, green: 0.36, blue: 0.88), Color(red: 0.25, green: 0.55, blue: 0.98)]
        case .villa:
            return [Color(red: 0.10, green: 0.65, blue: 0.45), Color(red: 0.20, green: 0.76, blue: 0.50)]
        case .commercial:
            return [Color(red: 0.92, green: 0.48, blue: 0.14), Color(red: 0.92, green: 0.34, blue: 0.36)]
        case .studio:
            return [Color(red: 0.38, green: 0.28, blue: 0.86), Color(red: 0.58, green: 0.38, blue: 0.94)]
        }
    }
}
