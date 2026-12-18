//
//  PropertyDetailViewModel.swift
//  RentalTracker
//
//  Observes a single property in PropertyStore, drives the 7-section Property
//  Finance & History Dashboard, and manages rent payments, security deposit refunds,
//  tenant onboarding/vacating, and PDF report exports.
//

import Foundation
import Combine

struct TenantHistoryRowSummary: Identifiable {
    let tenant: TenantRecord
    let lease: LeaseRecord?
    let report: TenantFinancialReport

    var id: UUID { tenant.id }

    var rentalPeriodText: String {
        guard let lease else { return "Period Not Recorded" }
        let start = ReportDateFormatter.shortDate(lease.startDate)
        let end = (lease.vacatedDate ?? lease.endDate).map(ReportDateFormatter.shortDate) ?? "Present"
        return "\(start) – \(end)"
    }

    var vacatedDateText: String {
        guard !tenant.isCurrent else { return "Currently Occupying" }
        return ReportDateFormatter.optionalDate(lease?.vacatedDate ?? lease?.endDate)
    }
}

final class PropertyDetailViewModel: ObservableObject {
    @Published private(set) var property: Property?
    @Published var selectedTenantID: UUID?

    // Sheets & confirmations
    @Published var showingEditor = false
    @Published var showingDeleteConfirmation = false
    @Published var showingReportOptions = false
    @Published var showingRecordPaymentSheet = false
    @Published var showingDepositRefundSheet = false
    @Published var showingAssignTenantSheet = false
    @Published var showingVacateSheet = false
    @Published var selectedMonthDetail: MonthlyRentRecord? = nil

    // Collapsible sections
    @Published var isRentHistoryExpanded = true
    @Published var isRentalHistoryExpanded = true

    // Record Rent Payment form
    @Published var paymentMonth: Date = Date()
    @Published var paymentAmountText = ""
    @Published var paymentDate = Date()
    @Published var paymentMethod: PaymentMethod = .upi
    @Published var paymentCategory: TransactionCategory = .monthlyRent
    @Published var paymentReference = ""
    @Published var paymentNotes = ""
    @Published var paymentError: String? = nil

    // Deposit Refund Management form
    @Published var depositDeductionsText = "0"
    @Published var depositDeductionNotes = ""
    @Published var depositRefundStatus: DepositRefundStatus = .held
    @Published var depositRefundDate = Date()
    @Published var recordRefundPayoutNow = false
    @Published var depositRefundMethod: PaymentMethod = .bankTransfer
    @Published var depositRefundReference = ""
    @Published var depositFormError: String? = nil

    // Assign New Tenant form
    @Published var newTenantName = ""
    @Published var newTenantPhone = ""
    @Published var newTenantEmail = ""
    @Published var newTenantAddress = ""
    @Published var newTenantEmergencyContact = ""
    @Published var newLeaseRentText = ""
    @Published var newLeaseDueDay = 1
    @Published var newLeaseStartDate = Date()
    @Published var hasNewLeaseEndDate = true
    @Published var newLeaseEndDate = Calendar.current.date(byAdding: .month, value: 11, to: Date()) ?? Date()
    @Published var newAdvanceRequiredText = ""
    @Published var newAdvanceReceivedText = ""
    @Published var newDepositRequiredText = ""
    @Published var newDepositReceivedText = ""
    @Published var newTenantError: String? = nil

    // Vacate Current Tenant form
    @Published var vacateDate = Date()
    @Published var vacateDeductionsText = "0"
    @Published var vacateDeductionNotes = ""
    @Published var vacateRefundStatus: DepositRefundStatus = .refunded
    @Published var vacateRecordRefundPayout = true
    @Published var vacateRefundMethod: PaymentMethod = .bankTransfer
    @Published var vacateRefundReference = ""

    private let propertyID: UUID
    private let store: PropertyStore
    private var cancellables = Set<AnyCancellable>()

    init(propertyID: UUID, store: PropertyStore) {
        self.propertyID = propertyID
        self.store = store

        store.$properties
            .sink { [weak self] properties in
                guard let self else { return }
                let updated = properties.first { $0.id == self.propertyID }
                self.property = updated
                self.syncSelectedTenant(with: updated)
            }
            .store(in: &cancellables)
    }

    // MARK: - Derived Reports & Summaries

    var sortedTenants: [TenantRecord] {
        property?.sortedTenants ?? []
    }

    var currentTenant: TenantRecord? {
        property?.currentTenant
    }

    var previousTenants: [TenantRecord] {
        property?.previousTenants ?? []
    }

    var selectedTenant: TenantRecord? {
        guard let property else { return nil }
        if let selectedTenantID, let match = property.tenants.first(where: { $0.id == selectedTenantID }) {
            return match
        }
        return property.sortedTenants.first
    }

    /// Financial report strictly for the selected tenant (current by default, or any previous tenant).
    var activeDashboardReport: TenantFinancialReport? {
        guard let property, let tenant = selectedTenant else { return nil }
        return TenantReportService.generateReport(property: property, tenant: tenant)
    }

