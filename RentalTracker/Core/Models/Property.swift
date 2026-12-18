//
//  Property.swift
//  RentalTracker
//

import Foundation

/// A rental property together with its lease, tenant, and financial history.
struct Property: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var category: PropertyCategory
    var unit: String
    var location: String
    var status: OccupancyStatus
    var tenantName: String
    var monthlyRent: Double
    /// Day of the month (1...28) on which rent is due.
    var rentDueDay: Int
    var leaseStartDate: Date
    var notes: String
    var createdAt: Date
    var rentalType: RentalType
    var photoData: Data?
    var tenants: [TenantRecord]

    enum CodingKeys: String, CodingKey {
        case id, name, category, unit, location, status, tenantName, monthlyRent
        case rentDueDay, leaseStartDate, notes, createdAt, rentalType, photoData, tenants
    }

    init(
        id: UUID = UUID(),
        name: String,
        category: PropertyCategory,
        unit: String = "",
        location: String,
        status: OccupancyStatus,
        tenantName: String = "",
        monthlyRent: Double = 0,
        rentDueDay: Int = 1,
        leaseStartDate: Date = Date(),
        notes: String = "",
        createdAt: Date = Date(),
        rentalType: RentalType = .monthly,
        photoData: Data? = nil,
        tenants: [TenantRecord] = []
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.unit = unit
        self.location = location
        self.status = status
        self.tenantName = tenantName
        self.monthlyRent = monthlyRent
        self.rentDueDay = rentDueDay
        self.leaseStartDate = leaseStartDate
        self.notes = notes
        self.createdAt = createdAt
        self.rentalType = rentalType
        self.photoData = photoData
        self.tenants = tenants
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        category = try container.decode(PropertyCategory.self, forKey: .category)
        unit = try container.decodeIfPresent(String.self, forKey: .unit) ?? ""
        location = try container.decode(String.self, forKey: .location)
        status = try container.decode(OccupancyStatus.self, forKey: .status)
        tenantName = try container.decodeIfPresent(String.self, forKey: .tenantName) ?? ""
        monthlyRent = try container.decodeIfPresent(Double.self, forKey: .monthlyRent) ?? 0
        rentDueDay = try container.decodeIfPresent(Int.self, forKey: .rentDueDay) ?? 1
        leaseStartDate = try container.decodeIfPresent(Date.self, forKey: .leaseStartDate) ?? Date()
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        rentalType = try container.decodeIfPresent(RentalType.self, forKey: .rentalType) ?? .monthly
        photoData = try container.decodeIfPresent(Data.self, forKey: .photoData)
        tenants = try container.decodeIfPresent([TenantRecord].self, forKey: .tenants) ?? []
    }

    // MARK: - Derived values

    var propertyCode: String {
        "PROP-\(String(id.uuidString.prefix(6)).uppercased())"
    }

    var hasActiveLease: Bool {
        status.hasActiveLease
    }

    /// Short tag describing the tenant / lease for list rows.
    var leaseTag: String {
        if !tenantName.isEmpty {
            return tenantName
        }
        if let active = currentTenant, !active.fullName.isEmpty {
            return active.fullName
        }
        return status == .vacant ? "Available for lease" : "Tenant not listed"
    }

    /// "Unit 4B · Whitefield, Bengaluru" or just the location when no unit is set.
    var locationDescription: String {
        unit.isEmpty ? location : "\(unit) · \(location)"
    }

    var fullAddress: String {
        unit.isEmpty ? "\(name), \(location)" : "\(name), \(unit), \(location)"
    }

    var currentTenant: TenantRecord? {
        tenants.first(where: { $0.isCurrent })
    }

    var previousTenants: [TenantRecord] {
        tenants.filter { !$0.isCurrent }
            .sorted {
                ($0.primaryLease?.startDate ?? .distantPast) > ($1.primaryLease?.startDate ?? .distantPast)
            }
    }

    /// Current tenant first, followed by previous tenants ordered most recent first.
    var sortedTenants: [TenantRecord] {
        let current = tenants.filter { $0.isCurrent }
        return current + previousTenants
    }

    /// Next date on which rent falls due, or `nil` when the unit has no active lease.
    func nextRentDueDate(from reference: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard hasActiveLease else { return nil }
        let base = calendar.startOfDay(for: max(reference, leaseStartDate))

        for monthOffset in 0...1 {
            guard
                let monthDate = calendar.date(byAdding: .month, value: monthOffset, to: base),
                let dayRange = calendar.range(of: .day, in: .month, for: monthDate)
            else { continue }

            var components = calendar.dateComponents([.year, .month], from: monthDate)
            components.day = min(rentDueDay, dayRange.count)

            if let due = calendar.date(from: components), due >= base {
                return due
            }
        }
        return nil
    }

    /// Whole days from `reference` until the next rent due date.
    func daysUntilNextRent(from reference: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let due = nextRentDueDate(from: reference, calendar: calendar) else { return nil }
        let start = calendar.startOfDay(for: reference)
        return calendar.dateComponents([.day], from: start, to: due).day
    }
}
