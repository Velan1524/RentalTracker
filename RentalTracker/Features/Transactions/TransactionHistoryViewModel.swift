//
//  TransactionHistoryViewModel.swift
//  RentalTracker
//
//  MVVM ViewModel for the Transaction Management screen: aggregates transactions
//  across all properties and tenants with multi-facet filtering, search, sorting,
//  and creating new transactions.
//

import Foundation
import Combine

struct TransactionDisplayItem: Identifiable, Hashable {
    let id: UUID
    let transaction: FinancialTransaction
    let propertyName: String
    let tenantName: String
}

enum TransactionSortOption: String, CaseIterable, Identifiable {
    case newestFirst = "Newest First"
    case oldestFirst = "Oldest First"
    case highestAmount = "Highest Amount"
    case lowestAmount = "Lowest Amount"

    var id: String { rawValue }
}

final class TransactionHistoryViewModel: ObservableObject {
    @Published private(set) var allItems: [TransactionDisplayItem] = []
    @Published private(set) var properties: [Property] = []

    // Filters & Sorting
    @Published var searchText = ""
    @Published var selectedPropertyID: UUID? = nil
    @Published var selectedTenantID: UUID? = nil
    @Published var selectedCategory: TransactionCategory? = nil
    @Published var selectedStatus: TransactionStatus? = nil
    @Published var selectedMonth: Int? = nil // 1...12
    @Published var selectedYear: Int? = nil
    @Published var sortOption: TransactionSortOption = .newestFirst

    // Add Transaction sheet state
    @Published var showingAddTransaction = false
    @Published var formPropertyID: UUID? = nil
    @Published var formTenantID: UUID? = nil
    @Published var formCategory: TransactionCategory = .monthlyRent
    @Published var formAmountText = ""
    @Published var formDate = Date()
    @Published var formMethod: PaymentMethod = .upi
    @Published var formStatus: TransactionStatus = .paid
    @Published var formReference = ""
    @Published var formNotes = ""
    @Published var formIncludeAllocatedMonth = true
    @Published var formAllocatedMonth = Date()
    @Published var formError: String? = nil

    private let store: PropertyStore
    private var cancellables = Set<AnyCancellable>()

    init(
        store: PropertyStore,
        initialPropertyID: UUID? = nil,
        initialTenantID: UUID? = nil
    ) {
        self.store = store
        self.selectedPropertyID = initialPropertyID
        self.selectedTenantID = initialTenantID

        store.$properties
            .sink { [weak self] props in
                self?.rebuild(from: props)
            }
            .store(in: &cancellables)
    }

    var availableTenants: [TenantRecord] {
        let pool: [TenantRecord]
        if let selectedPropertyID,
           let prop = properties.first(where: { $0.id == selectedPropertyID }) {
            pool = prop.sortedTenants
        } else {
            pool = properties.flatMap(\.sortedTenants)
        }
        var seen = Set<UUID>()
        return pool.filter { seen.insert($0.id).inserted }
    }

    var availableYears: [Int] {
        let years = Set(allItems.map { Calendar.current.component(.year, from: $0.transaction.date) })
        return years.sorted(by: >)
    }

    var filteredItems: [TransactionDisplayItem] {
        let calendar = Calendar.current
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filtered = allItems.filter { item in
            let txn = item.transaction
            if let selectedPropertyID, txn.propertyID != selectedPropertyID { return false }
            if let selectedTenantID, txn.tenantID != selectedTenantID { return false }
            if let selectedCategory, txn.category != selectedCategory { return false }
            if let selectedStatus, txn.paymentStatus != selectedStatus { return false }
            if let selectedMonth, calendar.component(.month, from: txn.date) != selectedMonth { return false }
            if let selectedYear, calendar.component(.year, from: txn.date) != selectedYear { return false }

            if !query.isEmpty {
                let haystack = [
                    txn.transactionCode,
                    item.propertyName,
                    item.tenantName,
                    txn.category.rawValue,
                    txn.paymentMethod.rawValue,
                    txn.referenceNumber,
                    txn.notes
                ].joined(separator: " ").lowercased()
                if !haystack.contains(query) { return false }
            }
            return true
        }

        switch sortOption {
        case .newestFirst:
            return filtered.sorted { $0.transaction.date > $1.transaction.date }
        case .oldestFirst:
            return filtered.sorted { $0.transaction.date < $1.transaction.date }
        case .highestAmount:
            return filtered.sorted { $0.transaction.amount > $1.transaction.amount }
        case .lowestAmount:
            return filtered.sorted { $0.transaction.amount < $1.transaction.amount }
        }
    }

