//
//  CategoryBadge.swift
//  RentalTracker
//

import SwiftUI

/// Rounded gradient tile with the category's SF Symbol.
struct CategoryBadge: View {
    let category: PropertyCategory
    var size: CGFloat = 52

    var body: some View {
        Image(systemName: category.symbolName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: size, height: size)
            .background(category.gradient, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}
