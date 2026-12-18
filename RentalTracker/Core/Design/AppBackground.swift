//
//  AppBackground.swift
//  RentalTracker
//

import SwiftUI

/// Clean white / system grouped financial backdrop with subtle navy/royal highlights.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)

            Circle()
                .fill(Theme.royalBlue.opacity(0.08))
                .frame(width: 340, height: 340)
                .blur(radius: 80)
                .offset(x: -140, y: -300)

            Circle()
                .fill(Theme.navy.opacity(0.06))
                .frame(width: 280, height: 280)
                .blur(radius: 80)
                .offset(x: 160, y: -170)
        }
        .ignoresSafeArea()
    }
}