    var currentTenantReport: TenantFinancialReport? {
        guard let property, let current = property.currentTenant else { return nil }
        return TenantReportService.generateReport(property: property, tenant: current)
    }

    var rentalHistorySummaries: [TenantHistoryRowSummary] {
        guard let property else { return [] }
        return property.sortedTenants.map { tenant in
            TenantHistoryRowSummary(
                tenant: tenant,
                lease: tenant.primaryLease,
                report: TenantReportService.generateReport(property: property, tenant: tenant)
            )
        }
    }

    var recentTransactions: [FinancialTransaction] {
        guard let report = activeDashboardReport else { return [] }
        return Array(report.transactions.sorted(by: { $0.date > $1.date }).prefix(6))
    }

    var nextDueText: String? {
        guard
            let property,
            let due = property.nextRentDueDate(),
            let days = property.daysUntilNextRent()
        else { return nil }
        return "\(due.mediumString) · \(DueDateText.relative(days: days))"
    }

    var calculatedFinalDepositRefund: Double {
        let received = activeDashboardReport?.securityDeposit.totalReceived ?? 0
        let deductions = Double(depositDeductionsText.replacingOccurrences(of: ",", with: "")) ?? 0
        return max(0, received - max(0, deductions))
    }

    var calculatedVacateRefund: Double {
        let received = currentTenantReport?.securityDeposit.totalReceived ?? 0
        let deductions = Double(vacateDeductionsText.replacingOccurrences(of: ",", with: "")) ?? 0
        return max(0, received - max(0, deductions))
    }

    // MARK: - Actions

    func selectTenant(_ tenant: TenantRecord) {
        selectedTenantID = tenant.id
    }

    func deleteProperty() {
        store.delete(id: propertyID)
    }

    func prepareRecordPayment(for monthRecord: MonthlyRentRecord? = nil) {
        paymentError = nil
        paymentDate = Date()
        paymentMethod = .upi
        paymentReference = ""
        paymentNotes = ""

        if let monthRecord {
            paymentMonth = monthRecord.monthStart
            paymentCategory = monthRecord.status == .overdue ? .overdueRentPayment : .monthlyRent
            let defaultAmt = monthRecord.balance > 0 ? monthRecord.balance : monthRecord.rentDue
            paymentAmountText = defaultAmt > 0 ? String(Int(defaultAmt)) : ""
        } else {
            paymentMonth = Date()
            paymentCategory = .monthlyRent
            let defaultAmt = activeDashboardReport?.primaryLease?.monthlyRent ?? property?.monthlyRent ?? 0
            paymentAmountText = defaultAmt > 0 ? String(Int(defaultAmt)) : ""
        }
        showingRecordPaymentSheet = true
    }

    func saveRentPayment() -> Bool {
        guard let tenant = selectedTenant, let lease = tenant.primaryLease else {
            paymentError = "Select a tenant with an active or historical lease."
            return false
        }

        let cleaned = paymentAmountText
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let amount = Double(cleaned), amount > 0 else {
            paymentError = "Enter a valid positive amount."
            return false
        }

        let allocatedMonth: Date? = {
            guard paymentCategory.countsTowardMonthlyRent else { return nil }
            let comps = Calendar.current.dateComponents([.year, .month], from: paymentMonth)
            return Calendar.current.date(from: comps)
        }()

        let status: TransactionStatus = {
            if paymentCategory.countsTowardMonthlyRent && amount + 0.01 < lease.monthlyRent {
                return .partiallyPaid
            }
            return .paid
        }()

        let txn = FinancialTransaction(
            propertyID: propertyID,
            tenantID: tenant.id,
            leaseID: lease.id,
            date: paymentDate,
            category: paymentCategory,
            amount: amount,
            paymentMethod: paymentMethod,
            referenceNumber: paymentReference.trimmingCharacters(in: .whitespacesAndNewlines),
            paymentStatus: status,
            notes: paymentNotes.trimmingCharacters(in: .whitespacesAndNewlines),
            allocatedMonth: allocatedMonth
        )

        store.addTransaction(txn, to: tenant.id, in: propertyID)
        paymentError = nil
        return true
    }

    func prepareDepositRefundManagement() {
        depositFormError = nil
        let dep = activeDashboardReport?.securityDeposit
        depositDeductionsText = String(Int(dep?.deductionsAmount ?? 0))
        depositDeductionNotes = dep?.deductionNotes ?? ""
        depositRefundStatus = dep?.refundStatus ?? .held
        depositRefundDate = dep?.refundDate ?? Date()
        recordRefundPayoutNow = false
        depositRefundMethod = .bankTransfer
        depositRefundReference = ""
        showingDepositRefundSheet = true
    }

