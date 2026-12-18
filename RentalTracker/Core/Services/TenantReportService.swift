//
//  TenantReportService.swift
//  RentalTracker
//
//  Computes verified, tenant-isolated financial statements from saved PropertyStore
//  records without double-counting payments or mixing deposits/advance with rent.
//

import Foundation

// MARK: - Filter Types

enum ReportFilterType: String, CaseIterable, Identifiable, Hashable {
    case completeHistory = "Complete Rental History"
    case currentLease = "Current Lease History"
    case previousLease = "Previous Lease History"
    case transactionsOnly = "Financial Transactions Only"
    case customDateRange = "Custom Date Range"

    var id: String { rawValue }

    var fileToken: String {
        switch self {
        case .completeHistory: return "Rental_History"
        case .currentLease: return "Current_Lease"
        case .previousLease: return "Previous_Lease"
        case .transactionsOnly: return "Transactions"
        case .customDateRange: return "Custom_Report"
        }
    }

    var includesMonthlyRentSchedule: Bool {
        self != .transactionsOnly
    }
}

struct ReportFilterConfiguration: Equatable {
    var filterType: ReportFilterType
    var startDate: Date
    var endDate: Date

    static var `default`: ReportFilterConfiguration {
        let now = Date()
        let oneYearAgo = Calendar.current.date(byAdding: .year, value: -1, to: now) ?? now
        return ReportFilterConfiguration(
            filterType: .completeHistory,
            startDate: oneYearAgo,
            endDate: now
        )
    }
}

// MARK: - Report Models

struct MonthlyRentRecord: Identifiable, Hashable {
    let id: String
    let leaseID: UUID
    let leaseCode: String
    let monthStart: Date
    let dueDate: Date
    let rentDue: Double
    let amountPaid: Double
    let paymentDate: Date?
    let transactions: [FinancialTransaction]
    let status: MonthlyRentStatus

    var balance: Double {
        max(0, rentDue - amountPaid)
    }

    var monthLabel: String {
        ReportDateFormatter.monthYear(monthStart)
    }
}

struct MonthlyRentTotals: Hashable {
    let totalRentExpected: Double
    let totalRentCollected: Double
    let totalPendingRent: Double
    let totalOverdueRent: Double
    let totalPartiallyPaidBalance: Double
    let paidMonthsCount: Int
    let partiallyPaidMonthsCount: Int
    let overdueMonthsCount: Int
    let pendingMonthsCount: Int

    var totalOutstandingRent: Double {
        totalOverdueRent + totalPartiallyPaidBalance + totalPendingRent
    }

    var combinedPendingMonthsCount: Int {
        pendingMonthsCount + partiallyPaidMonthsCount
    }
}

struct AdvanceRentSummary: Hashable {
    let totalRequired: Double
    let totalReceived: Double
    let adjustedAgainstRent: Double
    let remainingBalance: Double
    let paymentDate: Date?
    let transactionReferences: [String]
    let adjustmentHistory: [FinancialTransaction]
}

struct SecurityDepositSummary: Hashable {
    let totalRequired: Double
    let totalReceived: Double
    let refundableBalance: Double
    let deductionsAmount: Double
    let deductionNotes: String
    let amountRefunded: Double
    let remainingRefundableAmount: Double
    let refundDate: Date?
    let refundStatus: DepositRefundStatus
    let refundHistory: [FinancialTransaction]

    var finalRefundAmount: Double {
        max(0, totalReceived - deductionsAmount)
    }
}

struct OverduePendingSummary: Hashable {
    let calculationDate: Date
    let totalOutstandingRent: Double
    let totalOverdueRent: Double
    let totalPendingRent: Double
    let partiallyPaidRent: Double
    let outstandingAdvanceBalance: Double
}

