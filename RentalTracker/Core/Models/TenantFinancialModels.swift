//
//  TenantFinancialModels.swift
//  RentalTracker
//
//  Domain models for tenants, leases, advance rent, security deposits,
//  monthly rent schedules, and financial transactions.
//

import Foundation

enum RentalType: String, CaseIterable, Codable, Identifiable, Hashable {
    case monthly = "Monthly"
    case daily = "Daily"

    var id: String { rawValue }
}

enum LeaseStatus: String, CaseIterable, Codable, Identifiable, Hashable {
    case active = "Active"
    case noticePeriod = "Notice Period"
    case completed = "Completed"
    case terminated = "Terminated"
    case renewed = "Renewed"

    var id: String { rawValue }
}

enum DepositRefundStatus: String, CaseIterable, Codable, Identifiable, Hashable {
    case held = "Held"
    case partiallyRefunded = "Partially Refunded"
    case refunded = "Refunded"
    case forfeited = "Forfeited"
    case notApplicable = "Not Applicable"

    var id: String { rawValue }
}

enum TransactionCategory: String, CaseIterable, Codable, Identifiable, Hashable {
    case monthlyRent = "Monthly Rent"
    case overdueRentPayment = "Overdue Rent Payment"
    case advanceRent = "Advance Rent"
    case securityDeposit = "Security Deposit"
    case securityDepositRefund = "Security Deposit Refund"
    case rentAdjustment = "Rent Adjustment"
    case otherCharges = "Other Charges"

    var id: String { rawValue }

    var countsTowardMonthlyRent: Bool {
        switch self {
        case .monthlyRent, .overdueRentPayment, .rentAdjustment:
            return true
        case .advanceRent, .securityDeposit, .securityDepositRefund, .otherCharges:
            return false
        }
    }
}

enum PaymentMethod: String, CaseIterable, Codable, Identifiable, Hashable {
    case upi = "UPI"
    case bankTransfer = "Bank Transfer"
    case cash = "Cash"
    case cheque = "Cheque"
    case card = "Card"
    case adjustment = "Advance Adjustment"
    case other = "Other"

    var id: String { rawValue }
}

enum TransactionStatus: String, CaseIterable, Codable, Identifiable, Hashable {
    case paid = "Paid"
    case pending = "Pending"
    case partiallyPaid = "Partially Paid"
    case failed = "Failed"
    case refunded = "Refunded"

    var id: String { rawValue }

    var isSettledCredit: Bool {
        self == .paid || self == .partiallyPaid || self == .refunded
    }
}

enum MonthlyRentStatus: String, Codable, Hashable {
    case paid = "Paid"
    case partiallyPaid = "Partially Paid"
    case overdue = "Overdue"
    case pending = "Pending"
}

struct AdvanceRentDetails: Codable, Hashable {
    var requiredAmount: Double
    var adjustedAgainstRent: Double

    init(requiredAmount: Double = 0, adjustedAgainstRent: Double = 0) {
        self.requiredAmount = max(0, requiredAmount)
        self.adjustedAgainstRent = max(0, adjustedAgainstRent)
    }
}

struct SecurityDepositDetails: Codable, Hashable {
    var requiredAmount: Double
    var deductionsAmount: Double
    var deductionNotes: String
    var refundDate: Date?
    var refundStatus: DepositRefundStatus

    init(
        requiredAmount: Double = 0,
        deductionsAmount: Double = 0,
        deductionNotes: String = "",
        refundDate: Date? = nil,
        refundStatus: DepositRefundStatus = .held
    ) {
        self.requiredAmount = max(0, requiredAmount)
        self.deductionsAmount = max(0, deductionsAmount)
        self.deductionNotes = deductionNotes
        self.refundDate = refundDate
        self.refundStatus = refundStatus
    }

    func finalRefundAmount(fromReceivedDeposit receivedAmount: Double) -> Double {
        max(0, receivedAmount - deductionsAmount)
    }
}

struct FinancialTransaction: Identifiable, Codable, Hashable {
    var id: UUID
    var transactionCode: String
    var propertyID: UUID
    var tenantID: UUID
    var leaseID: UUID
    var date: Date
    var category: TransactionCategory
    var amount: Double
    var paymentMethod: PaymentMethod
    var referenceNumber: String
    var paymentStatus: TransactionStatus
    var notes: String
    var allocatedMonth: Date?

    init(
        id: UUID = UUID(),
        transactionCode: String = "",
        propertyID: UUID,
        tenantID: UUID,
        leaseID: UUID,
        date: Date,
        category: TransactionCategory,
        amount: Double,
        paymentMethod: PaymentMethod = .upi,
        referenceNumber: String = "",
        paymentStatus: TransactionStatus = .paid,
        notes: String = "",
        allocatedMonth: Date? = nil
    ) {
        self.id = id
        self.transactionCode = transactionCode.isEmpty
            ? "TXN-\(String(id.uuidString.prefix(6)).uppercased())"
            : transactionCode
        self.propertyID = propertyID
        self.tenantID = tenantID
        self.leaseID = leaseID
        self.date = date
        self.category = category
        self.amount = max(0, amount)
        self.paymentMethod = paymentMethod
        self.referenceNumber = referenceNumber
        self.paymentStatus = paymentStatus
        self.notes = notes
        self.allocatedMonth = allocatedMonth
    }
}

