//
//  PropertyStore.swift
//  RentalTracker
//
//  Single source of truth for property, tenant, lease, and transaction data.
//  View models observe `properties` and call the mutation methods; every change is persisted immediately.
//

import Foundation

final class PropertyStore: ObservableObject {
    @Published private(set) var properties: [Property] = []

    private let repository: PropertyRepository

    init(repository: PropertyRepository = PropertyRepository()) {
        self.repository = repository
        if let saved = repository.load() {
            let migrated = Self.migrateLegacyProperties(saved)
            properties = migrated.properties
            if migrated.didMigrate {
                repository.save(properties)
            }
        } else {
            properties = SampleData.properties()
            repository.save(properties)
        }
    }

    func property(with id: UUID) -> Property? {
        properties.first { $0.id == id }
    }

    func tenant(id tenantID: UUID, in propertyID: UUID) -> TenantRecord? {
        property(with: propertyID)?.tenants.first(where: { $0.id == tenantID })
    }

    func add(_ property: Property) {
        var normalized = property
        if normalized.tenants.isEmpty && !normalized.tenantName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            normalized.tenants = [Self.synthesizedTenant(for: normalized)]
        }
        properties.insert(normalized, at: 0)
        repository.save(properties)
    }

    func update(_ property: Property) {
        guard let index = properties.firstIndex(where: { $0.id == property.id }) else { return }
        var updated = property
        let previous = properties[index]

        // Preserve historical & existing tenant records when updating property summary fields.
        if updated.tenants.isEmpty && !previous.tenants.isEmpty {
            updated.tenants = previous.tenants
        }

        updated = Self.reconcilePropertyAndCurrentTenant(updated, previous: previous)
        properties[index] = updated
        repository.save(properties)
    }

    func delete(id: UUID) {
        properties.removeAll { $0.id == id }
        repository.save(properties)
    }

    // MARK: - Tenant, Lease, Security Deposit & Transaction Mutations

    func upsertTenant(_ tenant: TenantRecord, in propertyID: UUID) {
        guard let index = properties.firstIndex(where: { $0.id == propertyID }) else { return }
        var property = properties[index]

        if tenant.isCurrent {
            // Archive any existing current tenant to Previous Tenant without losing history.
            for idx in property.tenants.indices where property.tenants[idx].id != tenant.id && property.tenants[idx].isCurrent {
                property.tenants[idx].isCurrent = false
                for leaseIdx in property.tenants[idx].leases.indices {
                    if property.tenants[idx].leases[leaseIdx].status == .active || property.tenants[idx].leases[leaseIdx].status == .noticePeriod {
                        property.tenants[idx].leases[leaseIdx].status = .completed
                        if property.tenants[idx].leases[leaseIdx].endDate == nil {
                            property.tenants[idx].leases[leaseIdx].endDate = Date()
                        }
                        if property.tenants[idx].leases[leaseIdx].vacatedDate == nil {
                            property.tenants[idx].leases[leaseIdx].vacatedDate = Date()
                        }
                    }
                }
            }
        }

        if let tenantIdx = property.tenants.firstIndex(where: { $0.id == tenant.id }) {
            property.tenants[tenantIdx] = tenant
        } else {
            property.tenants.insert(tenant, at: 0)
        }

        if tenant.isCurrent {
            property.tenantName = tenant.fullName
            if let lease = tenant.primaryLease {
                property.monthlyRent = lease.monthlyRent
                property.rentDueDay = lease.rentDueDay
                property.leaseStartDate = lease.startDate
                property.rentalType = lease.rentalType
                if property.status == .vacant {
                    property.status = .occupied
                }
            }
        }

        properties[index] = property
        repository.save(properties)
    }

    func assignNewTenant(
        in propertyID: UUID,
        fullName: String,
        phoneNumber: String,
        email: String = "",
        permanentAddress: String = "",
        emergencyContact: String = "",
        monthlyRent: Double,
        rentDueDay: Int,
        startDate: Date,
        endDate: Date?,
        advanceRequired: Double,
        advanceReceived: Double,
        depositRequired: Double,
        depositReceived: Double
    ) {
        let tenantID = UUID()
        let leaseID = UUID()

        let lease = LeaseRecord(
            id: leaseID,
            startDate: startDate,
            endDate: endDate,
            monthlyRent: monthlyRent,
            rentalType: property(with: propertyID)?.rentalType ?? .monthly,
            rentDueDay: rentDueDay,
            status: .active,
            advanceRent: AdvanceRentDetails(requiredAmount: advanceRequired, adjustedAgainstRent: 0),
            securityDeposit: SecurityDepositDetails(requiredAmount: depositRequired, refundStatus: .held)
        )

        var transactions: [FinancialTransaction] = []
        if advanceReceived > 0 {
            transactions.append(
                FinancialTransaction(
                    propertyID: propertyID,
                    tenantID: tenantID,
                    leaseID: leaseID,
                    date: startDate,
                    category: .advanceRent,
                    amount: advanceReceived,
                    paymentMethod: .bankTransfer,
                    referenceNumber: "ADV-\(String(leaseID.uuidString.prefix(5)).uppercased())",
                    paymentStatus: .paid,
                    notes: "Advance rent received at move-in"
                )
            )
        }
        if depositReceived > 0 {
            transactions.append(
                FinancialTransaction(
                    propertyID: propertyID,
                    tenantID: tenantID,
                    leaseID: leaseID,
                    date: startDate,
                    category: .securityDeposit,
                    amount: depositReceived,
                    paymentMethod: .bankTransfer,
                    referenceNumber: "DEP-\(String(leaseID.uuidString.prefix(5)).uppercased())",
                    paymentStatus: .paid,
                    notes: "Refundable security deposit received"
                )
            )
        }

        let newTenant = TenantRecord(
            id: tenantID,
            fullName: fullName.trimmingCharacters(in: .whitespacesAndNewlines),
            phoneNumber: phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines),
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            permanentAddress: permanentAddress.trimmingCharacters(in: .whitespacesAndNewlines),
            emergencyContact: emergencyContact.trimmingCharacters(in: .whitespacesAndNewlines),
            isCurrent: true,
            leases: [lease],
            transactions: transactions
        )

        upsertTenant(newTenant, in: propertyID)
    }

    func markTenantVacated(
        tenantID: UUID,
        in propertyID: UUID,
        vacatedDate: Date = Date(),
        refundStatus: DepositRefundStatus? = nil,
        deductionsAmount: Double? = nil,
        deductionNotes: String? = nil,
        refundDate: Date? = nil,
        recordRefundTransactionAmount: Double = 0,
        refundPaymentMethod: PaymentMethod = .bankTransfer,
        refundReference: String = ""
    ) {
        guard
            let propIndex = properties.firstIndex(where: { $0.id == propertyID }),
            let tenantIndex = properties[propIndex].tenants.firstIndex(where: { $0.id == tenantID })
        else { return }

        var property = properties[propIndex]
        var tenant = property.tenants[tenantIndex]
        tenant.isCurrent = false

        for leaseIdx in tenant.leases.indices {
            if tenant.leases[leaseIdx].status == .active || tenant.leases[leaseIdx].status == .noticePeriod {
                tenant.leases[leaseIdx].status = .completed
                tenant.leases[leaseIdx].endDate = vacatedDate
                tenant.leases[leaseIdx].vacatedDate = vacatedDate
            }
            if let refundStatus {
                tenant.leases[leaseIdx].securityDeposit.refundStatus = refundStatus
            }
            if let deductionsAmount {
                tenant.leases[leaseIdx].securityDeposit.deductionsAmount = max(0, deductionsAmount)
            }
            if let deductionNotes {
                tenant.leases[leaseIdx].securityDeposit.deductionNotes = deductionNotes
            }
            if let refundDate {
                tenant.leases[leaseIdx].securityDeposit.refundDate = refundDate
            }
        }

        if recordRefundTransactionAmount > 0, let leaseID = tenant.primaryLease?.id {
            let txn = FinancialTransaction(
                propertyID: propertyID,
                tenantID: tenant.id,
                leaseID: leaseID,
                date: refundDate ?? vacatedDate,
                category: .securityDepositRefund,
                amount: recordRefundTransactionAmount,
                paymentMethod: refundPaymentMethod,
                referenceNumber: refundReference,
                paymentStatus: .refunded,
                notes: deductionNotes?.isEmpty == false
                    ? "Security deposit refund after deductions: \(deductionNotes!)"
                    : "Security deposit refund on vacate"
            )
            tenant.transactions.append(txn)
            tenant.transactions.sort { $0.date < $1.date }
        }

        property.tenants[tenantIndex] = tenant
        if property.currentTenant == nil {
            property.status = .vacant
            property.tenantName = ""
        }
        properties[propIndex] = property
        repository.save(properties)
    }

    func updateSecurityDepositRefund(
        tenantID: UUID,
        in propertyID: UUID,
        leaseID: UUID,
        deductionsAmount: Double,
        deductionNotes: String,
        refundStatus: DepositRefundStatus,
        refundDate: Date?,
        recordRefundAmount: Double = 0,
        paymentMethod: PaymentMethod = .bankTransfer,
        referenceNumber: String = ""
    ) {
        guard
            let propIndex = properties.firstIndex(where: { $0.id == propertyID }),
            let tenantIndex = properties[propIndex].tenants.firstIndex(where: { $0.id == tenantID }),
            let leaseIdx = properties[propIndex].tenants[tenantIndex].leases.firstIndex(where: { $0.id == leaseID })
        else { return }

        var property = properties[propIndex]
        var tenant = property.tenants[tenantIndex]
        tenant.leases[leaseIdx].securityDeposit.deductionsAmount = max(0, deductionsAmount)
        tenant.leases[leaseIdx].securityDeposit.deductionNotes = deductionNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        tenant.leases[leaseIdx].securityDeposit.refundStatus = refundStatus
        tenant.leases[leaseIdx].securityDeposit.refundDate = refundDate

        if recordRefundAmount > 0 {
            let txn = FinancialTransaction(
                propertyID: propertyID,
                tenantID: tenantID,
                leaseID: leaseID,
                date: refundDate ?? Date(),
                category: .securityDepositRefund,
                amount: recordRefundAmount,
                paymentMethod: paymentMethod,
                referenceNumber: referenceNumber.trimmingCharacters(in: .whitespacesAndNewlines),
                paymentStatus: .refunded,
                notes: deductionNotes.isEmpty
                    ? "Security deposit refund"
                    : "Refund after deduction (\(deductionNotes))"
            )
            tenant.transactions.append(txn)
            tenant.transactions.sort { $0.date < $1.date }
        }

        property.tenants[tenantIndex] = tenant
        properties[propIndex] = property
        repository.save(properties)
    }

    func addTransaction(_ transaction: FinancialTransaction, to tenantID: UUID, in propertyID: UUID) {
        guard
            let propIndex = properties.firstIndex(where: { $0.id == propertyID }),
            let tenantIndex = properties[propIndex].tenants.firstIndex(where: { $0.id == tenantID })
        else { return }

        var property = properties[propIndex]
        var tenant = property.tenants[tenantIndex]
        var normalizedTxn = transaction
        normalizedTxn.propertyID = propertyID
        normalizedTxn.tenantID = tenantID

        tenant.transactions.append(normalizedTxn)
        tenant.transactions.sort { $0.date < $1.date }

        if let leaseIdx = tenant.leases.firstIndex(where: { $0.id == normalizedTxn.leaseID }) {
            if normalizedTxn.category == .securityDepositRefund && normalizedTxn.paymentStatus.isSettledCredit {
                tenant.leases[leaseIdx].securityDeposit.refundDate = normalizedTxn.date
                let depositReceived = tenant.transactions
                    .filter { $0.leaseID == normalizedTxn.leaseID && $0.category == .securityDeposit && $0.paymentStatus.isSettledCredit }
                    .reduce(0) { $0 + $1.amount }
                let refundedTotal = tenant.transactions
                    .filter { $0.leaseID == normalizedTxn.leaseID && $0.category == .securityDepositRefund && $0.paymentStatus.isSettledCredit }
                    .reduce(0) { $0 + $1.amount }
                let deductions = tenant.leases[leaseIdx].securityDeposit.deductionsAmount
                if refundedTotal + deductions >= depositReceived && depositReceived > 0 {
                    tenant.leases[leaseIdx].securityDeposit.refundStatus = .refunded
                } else if refundedTotal > 0 {
                    tenant.leases[leaseIdx].securityDeposit.refundStatus = .partiallyRefunded
                }
            } else if normalizedTxn.category == .rentAdjustment &&
                        normalizedTxn.paymentMethod == .adjustment &&
                        normalizedTxn.paymentStatus.isSettledCredit {
                let totalAdjustmentTxns = tenant.transactions
                    .filter {
                        $0.leaseID == normalizedTxn.leaseID &&
                        $0.category == .rentAdjustment &&
                        $0.paymentMethod == .adjustment &&
                        $0.paymentStatus.isSettledCredit
                    }
                    .reduce(0) { $0 + $1.amount }
                tenant.leases[leaseIdx].advanceRent.adjustedAgainstRent = max(
                    tenant.leases[leaseIdx].advanceRent.adjustedAgainstRent,
                    totalAdjustmentTxns
                )
            }
        }

        property.tenants[tenantIndex] = tenant
        properties[propIndex] = property
        repository.save(properties)
    }

    // MARK: - Migration & Reconciliation Helpers

    private static func migrateLegacyProperties(_ saved: [Property]) -> (properties: [Property], didMigrate: Bool) {
        let samples = SampleData.properties()
        var didMigrate = false
        let updated: [Property] = saved.map { property in
            guard property.tenants.isEmpty else { return property }

            if let matchingSample = samples.first(where: {
                $0.id == property.id || ($0.name == property.name && $0.unit == property.unit)
            }) {
                var enriched = property
                enriched.tenants = rebindPropertyID(matchingSample.tenants, to: property.id)
                didMigrate = true
                return enriched
            }

            if !property.tenantName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                var enriched = property
                enriched.tenants = [synthesizedTenant(for: property)]
                didMigrate = true
                return enriched
            }

            return property
        }
        return (updated, didMigrate)
    }

    private static func rebindPropertyID(_ tenants: [TenantRecord], to propertyID: UUID) -> [TenantRecord] {
        tenants.map { tenant in
            var copy = tenant
            copy.transactions = tenant.transactions.map { txn in
                var txnCopy = txn
                txnCopy.propertyID = propertyID
                return txnCopy
            }
            return copy
        }
    }

    private static func synthesizedTenant(for property: Property) -> TenantRecord {
        let tenantID = UUID()
        let leaseID = UUID()
        let leaseStatus: LeaseStatus = {
            switch property.status {
            case .occupied: return .active
            case .noticePeriod: return .noticePeriod
            case .vacant: return .completed
            }
        }()

        let lease = LeaseRecord(
            id: leaseID,
            startDate: property.leaseStartDate,
            endDate: property.status == .vacant ? Date() : nil,
            vacatedDate: property.status == .vacant ? Date() : nil,
            monthlyRent: property.monthlyRent,
            rentalType: property.rentalType,
            rentDueDay: property.rentDueDay,
            status: leaseStatus
        )

        return TenantRecord(
            id: tenantID,
            fullName: property.tenantName.isEmpty ? "Current Tenant" : property.tenantName,
            isCurrent: property.status != .vacant,
            leases: [lease],
            transactions: []
        )
    }

    private static func reconcilePropertyAndCurrentTenant(_ property: Property, previous: Property) -> Property {
        var result = property

        if result.status == .vacant {
            for idx in result.tenants.indices where result.tenants[idx].isCurrent {
                result.tenants[idx].isCurrent = false
                for lIdx in result.tenants[idx].leases.indices {
                    if result.tenants[idx].leases[lIdx].status == .active || result.tenants[idx].leases[lIdx].status == .noticePeriod {
                        result.tenants[idx].leases[lIdx].status = .completed
                        if result.tenants[idx].leases[lIdx].endDate == nil {
                            result.tenants[idx].leases[lIdx].endDate = Date()
                        }
                        if result.tenants[idx].leases[lIdx].vacatedDate == nil {
                            result.tenants[idx].leases[lIdx].vacatedDate = Date()
                        }
                    }
                }
            }
            return result
        }

        let trimmedTenant = result.tenantName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTenant.isEmpty else { return result }

        if let currentIdx = result.tenants.firstIndex(where: { $0.isCurrent }) {
            let currentName = result.tenants[currentIdx].fullName
            if currentName.caseInsensitiveCompare(trimmedTenant) == .orderedSame {
                if let leaseIdx = result.tenants[currentIdx].leases.firstIndex(where: {
                    $0.status == .active || $0.status == .noticePeriod
                }) ?? result.tenants[currentIdx].leases.indices.first {
                    result.tenants[currentIdx].leases[leaseIdx].monthlyRent = result.monthlyRent
                    result.tenants[currentIdx].leases[leaseIdx].rentDueDay = result.rentDueDay
                    result.tenants[currentIdx].leases[leaseIdx].startDate = result.leaseStartDate
                    result.tenants[currentIdx].leases[leaseIdx].rentalType = result.rentalType
                    result.tenants[currentIdx].leases[leaseIdx].status = (result.status == .noticePeriod) ? .noticePeriod : .active
                }
            } else {
                // New tenant moved in: preserve old tenant & create a new lease
                result.tenants[currentIdx].isCurrent = false
                for lIdx in result.tenants[currentIdx].leases.indices {
                    if result.tenants[currentIdx].leases[lIdx].status == .active || result.tenants[currentIdx].leases[lIdx].status == .noticePeriod {
                        result.tenants[currentIdx].leases[lIdx].status = .completed
                        if result.tenants[currentIdx].leases[lIdx].endDate == nil {
                            result.tenants[currentIdx].leases[lIdx].endDate = Date()
                        }
                        if result.tenants[currentIdx].leases[lIdx].vacatedDate == nil {
                            result.tenants[currentIdx].leases[lIdx].vacatedDate = Date()
                        }
                    }
                }
                result.tenants.insert(synthesizedTenant(for: result), at: 0)
            }
        } else {
            result.tenants.insert(synthesizedTenant(for: result), at: 0)
        }

        return result
    }
}