struct TenantFinancialReport {
    let property: Property
    let tenant: TenantRecord
    let primaryLease: LeaseRecord?
    let includedLeases: [LeaseRecord]
    let filter: ReportFilterConfiguration
    let generatedAt: Date
    let advanceRent: AdvanceRentSummary
    let securityDeposit: SecurityDepositSummary
    let monthlyRentRecords: [MonthlyRentRecord]
    let monthlyRentTotals: MonthlyRentTotals
    let transactions: [FinancialTransaction]
    let overduePendingSummary: OverduePendingSummary
    let lastRentPaymentDate: Date?
    let nextRentDueDate: Date?
    let includesMonthlyRentSection: Bool

    var suggestedFileName: String {
        PDFFormatter.fileName(
            propertyName: property.name,
            tenantName: tenant.fullName,
            reportType: filter.filterType.fileToken,
            date: generatedAt
        )
    }
}

// MARK: - Service

enum TenantReportService {
    static func generateReport(
        property: Property,
        tenant: TenantRecord,
        filter: ReportFilterConfiguration = .default,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> TenantFinancialReport {
        // 1. Strict tenant & property isolation: keep only transactions belonging to this property + tenant.
        let tenantTransactions = tenant.transactions.filter {
            $0.propertyID == property.id && $0.tenantID == tenant.id
        }

        // 2. Determine which leases match the requested report filter.
        let selectedLeases = filterLeases(tenant.leases, filter: filter, calendar: calendar)
        let primaryLease = selectedLeases.first(where: { $0.status == .active || $0.status == .noticePeriod })
            ?? selectedLeases.sorted(by: { $0.startDate > $1.startDate }).first
            ?? tenant.primaryLease

        let selectedLeaseIDs = Set(selectedLeases.map(\.id))

        // 3. Filter transactions by selected leases and (if customDateRange) date bounds.
        let dateRange: ClosedRange<Date>? = {
            guard filter.filterType == .customDateRange else { return nil }
            let low = calendar.startOfDay(for: min(filter.startDate, filter.endDate))
            let highStart = calendar.startOfDay(for: max(filter.startDate, filter.endDate))
            let high = calendar.date(byAdding: .day, value: 1, to: highStart)?.addingTimeInterval(-1) ?? highStart
            return low...high
        }()

        let filteredTransactions = tenantTransactions
            .filter { txn in
                if !selectedLeaseIDs.isEmpty && !selectedLeaseIDs.contains(txn.leaseID) {
                    if filter.filterType == .currentLease || filter.filterType == .previousLease {
                        return false
                    }
                }
                if let dateRange {
                    return dateRange.contains(txn.date)
                }
                return true
            }
            .sorted {
                if $0.date != $1.date { return $0.date < $1.date }
                return $0.transactionCode < $1.transactionCode
            }

        // 4. Advance Rent Summary (completely separate from monthly rent and security deposit).
        let advanceRentSummary = buildAdvanceRentSummary(
            leases: selectedLeases,
            transactions: filteredTransactions
        )

        // 5. Security Deposit Summary (completely separate from advance rent and monthly rent).
        let securityDepositSummary = buildSecurityDepositSummary(
            leases: selectedLeases,
            transactions: filteredTransactions
        )

        // 6. Monthly Rent Schedule (without double-counting).
        let monthlyRecords: [MonthlyRentRecord]
        if filter.filterType.includesMonthlyRentSchedule {
            monthlyRecords = buildMonthlyRentSchedule(
                leases: selectedLeases,
                transactions: filteredTransactions,
                customRange: dateRange,
                referenceDate: referenceDate,
                calendar: calendar
            )
        } else {
            monthlyRecords = []
        }

        let totals = computeMonthlyRentTotals(from: monthlyRecords)

        let overdueSummary = OverduePendingSummary(
            calculationDate: referenceDate,
            totalOutstandingRent: totals.totalOutstandingRent,
            totalOverdueRent: totals.totalOverdueRent,
            totalPendingRent: totals.totalPendingRent,
            partiallyPaidRent: totals.totalPartiallyPaidBalance,
            outstandingAdvanceBalance: advanceRentSummary.remainingBalance
        )

        let lastRentPaymentDate = filteredTransactions
            .filter { $0.category.countsTowardMonthlyRent && $0.paymentStatus.isSettledCredit }
            .map(\.date)
            .max()

        let nextDue: Date? = tenant.isCurrent ? property.nextRentDueDate(from: referenceDate, calendar: calendar) : nil

        return TenantFinancialReport(
            property: property,
            tenant: tenant,
            primaryLease: primaryLease,
            includedLeases: selectedLeases,
            filter: filter,
            generatedAt: referenceDate,
            advanceRent: advanceRentSummary,
            securityDeposit: securityDepositSummary,
            monthlyRentRecords: monthlyRecords,
            monthlyRentTotals: totals,
            transactions: filteredTransactions,
            overduePendingSummary: overdueSummary,
            lastRentPaymentDate: lastRentPaymentDate,
            nextRentDueDate: nextDue,
            includesMonthlyRentSection: filter.filterType.includesMonthlyRentSchedule
        )
    }

    // MARK: - Private Computation Helpers

    private static func filterLeases(
        _ leases: [LeaseRecord],
        filter: ReportFilterConfiguration,
        calendar: Calendar
    ) -> [LeaseRecord] {
        let sorted = leases.sorted { $0.startDate < $1.startDate }
        switch filter.filterType {
        case .completeHistory, .transactionsOnly:
            return sorted
        case .currentLease:
            let active = sorted.filter { $0.status == .active || $0.status == .noticePeriod }
            if !active.isEmpty { return active }
            return sorted.last.map { [$0] } ?? []
        case .previousLease:
            return sorted.filter { $0.status == .completed || $0.status == .terminated || $0.status == .renewed }
        case .customDateRange:
            let start = calendar.startOfDay(for: min(filter.startDate, filter.endDate))
            let end = calendar.startOfDay(for: max(filter.startDate, filter.endDate))
            return sorted.filter { lease in
                let leaseStart = calendar.startOfDay(for: lease.startDate)
                let leaseEnd = calendar.startOfDay(for: lease.vacatedDate ?? lease.endDate ?? .distantFuture)
                return leaseStart <= end && leaseEnd >= start
            }
        }
    }

    private static func buildAdvanceRentSummary(
        leases: [LeaseRecord],
        transactions: [FinancialTransaction]
    ) -> AdvanceRentSummary {
        let totalRequired = leases.reduce(0) { $0 + $1.advanceRent.requiredAmount }

        let advanceTxns = transactions.filter {
            $0.category == .advanceRent && $0.paymentStatus.isSettledCredit
        }
        let totalReceived = advanceTxns.reduce(0) { $0 + $1.amount }

        let adjustmentHistory = transactions.filter {
            $0.category == .rentAdjustment &&
            $0.paymentMethod == .adjustment &&
            $0.paymentStatus.isSettledCredit
        }

        let recordedAdjusted = leases.reduce(0) { $0 + $1.advanceRent.adjustedAgainstRent }
        let adjustmentTxnsTotal = adjustmentHistory.reduce(0) { $0 + $1.amount }

        let adjusted = min(
            totalReceived > 0 ? totalReceived : max(recordedAdjusted, adjustmentTxnsTotal),
            max(recordedAdjusted, adjustmentTxnsTotal)
        )
        let remainingBalance = max(0, totalReceived - adjusted)

        let references = advanceTxns
            .map { $0.referenceNumber.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return AdvanceRentSummary(
            totalRequired: totalRequired,
            totalReceived: totalReceived,
            adjustedAgainstRent: adjusted,
            remainingBalance: remainingBalance,
            paymentDate: advanceTxns.first?.date,
            transactionReferences: references,
            adjustmentHistory: adjustmentHistory
        )
    }

    private static func buildSecurityDepositSummary(
        leases: [LeaseRecord],
        transactions: [FinancialTransaction]
    ) -> SecurityDepositSummary {
        let totalRequired = leases.reduce(0) { $0 + $1.securityDeposit.requiredAmount }

        let depositTxns = transactions.filter {
            $0.category == .securityDeposit && $0.paymentStatus.isSettledCredit
        }
        let totalReceived = depositTxns.reduce(0) { $0 + $1.amount }

        let refundTxns = transactions.filter {
            $0.category == .securityDepositRefund && $0.paymentStatus.isSettledCredit
        }
        let amountRefunded = refundTxns.reduce(0) { $0 + $1.amount }

        let deductionsAmount = leases.reduce(0) { $0 + $1.securityDeposit.deductionsAmount }
        let deductionNotes = leases
            .map { $0.securityDeposit.deductionNotes.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "; ")

        let refundableBalance = max(0, totalReceived - deductionsAmount)
        let remainingRefundable = max(0, refundableBalance - amountRefunded)

        let latestLease = leases.sorted(by: { $0.startDate > $1.startDate }).first
        let refundDate = refundTxns.last?.date ?? latestLease?.securityDeposit.refundDate

        let refundStatus: DepositRefundStatus = {
            if let explicitStatus = latestLease?.securityDeposit.refundStatus {
                if totalReceived == 0 && explicitStatus == .held && totalRequired == 0 {
                    return .notApplicable
                }
                return explicitStatus
            }
            if totalReceived == 0 { return .notApplicable }
            if amountRefunded > 0 && remainingRefundable <= 0.01 { return .refunded }
            if amountRefunded > 0 { return .partiallyRefunded }
            return .held
        }()

        return SecurityDepositSummary(
            totalRequired: totalRequired,
            totalReceived: totalReceived,
            refundableBalance: refundableBalance,
            deductionsAmount: deductionsAmount,
            deductionNotes: deductionNotes,
            amountRefunded: amountRefunded,
            remainingRefundableAmount: remainingRefundable,
            refundDate: refundDate,
            refundStatus: refundStatus,
            refundHistory: refundTxns
        )
    }

    private static func buildMonthlyRentSchedule(
        leases: [LeaseRecord],
        transactions: [FinancialTransaction],
        customRange: ClosedRange<Date>?,
        referenceDate: Date,
        calendar: Calendar
    ) -> [MonthlyRentRecord] {
        struct MonthKey: Hashable {
            let leaseID: UUID
            let year: Int
            let month: Int
        }

        // Index rent-eligible settled transactions strictly once per transaction ID.
        var seenTransactionIDs = Set<UUID>()
        var transactionsByMonth: [MonthKey: [FinancialTransaction]] = [:]

        for txn in transactions {
            guard !seenTransactionIDs.contains(txn.id) else { continue }
            seenTransactionIDs.insert(txn.id)

            guard txn.category.countsTowardMonthlyRent, txn.paymentStatus.isSettledCredit else {
                continue
            }
            let targetDate = txn.allocatedMonth ?? txn.date
            let comps = calendar.dateComponents([.year, .month], from: targetDate)
            guard let year = comps.year, let month = comps.month else { continue }
            let key = MonthKey(leaseID: txn.leaseID, year: year, month: month)
            transactionsByMonth[key, default: []].append(txn)
        }

        let referenceStartOfDay = calendar.startOfDay(for: referenceDate)
        let customStartMonth: Date? = customRange.flatMap { range in
            let comps = calendar.dateComponents([.year, .month], from: range.lowerBound)
            return calendar.date(from: comps)
        }
        let customEndMonth: Date? = customRange.flatMap { range in
            let comps = calendar.dateComponents([.year, .month], from: range.upperBound)
            return calendar.date(from: comps)
        }

        var records: [MonthlyRentRecord] = []

        for lease in leases {
            let leaseStartComps = calendar.dateComponents([.year, .month], from: lease.startDate)
            guard let rawStartMonth = calendar.date(from: leaseStartComps) else { continue }

            let effectiveEndDate = min(lease.vacatedDate ?? lease.endDate ?? referenceDate, referenceDate)
            let leaseEndComps = calendar.dateComponents([.year, .month], from: effectiveEndDate)
            guard let rawEndMonth = calendar.date(from: leaseEndComps) else { continue }

            let startMonth = max(rawStartMonth, customStartMonth ?? rawStartMonth)
            let endMonth = min(rawEndMonth, customEndMonth ?? rawEndMonth)
            guard startMonth <= endMonth else { continue }

            var cursor = startMonth
            while cursor <= endMonth {
                let ym = calendar.dateComponents([.year, .month], from: cursor)
                if let year = ym.year, let month = ym.month {
                    let dayRange = calendar.range(of: .day, in: .month, for: cursor)
                    var dueComps = DateComponents()
                    dueComps.year = year
                    dueComps.month = month
                    dueComps.day = min(lease.rentDueDay, dayRange?.count ?? 28)
                    let dueDate = calendar.date(from: dueComps) ?? cursor

                    let key = MonthKey(leaseID: lease.id, year: year, month: month)
                    let monthTxns = (transactionsByMonth[key] ?? []).sorted { $0.date < $1.date }
                    let paid = monthTxns.reduce(0) { $0 + $1.amount }
                    let paymentDate = monthTxns.last?.date
                    let due = lease.monthlyRent

                    let status: MonthlyRentStatus
                    if paid + 0.01 >= due {
                        status = .paid
                    } else if paid > 0.01 {
                        status = .partiallyPaid
                    } else if calendar.startOfDay(for: dueDate) < referenceStartOfDay {
                        // Past due date and unpaid -> Overdue; future/today due date -> Pending
                        status = .overdue
                    } else {
                        status = .pending
                    }

                    records.append(
                        MonthlyRentRecord(
                            id: "\(lease.id.uuidString)-\(year)-\(month)",
                            leaseID: lease.id,
                            leaseCode: lease.leaseCode,
                            monthStart: cursor,
                            dueDate: dueDate,
                            rentDue: due,
                            amountPaid: paid,
                            paymentDate: paymentDate,
                            transactions: monthTxns,
                            status: status
                        )
                    )
                }

                guard let nextMonth = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
                cursor = nextMonth
            }
        }

        return records.sorted {
            if $0.monthStart != $1.monthStart { return $0.monthStart < $1.monthStart }
            return $0.leaseCode < $1.leaseCode
        }
    }

    private static func computeMonthlyRentTotals(from records: [MonthlyRentRecord]) -> MonthlyRentTotals {
        var totalExpected: Double = 0
        var totalCollected: Double = 0
        var totalPending: Double = 0
        var totalOverdue: Double = 0
        var totalPartialBalance: Double = 0
        var paidCount = 0
        var partialCount = 0
        var overdueCount = 0
        var pendingCount = 0

        for record in records {
            totalExpected += record.rentDue
            totalCollected += record.amountPaid

            switch record.status {
            case .paid:
                paidCount += 1
            case .partiallyPaid:
                partialCount += 1
                totalPartialBalance += record.balance
            case .overdue:
                overdueCount += 1
                totalOverdue += record.balance
            case .pending:
                pendingCount += 1
                totalPending += record.balance
            }
        }

        return MonthlyRentTotals(
            totalRentExpected: totalExpected,
            totalRentCollected: totalCollected,
            totalPendingRent: totalPending,
            totalOverdueRent: totalOverdue,
            totalPartiallyPaidBalance: totalPartialBalance,
            paidMonthsCount: paidCount,
            partiallyPaidMonthsCount: partialCount,
            overdueMonthsCount: overdueCount,
            pendingMonthsCount: pendingCount
        )
    }
}