    func saveDepositRefundManagement() -> Bool {
        guard let tenant = selectedTenant, let lease = tenant.primaryLease else {
            depositFormError = "No lease found to update security deposit."
            return false
        }
        let cleaned = depositDeductionsText
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let deductions = Double(cleaned), deductions >= 0 else {
            depositFormError = "Enter a valid non-negative deduction amount."
            return false
        }

        let received = activeDashboardReport?.securityDeposit.totalReceived ?? 0
        let alreadyRefunded = activeDashboardReport?.securityDeposit.amountRefunded ?? 0
        let finalRefundable = max(0, received - deductions)
        let payoutToRecord = recordRefundPayoutNow ? max(0, finalRefundable - alreadyRefunded) : 0

        let effectiveStatus: DepositRefundStatus = {
            if recordRefundPayoutNow && payoutToRecord > 0 {
                return .refunded
            }
            return depositRefundStatus
        }()

        store.updateSecurityDepositRefund(
            tenantID: tenant.id,
            in: propertyID,
            leaseID: lease.id,
            deductionsAmount: deductions,
            deductionNotes: depositDeductionNotes,
            refundStatus: effectiveStatus,
            refundDate: (effectiveStatus == .refunded || effectiveStatus == .partiallyRefunded) ? depositRefundDate : nil,
            recordRefundAmount: payoutToRecord,
            paymentMethod: depositRefundMethod,
            referenceNumber: depositRefundReference
        )
        depositFormError = nil
        return true
    }

    func prepareAssignNewTenant() {
        newTenantError = nil
        newTenantName = ""
        newTenantPhone = ""
        newTenantEmail = ""
        newTenantAddress = ""
        newTenantEmergencyContact = ""
        let rent = property?.monthlyRent ?? 0
        newLeaseRentText = rent > 0 ? String(Int(rent)) : ""
        newLeaseDueDay = property?.rentDueDay ?? 1
        newLeaseStartDate = Date()
        hasNewLeaseEndDate = true
        newLeaseEndDate = Calendar.current.date(byAdding: .month, value: 11, to: Date()) ?? Date()
        newAdvanceRequiredText = rent > 0 ? String(Int(rent)) : "0"
        newAdvanceReceivedText = rent > 0 ? String(Int(rent)) : "0"
        newDepositRequiredText = rent > 0 ? String(Int(rent * 2)) : "0"
        newDepositReceivedText = rent > 0 ? String(Int(rent * 2)) : "0"
        showingAssignTenantSheet = true
    }

    func saveNewTenant() -> Bool {
        let trimmedName = newTenantName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            newTenantError = "Enter the new tenant's full name."
            return false
        }
        guard let rent = parseAmount(newLeaseRentText), rent > 0 else {
            newTenantError = "Enter a valid monthly rent."
            return false
        }
        guard
            let advReq = parseAmount(newAdvanceRequiredText),
            let advRec = parseAmount(newAdvanceReceivedText),
            let depReq = parseAmount(newDepositRequiredText),
            let depRec = parseAmount(newDepositReceivedText)
        else {
            newTenantError = "Advance rent and security deposit must be valid numbers."
            return false
        }

        store.assignNewTenant(
            in: propertyID,
            fullName: trimmedName,
            phoneNumber: newTenantPhone,
            email: newTenantEmail,
            permanentAddress: newTenantAddress,
            emergencyContact: newTenantEmergencyContact,
            monthlyRent: rent,
            rentDueDay: newLeaseDueDay,
            startDate: newLeaseStartDate,
            endDate: hasNewLeaseEndDate ? newLeaseEndDate : nil,
            advanceRequired: advReq,
            advanceReceived: advRec,
            depositRequired: depReq,
            depositReceived: depRec
        )
        selectedTenantID = property?.currentTenant?.id
        newTenantError = nil
        return true
    }

    func prepareVacateCurrentTenant() {
        vacateDate = Date()
        let dep = currentTenantReport?.securityDeposit
        vacateDeductionsText = String(Int(dep?.deductionsAmount ?? 0))
        vacateDeductionNotes = dep?.deductionNotes ?? ""
        vacateRefundStatus = .refunded
        vacateRecordRefundPayout = (dep?.totalReceived ?? 0) > 0
        vacateRefundMethod = .bankTransfer
        vacateRefundReference = ""
        showingVacateSheet = true
    }

    func saveVacateCurrentTenant() {
        guard let current = property?.currentTenant else { return }
        let deductions = parseAmount(vacateDeductionsText) ?? 0
        let received = currentTenantReport?.securityDeposit.totalReceived ?? 0
        let finalRefund = max(0, received - deductions)

        store.markTenantVacated(
            tenantID: current.id,
            in: propertyID,
            vacatedDate: vacateDate,
            refundStatus: received > 0 ? vacateRefundStatus : .notApplicable,
            deductionsAmount: deductions,
            deductionNotes: vacateDeductionNotes,
            refundDate: vacateRecordRefundPayout ? vacateDate : nil,
            recordRefundTransactionAmount: vacateRecordRefundPayout ? finalRefund : 0,
            refundPaymentMethod: vacateRefundMethod,
            refundReference: vacateRefundReference
        )
    }

    private func parseAmount(_ raw: String) -> Double? {
        let cleaned = raw
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return 0 }
        guard let val = Double(cleaned), val >= 0 else { return nil }
        return val
    }

    private func syncSelectedTenant(with property: Property?) {
        guard let property else {
            selectedTenantID = nil
            return
        }
        if let selectedTenantID, property.tenants.contains(where: { $0.id == selectedTenantID }) {
            return
        }
        selectedTenantID = property.sortedTenants.first?.id
    }
}
