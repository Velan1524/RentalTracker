//
//  SampleData.swift
//  RentalTracker
//
//  Demo records shown on first launch with complete tenant, lease, advance rent,
//  security deposit, monthly rent, and transaction history across apartments,
//  villas, commercial units, studios, and current/previous tenants.
//

import Foundation

enum SampleData {
    static func properties(referenceDate: Date = Date()) -> [Property] {
        let calendar = Calendar.current

        func startOfMonth(monthsAgo: Int) -> Date {
            let shifted = calendar.date(byAdding: .month, value: -monthsAgo, to: referenceDate) ?? referenceDate
            let comps = calendar.dateComponents([.year, .month], from: shifted)
            return calendar.date(from: comps) ?? shifted
        }

        func dayInMonth(monthsAgo: Int, day: Int) -> Date {
            let monthStart = startOfMonth(monthsAgo: monthsAgo)
            let range = calendar.range(of: .day, in: .month, for: monthStart)
            var comps = calendar.dateComponents([.year, .month], from: monthStart)
            comps.day = min(max(day, 1), range?.count ?? 28)
            comps.hour = 10
            comps.minute = 30
            return calendar.date(from: comps) ?? monthStart
        }

        func daysAgo(_ days: Int) -> Date {
            calendar.date(byAdding: .day, value: -days, to: referenceDate) ?? referenceDate
        }

        // MARK: - 1. Lakeview Residency (Apartment - Paid + Partial + Pending)
        let lakeviewID = UUID(uuidString: "11111111-1111-1111-1111-111111111101")!
        let ananyaID = UUID(uuidString: "22222222-2222-2222-2222-222222222101")!
        let ananyaLeaseID = UUID(uuidString: "33333333-3333-3333-3333-333333333101")!

        var ananyaTransactions: [FinancialTransaction] = [
            FinancialTransaction(
                transactionCode: "TXN-LV-ADV01",
                propertyID: lakeviewID,
                tenantID: ananyaID,
                leaseID: ananyaLeaseID,
                date: dayInMonth(monthsAgo: 8, day: 1),
                category: .advanceRent,
                amount: 32000,
                paymentMethod: .bankTransfer,
                referenceNumber: "NEFT-88210411",
                paymentStatus: .paid,
                notes: "One month advance rent collected at lease signing"
            ),
            FinancialTransaction(
                transactionCode: "TXN-LV-DEP01",
                propertyID: lakeviewID,
                tenantID: ananyaID,
                leaseID: ananyaLeaseID,
                date: dayInMonth(monthsAgo: 8, day: 1),
                category: .securityDeposit,
                amount: 64000,
                paymentMethod: .bankTransfer,
                referenceNumber: "NEFT-88210412",
                paymentStatus: .paid,
                notes: "Refundable two-month security deposit"
            )
        ]

        // Months 8 ago down to 2 ago paid in full (7 months), month 1 ago partially paid (20,000 of 32,000)
        for offset in stride(from: 8, through: 2, by: -1) {
            let monthStart = startOfMonth(monthsAgo: offset)
            ananyaTransactions.append(
                FinancialTransaction(
                    transactionCode: String(format: "TXN-LV-R%02d", 9 - offset),
                    propertyID: lakeviewID,
                    tenantID: ananyaID,
                    leaseID: ananyaLeaseID,
                    date: dayInMonth(monthsAgo: offset, day: 5),
                    category: .monthlyRent,
                    amount: 32000,
                    paymentMethod: .upi,
                    referenceNumber: String(format: "UPI-4091%04d", 100 + (9 - offset)),
                    paymentStatus: .paid,
                    notes: "Monthly rent via UPI",
                    allocatedMonth: monthStart
                )
            )
        }
        ananyaTransactions.append(
            FinancialTransaction(
                transactionCode: "TXN-LV-R08",
                propertyID: lakeviewID,
                tenantID: ananyaID,
                leaseID: ananyaLeaseID,
                date: dayInMonth(monthsAgo: 1, day: 6),
                category: .monthlyRent,
                amount: 20000,
                paymentMethod: .upi,
                referenceNumber: "UPI-40910218",
                paymentStatus: .partiallyPaid,
                notes: "Part payment received; balance ₹12,000 scheduled",
                allocatedMonth: startOfMonth(monthsAgo: 1)
            )
        )

        let ananyaTenant = TenantRecord(
            id: ananyaID,
            tenantCode: "TEN-101",
            fullName: "Ananya Rao",
            phoneNumber: "+91 98450 21904",
            email: "ananya.rao@example.com",
            permanentAddress: "14 MG Road, Indiranagar, Bengaluru, Karnataka 560038",
            emergencyContact: "Suresh Rao (Father) · +91 98450 11220",
            isCurrent: true,
            leases: [
                LeaseRecord(
                    id: ananyaLeaseID,
                    leaseCode: "LSE-LV-2026",
                    startDate: dayInMonth(monthsAgo: 8, day: 5),
                    endDate: nil,
                    monthlyRent: 32000,
                    rentalType: .monthly,
                    rentDueDay: 5,
                    status: .active,
                    renewalInfo: "Eligible for 11-month renewal with 5% annual escalation",
                    advanceRent: AdvanceRentDetails(requiredAmount: 32000, adjustedAgainstRent: 0),
                    securityDeposit: SecurityDepositDetails(
                        requiredAmount: 64000,
                        deductionsAmount: 0,
                        deductionNotes: "",
                        refundDate: nil,
                        refundStatus: .held
                    )
                )
            ],
            transactions: ananyaTransactions
        )

        let lakeviewProperty = Property(
            id: lakeviewID,
            name: "Lakeview Residency",
            category: .apartment,
            unit: "Flat 4B",
            location: "Whitefield, Bengaluru",
            status: .occupied,
            tenantName: "Ananya Rao",
            monthlyRent: 32000,
            rentDueDay: 5,
            leaseStartDate: dayInMonth(monthsAgo: 8, day: 5),
            notes: "11-month lease. Security deposit of two months collected. Parking slot P-12 included.",
            createdAt: daysAgo(40),
            rentalType: .monthly,
            tenants: [ananyaTenant]
        )

        // MARK: - 2. Palm Grove Villa (Villa - Previous Tenant + Current Tenant w/ Multi-Page History, Overdue, Partial, Advance Adjustment, Deposit Refund)
        let palmGroveID = UUID(uuidString: "11111111-1111-1111-1111-111111111102")!

        // Previous Tenant: Arun Kumar (Vacated 15 months ago, deposit refunded with deduction)
        let arunID = UUID(uuidString: "22222222-2222-2222-2222-222222222201")!
        let arunLeaseID = UUID(uuidString: "33333333-3333-3333-3333-333333333201")!
        var arunTransactions: [FinancialTransaction] = [
            FinancialTransaction(
                transactionCode: "TXN-PG-A-ADV",
                propertyID: palmGroveID,
                tenantID: arunID,
                leaseID: arunLeaseID,
                date: dayInMonth(monthsAgo: 26, day: 1),
                category: .advanceRent,
                amount: 78000,
                paymentMethod: .bankTransfer,
                referenceNumber: "RTGS-11029301",
                paymentStatus: .paid,
                notes: "Advance rent for final month of lease"
            ),
            FinancialTransaction(
                transactionCode: "TXN-PG-A-DEP",
                propertyID: palmGroveID,
                tenantID: arunID,
                leaseID: arunLeaseID,
                date: dayInMonth(monthsAgo: 26, day: 1),
                category: .securityDeposit,
                amount: 150000,
                paymentMethod: .bankTransfer,
                referenceNumber: "RTGS-11029302",
                paymentStatus: .paid,
                notes: "Security deposit collected at handover"
            )
        ]

        // 11 monthly payments + 1 final month settled by Advance Rent adjustment
        for index in 0..<11 {
            let mAgo = 26 - index
            arunTransactions.append(
                FinancialTransaction(
                    transactionCode: String(format: "TXN-PG-A-%02d", index + 1),
                    propertyID: palmGroveID,
                    tenantID: arunID,
                    leaseID: arunLeaseID,
                    date: dayInMonth(monthsAgo: mAgo, day: 2),
                    category: .monthlyRent,
                    amount: 78000,
                    paymentMethod: .bankTransfer,
                    referenceNumber: String(format: "IMPS-6612%03d", index + 1),
                    paymentStatus: .paid,
                    notes: "Monthly villa rent",
                    allocatedMonth: startOfMonth(monthsAgo: mAgo)
                )
            )
        }
        arunTransactions.append(
            FinancialTransaction(
                transactionCode: "TXN-PG-A-ADJ12",
                propertyID: palmGroveID,
                tenantID: arunID,
                leaseID: arunLeaseID,
                date: dayInMonth(monthsAgo: 15, day: 1),
                category: .rentAdjustment,
                amount: 78000,
                paymentMethod: .adjustment,
                referenceNumber: "ADJ-PG-FINAL",
                paymentStatus: .paid,
                notes: "Advance rent adjusted against final lease month",
                allocatedMonth: startOfMonth(monthsAgo: 15)
            )
        )
        arunTransactions.append(
            FinancialTransaction(
                transactionCode: "TXN-PG-A-REF01",
                propertyID: palmGroveID,
                tenantID: arunID,
                leaseID: arunLeaseID,
                date: dayInMonth(monthsAgo: 14, day: 12),
                category: .securityDepositRefund,
                amount: 145000,
                paymentMethod: .bankTransfer,
                referenceNumber: "NEFT-REF-90211",
                paymentStatus: .refunded,
                notes: "Deposit refunded after ₹5,000 painting and cleaning deduction"
            )
        )

        let arunTenant = TenantRecord(
            id: arunID,
            tenantCode: "TEN-094",
            fullName: "Arun Kumar",
            phoneNumber: "+91 98401 33412",
            email: "arun.kumar@example.com",
            permanentAddress: "22 Boat Club Road, RA Puram, Chennai, Tamil Nadu 600028",
            emergencyContact: "Meera Kumar (Spouse) · +91 98401 99881",
            isCurrent: false,
            leases: [
                LeaseRecord(
                    id: arunLeaseID,
                    leaseCode: "LSE-PG-2024",
                    startDate: dayInMonth(monthsAgo: 26, day: 1),
                    endDate: dayInMonth(monthsAgo: 15, day: 28),
                    monthlyRent: 78000,
                    rentalType: .monthly,
                    rentDueDay: 1,
                    status: .completed,
                    renewalInfo: "Completed 12-month term; vacated in good standing",
                    advanceRent: AdvanceRentDetails(requiredAmount: 78000, adjustedAgainstRent: 78000),
                    securityDeposit: SecurityDepositDetails(
                        requiredAmount: 150000,
                        deductionsAmount: 5000,
                        deductionNotes: "Interior touch-up painting & deep cleaning",
                        refundDate: dayInMonth(monthsAgo: 14, day: 12),
                        refundStatus: .refunded
                    )
                )
            ],
            transactions: arunTransactions
        )

        // Current Tenant: Rahul Menon (14-month active lease, multi-page transactions, partial + overdue)
        let rahulID = UUID(uuidString: "22222222-2222-2222-2222-222222222202")!
        let rahulLeaseID = UUID(uuidString: "33333333-3333-3333-3333-333333333202")!

        var rahulTransactions: [FinancialTransaction] = [
            FinancialTransaction(
                transactionCode: "TXN-PG-R-ADV01",
                propertyID: palmGroveID,
                tenantID: rahulID,
                leaseID: rahulLeaseID,
                date: dayInMonth(monthsAgo: 14, day: 1),
                category: .advanceRent,
                amount: 85000,
                paymentMethod: .bankTransfer,
                referenceNumber: "NEFT-77120091",
                paymentStatus: .paid,
                notes: "One-month advance rent received"
            ),
            FinancialTransaction(
                transactionCode: "TXN-PG-R-DEP01",
                propertyID: palmGroveID,
                tenantID: rahulID,
                leaseID: rahulLeaseID,
                date: dayInMonth(monthsAgo: 14, day: 1),
                category: .securityDeposit,
                amount: 200000,
                paymentMethod: .bankTransfer,
                referenceNumber: "RTGS-77120092",
                paymentStatus: .paid,
                notes: "Refundable villa security deposit"
            )
        ]

        // Months 14 ago down to 5 ago (10 months) paid in full
        for index in 0..<10 {
            let mAgo = 14 - index
            rahulTransactions.append(
                FinancialTransaction(
                    transactionCode: String(format: "TXN-PG-R-%02d", index + 1),
                    propertyID: palmGroveID,
                    tenantID: rahulID,
                    leaseID: rahulLeaseID,
                    date: dayInMonth(monthsAgo: mAgo, day: 3),
                    category: .monthlyRent,
                    amount: 85000,
                    paymentMethod: index % 2 == 0 ? .bankTransfer : .upi,
                    referenceNumber: String(format: "PAY-PG-%04d", 2101 + index),
                    paymentStatus: .paid,
                    notes: "Monthly rent settlement",
                    allocatedMonth: startOfMonth(monthsAgo: mAgo)
                )
            )
        }
        // Month 4 ago: partial rent (₹42,500) + Advance Rent adjustment (₹42,500) -> Paid ₹85,000 cleanly!
        rahulTransactions.append(
            FinancialTransaction(
                transactionCode: "TXN-PG-R-11A",
                propertyID: palmGroveID,
                tenantID: rahulID,
                leaseID: rahulLeaseID,
                date: dayInMonth(monthsAgo: 4, day: 5),
                category: .monthlyRent,
                amount: 42500,
                paymentMethod: .upi,
                referenceNumber: "UPI-PG-4401",
                paymentStatus: .partiallyPaid,
                notes: "Cash/UPI portion for month 11",
                allocatedMonth: startOfMonth(monthsAgo: 4)
            )
        )
        rahulTransactions.append(
            FinancialTransaction(
                transactionCode: "TXN-PG-R-11B",
                propertyID: palmGroveID,
                tenantID: rahulID,
                leaseID: rahulLeaseID,
                date: dayInMonth(monthsAgo: 4, day: 6),
                category: .rentAdjustment,
                amount: 42500,
                paymentMethod: .adjustment,
                referenceNumber: "ADJ-PG-1104",
                paymentStatus: .paid,
                notes: "50% of advance rent adjusted per request",
                allocatedMonth: startOfMonth(monthsAgo: 4)
            )
        )
        // Month 3 ago: initially overdue, partially cleared via overdue payment (₹50,000 of ₹85,000)
        rahulTransactions.append(
            FinancialTransaction(
                transactionCode: "TXN-PG-R-12A",
                propertyID: palmGroveID,
                tenantID: rahulID,
                leaseID: rahulLeaseID,
                date: dayInMonth(monthsAgo: 3, day: 18),
                category: .overdueRentPayment,
                amount: 30000,
                paymentMethod: .upi,
                referenceNumber: "UPI-PG-8812",
                paymentStatus: .partiallyPaid,
                notes: "First tranche toward overdue rent",
                allocatedMonth: startOfMonth(monthsAgo: 3)
            )
        )
        rahulTransactions.append(
            FinancialTransaction(
                transactionCode: "TXN-PG-R-12B",
                propertyID: palmGroveID,
                tenantID: rahulID,
                leaseID: rahulLeaseID,
                date: dayInMonth(monthsAgo: 2, day: 4),
                category: .overdueRentPayment,
                amount: 20000,
                paymentMethod: .bankTransfer,
                referenceNumber: "NEFT-PG-8910",
                paymentStatus: .partiallyPaid,
                notes: "Second tranche toward balance; ₹35,000 still due",
                allocatedMonth: startOfMonth(monthsAgo: 3)
            )
        )
        // Other maintenance/utility charges (not counted as monthly rent!)
        rahulTransactions.append(
            FinancialTransaction(
                transactionCode: "TXN-PG-OTH01",
                propertyID: palmGroveID,
                tenantID: rahulID,
                leaseID: rahulLeaseID,
                date: dayInMonth(monthsAgo: 9, day: 14),
                category: .otherCharges,
                amount: 3500,
                paymentMethod: .upi,
                referenceNumber: "UPI-PG-WT01",
                paymentStatus: .paid,
                notes: "Emergency overhead tank motor repair share"
            )
        )
        rahulTransactions.append(
            FinancialTransaction(
                transactionCode: "TXN-PG-OTH02",
                propertyID: palmGroveID,
                tenantID: rahulID,
                leaseID: rahulLeaseID,
                date: dayInMonth(monthsAgo: 5, day: 20),
                category: .otherCharges,
                amount: 4200,
                paymentMethod: .cash,
                referenceNumber: "RCPT-PG-109",
                paymentStatus: .paid,
                notes: "Annual pest control & garden pruning"
            )
        )
        // Months 2 ago and 1 ago unpaid -> Overdue!

        let rahulTenant = TenantRecord(
            id: rahulID,
            tenantCode: "TEN-204",
            fullName: "Rahul Menon",
            phoneNumber: "+91 98842 55019",
            email: "rahul.menon@example.com",
            permanentAddress: "9 Panampilly Nagar, Ernakulam, Kochi, Kerala 682036",
            emergencyContact: "Lakshmi Menon (Mother) · +91 98842 77010",
            isCurrent: true,
            leases: [
                LeaseRecord(
                    id: rahulLeaseID,
                    leaseCode: "LSE-PG-2025",
                    startDate: dayInMonth(monthsAgo: 14, day: 1),
                    endDate: nil,
                    monthlyRent: 85000,
                    rentalType: .monthly,
                    rentDueDay: 1,
                    status: .active,
                    renewalInfo: "Annual rent escalation of 5% due at renewal",
                    advanceRent: AdvanceRentDetails(requiredAmount: 85000, adjustedAgainstRent: 42500),
                    securityDeposit: SecurityDepositDetails(
                        requiredAmount: 200000,
                        deductionsAmount: 0,
                        deductionNotes: "",
                        refundDate: nil,
                        refundStatus: .held
                    )
                )
            ],
            transactions: rahulTransactions
        )

        let palmGroveProperty = Property(
            id: palmGroveID,
            name: "Palm Grove Villa",
            category: .villa,
            unit: "Villa 7",
            location: "ECR, Chennai",
            status: .occupied,
            tenantName: "Rahul Menon",
            monthlyRent: 85000,
            rentDueDay: 1,
            leaseStartDate: dayInMonth(monthsAgo: 14, day: 1),
            notes: "Garden maintenance handled by tenant. Annual rent hike of 5% due at renewal.",
            createdAt: daysAgo(30),
            rentalType: .monthly,
            tenants: [rahulTenant, arunTenant]
        )

        // MARK: - 3. Orbit Business Hub (Commercial - Notice Period)
        let orbitID = UUID(uuidString: "11111111-1111-1111-1111-111111111103")!
        let brewID = UUID(uuidString: "22222222-2222-2222-2222-222222222301")!
        let brewLeaseID = UUID(uuidString: "33333333-3333-3333-3333-333333333301")!
        var brewTransactions: [FinancialTransaction] = [
            FinancialTransaction(
                transactionCode: "TXN-OB-ADV01",
                propertyID: orbitID,
                tenantID: brewID,
                leaseID: brewLeaseID,
                date: dayInMonth(monthsAgo: 22, day: 10),
                category: .advanceRent,
                amount: 120000,
                paymentMethod: .bankTransfer,
                referenceNumber: "RTGS-OB-0011",
                paymentStatus: .paid,
                notes: "Advance rent adjusted in month 21"
            ),
            FinancialTransaction(
                transactionCode: "TXN-OB-DEP01",
                propertyID: orbitID,
                tenantID: brewID,
                leaseID: brewLeaseID,
                date: dayInMonth(monthsAgo: 22, day: 10),
                category: .securityDeposit,
                amount: 360000,
                paymentMethod: .cheque,
                referenceNumber: "CHQ-441920",
                paymentStatus: .paid,
                notes: "3-month commercial security deposit"
            )
        ]
        for offset in stride(from: 22, through: 2, by: -1) {
            let category: TransactionCategory = (offset == 2) ? .rentAdjustment : .monthlyRent
            let method: PaymentMethod = (offset == 2) ? .adjustment : .bankTransfer
            brewTransactions.append(
                FinancialTransaction(
                    transactionCode: String(format: "TXN-OB-R%02d", 23 - offset),
                    propertyID: orbitID,
                    tenantID: brewID,
                    leaseID: brewLeaseID,
                    date: dayInMonth(monthsAgo: offset, day: 10),
                    category: category,
                    amount: 120000,
                    paymentMethod: method,
                    referenceNumber: offset == 2 ? "ADJ-OB-NOTICE" : String(format: "NEFT-OB-%04d", 300 + offset),
                    paymentStatus: .paid,
                    notes: offset == 2 ? "Advance rent adjusted for notice month" : "Commercial lease rent",
                    allocatedMonth: startOfMonth(monthsAgo: offset)
                )
            )
        }

        let brewTenant = TenantRecord(
            id: brewID,
            tenantCode: "TEN-301",
            fullName: "BrewLab Coffee",
            phoneNumber: "+91 99402 88210",
            email: "accounts@brewlabcoffee.in",
            permanentAddress: "Plot 44, 2nd Avenue, Anna Nagar, Chennai, Tamil Nadu 600040",
            emergencyContact: "Rohan Verma (Director) · +91 99402 10022",
            isCurrent: true,
            leases: [
                LeaseRecord(
                    id: brewLeaseID,
                    leaseCode: "LSE-OB-2025",
                    startDate: dayInMonth(monthsAgo: 22, day: 10),
                    endDate: nil,
                    monthlyRent: 120000,
                    rentalType: .monthly,
                    rentDueDay: 10,
                    status: .noticePeriod,
                    renewalInfo: "60-day notice period active; handover inspection scheduled",
                    advanceRent: AdvanceRentDetails(requiredAmount: 120000, adjustedAgainstRent: 120000),
                    securityDeposit: SecurityDepositDetails(
                        requiredAmount: 360000,
                        deductionsAmount: 0,
                        deductionNotes: "",
                        refundDate: nil,
                        refundStatus: .held
                    )
                )
            ],
            transactions: brewTransactions
        )

        let orbitProperty = Property(
            id: orbitID,
            name: "Orbit Business Hub",
            category: .commercial,
            unit: "Shop 12",
            location: "Anna Nagar, Chennai",
            status: .noticePeriod,
            tenantName: "BrewLab Coffee",
            monthlyRent: 120000,
            rentDueDay: 10,
            leaseStartDate: dayInMonth(monthsAgo: 22, day: 10),
            notes: "Tenant has served a 60-day notice. Schedule a handover inspection.",
            createdAt: daysAgo(21),
            rentalType: .monthly,
            tenants: [brewTenant]
        )

        // MARK: - 4. Skyline Studio (Studio - Vacant, Previous Tenant with NO Transaction History)
        let skylineID = UUID(uuidString: "11111111-1111-1111-1111-111111111104")!
        let nehaID = UUID(uuidString: "22222222-2222-2222-2222-222222222401")!
        let nehaLeaseID = UUID(uuidString: "33333333-3333-3333-3333-333333333401")!

        let nehaTenant = TenantRecord(
            id: nehaID,
            tenantCode: "TEN-401",
            fullName: "Neha Kapoor",
            phoneNumber: "+91 97410 44129",
            email: "neha.kapoor@example.com",
            permanentAddress: "18 12th Main, HAL 2nd Stage, Indiranagar, Bengaluru 560008",
            emergencyContact: "Rajesh Kapoor · +91 97410 11009",
            isCurrent: false,
            leases: [
                LeaseRecord(
                    id: nehaLeaseID,
                    leaseCode: "LSE-SKY-2026",
                    startDate: dayInMonth(monthsAgo: 4, day: 1),
                    endDate: dayInMonth(monthsAgo: 2, day: 28),
                    monthlyRent: 18500,
                    rentalType: .monthly,
                    rentDueDay: 1,
                    status: .terminated,
                    renewalInfo: "Early exit; ledger awaiting reconciliation",
                    advanceRent: AdvanceRentDetails(requiredAmount: 18500, adjustedAgainstRent: 0),
                    securityDeposit: SecurityDepositDetails(
                        requiredAmount: 37000,
                        deductionsAmount: 0,
                        deductionNotes: "",
                        refundDate: nil,
                        refundStatus: .notApplicable
                    )
                )
            ],
            transactions: []
        )

        let skylineProperty = Property(
            id: skylineID,
            name: "Skyline Studio",
            category: .studio,
            unit: "Studio 2A",
            location: "Indiranagar, Bengaluru",
            status: .vacant,
            tenantName: "",
            monthlyRent: 18500,
            rentDueDay: 1,
            leaseStartDate: dayInMonth(monthsAgo: 2, day: 1),
            notes: "Fresh paint done. Listed on two portals. Viewings on weekends.",
            createdAt: daysAgo(12),
            rentalType: .monthly,
            tenants: [nehaTenant]
        )

        // MARK: - 5. Green Meadows (Apartment - Current & Previous Tenant)
        let greenMeadowsID = UUID(uuidString: "11111111-1111-1111-1111-111111111105")!
        let priyaID = UUID(uuidString: "22222222-2222-2222-2222-222222222501")!
        let priyaLeaseID = UUID(uuidString: "33333333-3333-3333-3333-333333333501")!
        let sureshID = UUID(uuidString: "22222222-2222-2222-2222-222222222502")!
        let sureshLeaseID = UUID(uuidString: "33333333-3333-3333-3333-333333333502")!

        var priyaTransactions: [FinancialTransaction] = [
            FinancialTransaction(
                transactionCode: "TXN-GM-DEP01",
                propertyID: greenMeadowsID,
                tenantID: priyaID,
                leaseID: priyaLeaseID,
                date: dayInMonth(monthsAgo: 5, day: 15),
                category: .securityDeposit,
                amount: 55000,
                paymentMethod: .upi,
                referenceNumber: "UPI-GM-55001",
                paymentStatus: .paid,
                notes: "2-month refundable security deposit"
            )
        ]
        for offset in stride(from: 5, through: 1, by: -1) {
            priyaTransactions.append(
                FinancialTransaction(
                    transactionCode: String(format: "TXN-GM-R%02d", 6 - offset),
                    propertyID: greenMeadowsID,
                    tenantID: priyaID,
                    leaseID: priyaLeaseID,
                    date: dayInMonth(monthsAgo: offset, day: 15),
                    category: .monthlyRent,
                    amount: 27500,
                    paymentMethod: .upi,
                    referenceNumber: String(format: "UPI-GM-%04d", 500 + offset),
                    paymentStatus: .paid,
                    notes: "Monthly rent paid on time",
                    allocatedMonth: startOfMonth(monthsAgo: offset)
                )
            )
        }

        let priyaTenant = TenantRecord(
            id: priyaID,
            tenantCode: "TEN-501",
            fullName: "Priya & Karthik",
            phoneNumber: "+91 90001 77431",
            email: "priya.karthik@example.com",
            permanentAddress: "Plot 108, Jubilee Hills, Hyderabad, Telangana 500033",
            emergencyContact: "Anand Sharma · +91 90001 77400",
            isCurrent: true,
            leases: [
                LeaseRecord(
                    id: priyaLeaseID,
                    leaseCode: "LSE-GM-2026",
                    startDate: dayInMonth(monthsAgo: 5, day: 15),
                    endDate: nil,
                    monthlyRent: 27500,
                    rentalType: .monthly,
                    rentDueDay: 15,
                    status: .active,
                    renewalInfo: "Auto-renewal clause every 11 months",
                    advanceRent: AdvanceRentDetails(requiredAmount: 0, adjustedAgainstRent: 0),
                    securityDeposit: SecurityDepositDetails(
                        requiredAmount: 55000,
                        deductionsAmount: 0,
                        deductionNotes: "",
                        refundDate: nil,
                        refundStatus: .held
                    )
                )
            ],
            transactions: priyaTransactions
        )

        let sureshTenant = TenantRecord(
            id: sureshID,
            tenantCode: "TEN-488",
            fullName: "Suresh Nair",
            phoneNumber: "+91 91234 55001",
            email: "suresh.nair@example.com",
            permanentAddress: "31 Banjara Hills, Hyderabad, Telangana 500034",
            emergencyContact: "Kavita Nair · +91 91234 55002",
            isCurrent: false,
            leases: [
                LeaseRecord(
                    id: sureshLeaseID,
                    leaseCode: "LSE-GM-2025",
                    startDate: dayInMonth(monthsAgo: 17, day: 15),
                    endDate: dayInMonth(monthsAgo: 6, day: 14),
                    monthlyRent: 25000,
                    rentalType: .monthly,
                    rentDueDay: 15,
                    status: .completed,
                    renewalInfo: "Vacated after 11-month lease",
                    advanceRent: AdvanceRentDetails(requiredAmount: 0, adjustedAgainstRent: 0),
                    securityDeposit: SecurityDepositDetails(
                        requiredAmount: 50000,
                        deductionsAmount: 0,
                        deductionNotes: "",
                        refundDate: dayInMonth(monthsAgo: 6, day: 20),
                        refundStatus: .refunded
                    )
                )
            ],
            transactions: [
                FinancialTransaction(
                    transactionCode: "TXN-GM-S-DEP",
                    propertyID: greenMeadowsID,
                    tenantID: sureshID,
                    leaseID: sureshLeaseID,
                    date: dayInMonth(monthsAgo: 17, day: 15),
                    category: .securityDeposit,
                    amount: 50000,
                    paymentMethod: .bankTransfer,
                    referenceNumber: "NEFT-401290",
                    paymentStatus: .paid,
                    notes: "Security deposit collected"
                ),
                FinancialTransaction(
                    transactionCode: "TXN-GM-S-REF",
                    propertyID: greenMeadowsID,
                    tenantID: sureshID,
                    leaseID: sureshLeaseID,
                    date: dayInMonth(monthsAgo: 6, day: 20),
                    category: .securityDepositRefund,
                    amount: 50000,
                    paymentMethod: .bankTransfer,
                    referenceNumber: "NEFT-409988",
                    paymentStatus: .refunded,
                    notes: "Full security deposit refunded"
                )
            ] + (6...17).reversed().map { offset in
                FinancialTransaction(
                    transactionCode: String(format: "TXN-GM-S-%02d", 18 - offset),
                    propertyID: greenMeadowsID,
                    tenantID: sureshID,
                    leaseID: sureshLeaseID,
                    date: dayInMonth(monthsAgo: offset, day: 15),
                    category: .monthlyRent,
                    amount: 25000,
                    paymentMethod: .upi,
                    referenceNumber: String(format: "UPI-SN-%03d", 18 - offset),
                    paymentStatus: .paid,
                    notes: "Monthly rent",
                    allocatedMonth: startOfMonth(monthsAgo: offset)
                )
            }
        )

        let greenMeadowsProperty = Property(
            id: greenMeadowsID,
            name: "Green Meadows",
            category: .apartment,
            unit: "Flat 102",
            location: "Gachibowli, Hyderabad",
            status: .occupied,
            tenantName: "Priya & Karthik",
            monthlyRent: 27500,
            rentDueDay: 15,
            leaseStartDate: dayInMonth(monthsAgo: 5, day: 15),
            notes: "Tenants are a young couple. Water bill is billed separately.",
            createdAt: daysAgo(6),
            rentalType: .monthly,
            tenants: [priyaTenant, sureshTenant]
        )

        // MARK: - 6. Harbor Point Office (Commercial - Vacant with Settled Previous Tenant)
        let harborID = UUID(uuidString: "11111111-1111-1111-1111-111111111106")!
        let vikramID = UUID(uuidString: "22222222-2222-2222-2222-222222222601")!
        let vikramLeaseID = UUID(uuidString: "33333333-3333-3333-3333-333333333601")!

        let vikramTransactions: [FinancialTransaction] = [
            FinancialTransaction(
                transactionCode: "TXN-HP-DEP01",
                propertyID: harborID,
                tenantID: vikramID,
                leaseID: vikramLeaseID,
                date: dayInMonth(monthsAgo: 7, day: 1),
                category: .securityDeposit,
                amount: 300000,
                paymentMethod: .bankTransfer,
                referenceNumber: "RTGS-HP-001",
                paymentStatus: .paid,
                notes: "2-month office security deposit"
            ),
            FinancialTransaction(
                transactionCode: "TXN-HP-REF01",
                propertyID: harborID,
                tenantID: vikramID,
                leaseID: vikramLeaseID,
                date: dayInMonth(monthsAgo: 1, day: 15),
                category: .securityDepositRefund,
                amount: 285000,
                paymentMethod: .bankTransfer,
                referenceNumber: "RTGS-HP-REF",
                paymentStatus: .refunded,
                notes: "Refunded after ₹15,000 glass partition restoration"
            )
        ] + (2...7).reversed().map { offset in
            FinancialTransaction(
                transactionCode: String(format: "TXN-HP-R%02d", 8 - offset),
                propertyID: harborID,
                tenantID: vikramID,
                leaseID: vikramLeaseID,
                date: dayInMonth(monthsAgo: offset, day: 1),
                category: .monthlyRent,
                amount: 150000,
                paymentMethod: .bankTransfer,
                referenceNumber: String(format: "NEFT-HP-%03d", 8 - offset),
                paymentStatus: .paid,
                notes: "Monthly office lease payment",
                allocatedMonth: startOfMonth(monthsAgo: offset)
            )
        }

        let vikramTenant = TenantRecord(
            id: vikramID,
            tenantCode: "TEN-601",
            fullName: "Vikram Desai",
            phoneNumber: "+91 98950 22011",
            email: "vikram@desailogistics.in",
            permanentAddress: "48 Shanmugham Road, Ernakulam, Kochi, Kerala 682031",
            emergencyContact: "Aditi Desai · +91 98950 22019",
            isCurrent: false,
            leases: [
                LeaseRecord(
                    id: vikramLeaseID,
                    leaseCode: "LSE-HP-2026",
                    startDate: dayInMonth(monthsAgo: 7, day: 1),
                    endDate: dayInMonth(monthsAgo: 2, day: 28),
                    monthlyRent: 150000,
                    rentalType: .monthly,
                    rentDueDay: 1,
                    status: .completed,
                    renewalInfo: "Relocated to larger headquarters; deposit settled",
                    advanceRent: AdvanceRentDetails(requiredAmount: 0, adjustedAgainstRent: 0),
                    securityDeposit: SecurityDepositDetails(
                        requiredAmount: 300000,
                        deductionsAmount: 15000,
                        deductionNotes: "Glass partition restoration",
                        refundDate: dayInMonth(monthsAgo: 1, day: 15),
                        refundStatus: .refunded
                    )
                )
            ],
            transactions: vikramTransactions
        )

        let harborProperty = Property(
            id: harborID,
            name: "Harbor Point Office",
            category: .commercial,
            unit: "Floor 3",
            location: "Marine Drive, Kochi",
            status: .vacant,
            tenantName: "",
            monthlyRent: 150000,
            rentDueDay: 1,
            leaseStartDate: dayInMonth(monthsAgo: 1, day: 1),
            notes: "Previous tenant vacated last month. Deposit refund settled.",
            createdAt: daysAgo(2),
            rentalType: .monthly,
            tenants: [vikramTenant]
        )

        return [
            lakeviewProperty,
            palmGroveProperty,
            orbitProperty,
            skylineProperty,
            greenMeadowsProperty,
            harborProperty
        ]
    }
}
