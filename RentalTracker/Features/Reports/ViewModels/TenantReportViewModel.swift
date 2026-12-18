//
//  TenantReportViewModel.swift
//  RentalTracker
//
//  MVVM ViewModel backing both Tenant Details and Tenant Financial History screens,
//  staying live with PropertyStore updates and supporting recording new transactions.
//

import Foundation
import Combine

enum TenantReportSectionTab: String, CaseIterable, Identifiable {
    case details = "Tenant Details"
    case financialHistory = "Financial History"

    var id: String { rawValue }
}

final class TenantReportViewModel: ObservableObject {
    @Published private(set) var property: Property?
    @Published private(set) var tenant: TenantRecord?
    @Published private(set) var report: TenantFinancialReport?

    @Published var selectedTab: TenantReportSectionTab
    @Published var showingReportOptions = false
    @Published var showingAddTransaction = false

    // New transaction form state
    @Published var newTxnDate = Date()
    @Published var newTxnCategory: TransactionCategory = .monthlyRent
    @Published var newTxnAmountText = ""
    @Published var newTxnMethod: PaymentMethod = .upi
    @Published var newTxnReference = ""
    @Published var newTxnStatus: TransactionStatus = .paid
    @Published var newTxnNotes = ""
    @Published var newTxnAllocatedMonth = Date()
    @Published var includeAllocatedMonth = true
    @Published var txnErrorMessage: String?

    private let propertyID: UUID
    private let tenantID: UUID
    private let store: PropertyStore
    private var cancellables = Set<AnyCancellable>()

    init(
        propertyID: UUID,
        tenantID: UUID,
        store: PropertyStore,
        initialTab: TenantReportSectionTab = .details
    ) {
        self.propertyID = propertyID
        self.tenantID = tenantID
        self.store = store
        self.selectedTab = initialTab

        store.$properties
            .sink { [weak self] properties in
                self?.refresh(from: properties)
            }
            .store(in: &cancellables)
    }

    private func refresh(from properties: [Property]) {
        guard let foundProperty = properties.first(where: { $0.id == propertyID }) else {
            property = nil
            tenant = nil
            report = nil
            return
        }

        property = foundProperty
        let foundTenant = foundProperty.tenants.first(where: { $0.id == tenantID })
        tenant = foundTenant

        if let foundTenant {
            report = TenantReportService.generateReport(
                property: foundProperty,
                tenant: foundTenant,
                filter: .default
            )
            if newTxnAmountText.isEmpty, let rent = foundTenant.primaryLease?.monthlyRent, rent > 0 {
                newTxnAmountText = String(Int(rent))
            }
        } else {
            report = nil
        }
    }

    func prepareNewTransaction() {
        txnErrorMessage = nil
        newTxnDate = Date()
        newTxnCategory = .monthlyRent
        newTxnMethod = .upi
        newTxnStatus = .paid
        newTxnReference = ""
        newTxnNotes = ""
        newTxnAllocatedMonth = Date()
        includeAllocatedMonth = true
        if let rent = tenant?.primaryLease?.monthlyRent, rent > 0 {
            newTxnAmountText = String(Int(rent))
        } else {
            newTxnAmountText = ""
        }
        showingAddTransaction = true
    }

    func saveNewTransaction() -> Bool {
        let cleaned = newTxnAmountText
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let amount = Double(cleaned), amount > 0 else {
            txnErrorMessage = "Enter a valid positive amount."
            return false
        }

        guard let tenant, let lease = tenant.primaryLease else {
            txnErrorMessage = "No lease record found for this tenant."
            return false
        }

        let allocatedMonth: Date? = {
            guard includeAllocatedMonth && newTxnCategory.countsTowardMonthlyRent else { return nil }
            let comps = Calendar.current.dateComponents([.year, .month], from: newTxnAllocatedMonth)
            return Calendar.current.date(from: comps)
        }()

        let transaction = FinancialTransaction(
            propertyID: propertyID,
            tenantID: tenant.id,
            leaseID: lease.id,
            date: newTxnDate,
            category: newTxnCategory,
            amount: amount,
            paymentMethod: newTxnMethod,
            referenceNumber: newTxnReference.trimmingCharacters(in: .whitespacesAndNewlines),
            paymentStatus: newTxnStatus,
            notes: newTxnNotes.trimmingCharacters(in: .whitespacesAndNewlines),
            allocatedMonth: allocatedMonth
        )

        store.addTransaction(transaction, to: tenant.id, in: propertyID)
        txnErrorMessage = nil
        return true
    }
}