struct LeaseRecord: Identifiable, Codable, Hashable {
    var id: UUID
    var leaseCode: String
    var startDate: Date
    var endDate: Date?
    var vacatedDate: Date?
    var monthlyRent: Double
    var rentalType: RentalType
    var rentDueDay: Int
    var status: LeaseStatus
    var renewalInfo: String?
    var advanceRent: AdvanceRentDetails
    var securityDeposit: SecurityDepositDetails

    enum CodingKeys: String, CodingKey {
        case id, leaseCode, startDate, endDate, vacatedDate, monthlyRent
        case rentalType, rentDueDay, status, renewalInfo, advanceRent, securityDeposit
    }

    init(
        id: UUID = UUID(),
        leaseCode: String = "",
        startDate: Date,
        endDate: Date? = nil,
        vacatedDate: Date? = nil,
        monthlyRent: Double,
        rentalType: RentalType = .monthly,
        rentDueDay: Int = 1,
        status: LeaseStatus = .active,
        renewalInfo: String? = nil,
        advanceRent: AdvanceRentDetails = AdvanceRentDetails(),
        securityDeposit: SecurityDepositDetails = SecurityDepositDetails()
    ) {
        self.id = id
        self.leaseCode = leaseCode.isEmpty
            ? "LSE-\(String(id.uuidString.prefix(6)).uppercased())"
            : leaseCode
        self.startDate = startDate
        self.endDate = endDate
        self.vacatedDate = vacatedDate ?? (status == .completed || status == .terminated ? endDate : nil)
        self.monthlyRent = max(0, monthlyRent)
        self.rentalType = rentalType
        self.rentDueDay = min(max(rentDueDay, 1), 28)
        self.status = status
        self.renewalInfo = renewalInfo
        self.advanceRent = advanceRent
        self.securityDeposit = securityDeposit
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        leaseCode = try container.decodeIfPresent(String.self, forKey: .leaseCode) ?? "LSE-\(String(id.uuidString.prefix(6)).uppercased())"
        startDate = try container.decode(Date.self, forKey: .startDate)
        endDate = try container.decodeIfPresent(Date.self, forKey: .endDate)
        status = try container.decodeIfPresent(LeaseStatus.self, forKey: .status) ?? .active
        vacatedDate = try container.decodeIfPresent(Date.self, forKey: .vacatedDate)
            ?? (status == .completed || status == .terminated ? endDate : nil)
        monthlyRent = try container.decodeIfPresent(Double.self, forKey: .monthlyRent) ?? 0
        rentalType = try container.decodeIfPresent(RentalType.self, forKey: .rentalType) ?? .monthly
        rentDueDay = try container.decodeIfPresent(Int.self, forKey: .rentDueDay) ?? 1
        renewalInfo = try container.decodeIfPresent(String.self, forKey: .renewalInfo)
        advanceRent = try container.decodeIfPresent(AdvanceRentDetails.self, forKey: .advanceRent) ?? AdvanceRentDetails()
        securityDeposit = try container.decodeIfPresent(SecurityDepositDetails.self, forKey: .securityDeposit) ?? SecurityDepositDetails()
    }

    func durationDescription(referenceDate: Date = Date(), calendar: Calendar = .current) -> String {
        let effectiveEnd = vacatedDate ?? endDate ?? referenceDate
        guard effectiveEnd >= startDate else { return "0 months" }
        let comps = calendar.dateComponents([.month, .day], from: startDate, to: effectiveEnd)
        let months = max(1, (comps.month ?? 0) + ((comps.day ?? 0) >= 15 ? 1 : 0))
        return months == 1 ? "1 month" : "\(months) months"
    }
}

struct TenantRecord: Identifiable, Codable, Hashable {
    var id: UUID
    var tenantCode: String
    var fullName: String
    var phoneNumber: String
    var email: String
    var permanentAddress: String
    var emergencyContact: String
    var profilePhotoData: Data?
    var isCurrent: Bool
    var leases: [LeaseRecord]
    var transactions: [FinancialTransaction]

    init(
        id: UUID = UUID(),
        tenantCode: String = "",
        fullName: String,
        phoneNumber: String = "",
        email: String = "",
        permanentAddress: String = "",
        emergencyContact: String = "",
        profilePhotoData: Data? = nil,
        isCurrent: Bool = true,
        leases: [LeaseRecord] = [],
        transactions: [FinancialTransaction] = []
    ) {
        self.id = id
        self.tenantCode = tenantCode.isEmpty
            ? "TEN-\(String(id.uuidString.prefix(6)).uppercased())"
            : tenantCode
        self.fullName = fullName
        self.phoneNumber = phoneNumber
        self.email = email
        self.permanentAddress = permanentAddress
        self.emergencyContact = emergencyContact
        self.profilePhotoData = profilePhotoData
        self.isCurrent = isCurrent
        self.leases = leases
        self.transactions = transactions
    }

    var primaryLease: LeaseRecord? {
        leases.first(where: { $0.status == .active || $0.status == .noticePeriod })
            ?? leases.sorted(by: { $0.startDate > $1.startDate }).first
    }

    var statusTag: String {
        isCurrent ? "Current Tenant" : "Previous Tenant"
    }
}