    var totalFilteredInflow: Double {
        filteredItems
            .filter { $0.transaction.category != .securityDepositRefund && $0.transaction.paymentStatus.isSettledCredit }
            .reduce(0) { $0 + $1.transaction.amount }
    }

    var totalFilteredRefunds: Double {
        filteredItems
            .filter { $0.transaction.category == .securityDepositRefund && $0.transaction.paymentStatus.isSettledCredit }
            .reduce(0) { $0 + $1.transaction.amount }
    }

    var hasActiveFilters: Bool {
        selectedPropertyID != nil ||
        selectedTenantID != nil ||
        selectedCategory != nil ||
        selectedStatus != nil ||
        selectedMonth != nil ||
        selectedYear != nil ||
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func clearFilters() {
        searchText = ""
        selectedPropertyID = nil
        selectedTenantID = nil
        selectedCategory = nil
        selectedStatus = nil
        selectedMonth = nil
        selectedYear = nil
    }

    var formTenantsForSelectedProperty: [TenantRecord] {
        guard let formPropertyID,
              let prop = properties.first(where: { $0.id == formPropertyID })
        else { return [] }
        return prop.sortedTenants
    }

    func prepareNewTransaction() {
        formError = nil
        let targetProp = selectedPropertyID.flatMap { id in properties.first(where: { $0.id == id }) }
            ?? properties.first(where: { !$0.sortedTenants.isEmpty })
        formPropertyID = targetProp?.id
        let targetTenant = selectedTenantID.flatMap { tid in targetProp?.tenants.first(where: { $0.id == tid }) }
            ?? targetProp?.sortedTenants.first
        formTenantID = targetTenant?.id
        formCategory = .monthlyRent
        formDate = Date()
        formMethod = .upi
        formStatus = .paid
        formReference = ""
        formNotes = ""
        formIncludeAllocatedMonth = true
        formAllocatedMonth = Date()
        if let rent = targetTenant?.primaryLease?.monthlyRent, rent > 0 {
            formAmountText = String(Int(rent))
        } else {
            formAmountText = ""
        }
        showingAddTransaction = true
    }

    func updateFormPropertySelection(_ propertyID: UUID) {
        formPropertyID = propertyID
        let tenants = properties.first(where: { $0.id == propertyID })?.sortedTenants ?? []
        formTenantID = tenants.first?.id
        if let rent = tenants.first?.primaryLease?.monthlyRent, rent > 0 {
            formAmountText = String(Int(rent))
        }
    }

    func saveTransaction() -> Bool {
        guard let formPropertyID, let formTenantID,
              let property = properties.first(where: { $0.id == formPropertyID }),
              let tenant = property.tenants.first(where: { $0.id == formTenantID }),
              let lease = tenant.primaryLease
        else {
            formError = "Select a valid property and tenant with a lease."
            return false
        }

        let cleaned = formAmountText
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let amount = Double(cleaned), amount > 0 else {
            formError = "Enter a valid positive amount."
            return false
        }

        let allocatedMonth: Date? = {
            guard formIncludeAllocatedMonth && formCategory.countsTowardMonthlyRent else { return nil }
            let comps = Calendar.current.dateComponents([.year, .month], from: formAllocatedMonth)
            return Calendar.current.date(from: comps)
        }()

        let txn = FinancialTransaction(
            propertyID: formPropertyID,
            tenantID: formTenantID,
            leaseID: lease.id,
            date: formDate,
            category: formCategory,
            amount: amount,
            paymentMethod: formMethod,
            referenceNumber: formReference.trimmingCharacters(in: .whitespacesAndNewlines),
            paymentStatus: formStatus,
            notes: formNotes.trimmingCharacters(in: .whitespacesAndNewlines),
            allocatedMonth: allocatedMonth
        )

        store.addTransaction(txn, to: formTenantID, in: formPropertyID)
        formError = nil
        return true
    }

    private func rebuild(from properties: [Property]) {
        self.properties = properties
        var items: [TransactionDisplayItem] = []
        var seen = Set<UUID>()

        for prop in properties {
            for tenant in prop.tenants {
                for txn in tenant.transactions {
                    guard seen.insert(txn.id).inserted else { continue }
                    items.append(
                        TransactionDisplayItem(
                            id: txn.id,
                            transaction: txn,
                            propertyName: prop.name,
                            tenantName: tenant.fullName
                        )
                    )
                }
            }
        }
        allItems = items
    }
}
