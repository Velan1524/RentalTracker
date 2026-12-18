//
//  MainTabView.swift
//  RentalTracker
//
//  Tab container shown after successful authentication.
//

import SwiftUI

struct MainTabView: View {
    enum Tab: Hashable {
        case dashboard
        case properties
        case transactions
    }

    let store: PropertyStore
    var userProfile: UserProfile?
    let onLock: () -> Void
    var onSignOut: () -> Void = {}

    @State private var selection: Tab = .dashboard

    var body: some View {
        TabView(selection: $selection) {
            DashboardView(
                store: store,
                userProfile: userProfile,
                onLock: onLock,
                onSignOut: onSignOut,
                onSeeAll: { selection = .properties }
            )
            .tabItem { Label("Dashboard", systemImage: "square.grid.2x2.fill") }
            .tag(Tab.dashboard)

            PropertyListView(store: store)
                .tabItem { Label("Properties", systemImage: "building.2.fill") }
                .tag(Tab.properties)

            TransactionHistoryView(store: store)
                .tabItem { Label("Transactions", systemImage: "indianrupeesign.arrow.circlepath") }
                .tag(Tab.transactions)
        }
        .tint(Theme.primary)
    }
}
