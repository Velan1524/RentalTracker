//
//  PropertyFormViewModel.swift
//  RentalTracker
//
//  Form state and validation shared by "Add Property" and "Edit Property".
//

import Foundation

final class PropertyFormViewModel: ObservableObject {
    enum Mode {
        case add
        case edit(Property)
    }

    enum Field: Hashable {
        case name
        case location
        case tenant
        case rent
    }

    // Form fields
    @Published var name = "" { didSet { clearError(for: .name) } }
    @Published var category: PropertyCategory = .apartment
    @Published var rentalType: RentalType = .monthly
    @Published var unit = ""
    @Published var location = "" { didSet { clearError(for: .location) } }
    @Published var status: OccupancyStatus = .occupied { didSet { clearError(for: .tenant) } }
    @Published var tenantName = "" { didSet { clearError(for: .tenant) } }
    @Published var rentText = "" { didSet { clearError(for: .rent) } }
    @Published var rentDueDay = 1
    @Published var leaseStartDate = Date()
    @Published var notes = ""

    @Published private(set) var errors: [Field: String] = [:]

    private let store: PropertyStore
    private let original: Property?

    init(store: PropertyStore, mode: Mode) {
        self.store = store

        switch mode {
        case .add:
            original = nil
        case .edit(let property):
            original = property
            name = property.name
            category = property.category
            rentalType = property.rentalType
            unit = property.unit
            location = property.location
            status = property.status
            tenantName = property.tenantName
            rentText = property.monthlyRent > 0 ? String(Int(property.monthlyRent)) : ""
            rentDueDay = property.rentDueDay
            leaseStartDate = property.leaseStartDate
            notes = property.notes
        }
    }

    // MARK: - Presentation

    var isEditing: Bool {
        original != nil
    }

    var screenTitle: String {
        isEditing ? "Edit Property" : "Add Property"
    }

    var saveTitle: String {
        isEditing ? "Save Changes" : "Add Property"
    }

    var showsTenantFields: Bool {
        status != .vacant
    }

    func error(for field: Field) -> String? {
        errors[field]
    }

    func clearError(for field: Field) {
        if errors[field] != nil {
            errors[field] = nil
        }
    }

    // MARK: - Saving

    /// Validates the form and persists it. Returns `true` when the record was saved.
    func save() -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTenant = tenantName.trimmingCharacters(in: .whitespacesAndNewlines)

        var newErrors: [Field: String] = [:]

        if trimmedName.isEmpty {
            newErrors[.name] = "Enter a property name."
        }
        if trimmedLocation.isEmpty {
            newErrors[.location] = "Enter the location."
        }
        if status != .vacant && trimmedTenant.isEmpty {
            newErrors[.tenant] = "Add the tenant's name for an occupied unit."
        }

        let rent = parsedRent()
        if rent == nil {
            newErrors[.rent] = "Enter a valid rent amount."
        }

        errors = newErrors
        guard newErrors.isEmpty, let rent else { return false }

        let property = Property(
            id: original?.id ?? UUID(),
            name: trimmedName,
            category: category,
            unit: unit.trimmingCharacters(in: .whitespacesAndNewlines),
            location: trimmedLocation,
            status: status,
            tenantName: status == .vacant ? "" : trimmedTenant,
            monthlyRent: rent,
            rentDueDay: rentDueDay,
            leaseStartDate: leaseStartDate,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: original?.createdAt ?? Date(),
            rentalType: rentalType,
            photoData: original?.photoData,
            tenants: original?.tenants ?? []
        )

        if isEditing {
            store.update(property)
        } else {
            store.add(property)
        }
        return true
    }

    // MARK: - Private

    /// Empty input means 0; otherwise the text must be a non-negative number.
    private func parsedRent() -> Double? {
        let cleaned = rentText
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if cleaned.isEmpty { return 0 }
        guard let value = Double(cleaned), value >= 0, value <= 1_000_000_000 else { return nil }
        return value
    }
}
