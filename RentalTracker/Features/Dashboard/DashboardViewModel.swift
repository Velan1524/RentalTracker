//
//  DashboardViewModel.swift
//  RentalTracker
//
//  Derives dashboard metrics from the property store.
//

import Foundation
import Combine

final class DashboardViewModel: ObservableObject {
    struct RentReminder: Identifiable {
        let property: Property
        let dueDate: Date
        let daysAway: Int

        var id: UUID { property.id }
    }

    @Published private(set) var totalProperties = 0
    @Published private(set) var activeLeases = 0
    @Published private(set) var vacantCount = 0
    @Published private(set) var noticeCount = 0
    @Published private(set) var monthlyIncome: Double = 0
    @Published private(set) var upcomingRents: [RentReminder] = []
    @Published private(set) var recentProperties: [Property] = []

    private var cancellables = Set<AnyCancellable>()

    init(store: PropertyStore) {
        store.$properties
            .sink { [weak self] properties in
                self?.refresh(with: properties)
            }
            .store(in: &cancellables)
    }

    var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Welcome back"
        }
    }

    private func refresh(with properties: [Property]) {
        totalProperties = properties.count
        activeLeases = properties.filter { $0.hasActiveLease }.count
        vacantCount = properties.filter { $0.status == .vacant }.count
        noticeCount = properties.filter { $0.status == .noticePeriod }.count
        monthlyIncome = properties
            .filter { $0.hasActiveLease }
            .reduce(0) { $0 + $1.monthlyRent }

        upcomingRents = properties
            .compactMap { property -> RentReminder? in
                guard
                    let due = property.nextRentDueDate(),
                    let days = property.daysUntilNextRent()
                else { return nil }
                return RentReminder(property: property, dueDate: due, daysAway: days)
            }
            .sorted { $0.dueDate < $1.dueDate }
            .prefix(5)
            .map { $0 }

        recentProperties = properties
            .sorted { $0.createdAt > $1.createdAt }
            .prefix(6)
            .map { $0 }
    }
}
