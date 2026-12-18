//
//  RentalTrackerTests.swift
//  RentalTrackerTests
//

import Foundation
import Testing
import PDFKit
import FirebaseCore
import FirebaseAuth
@testable import RentalTracker

struct RentalTrackerTests {

    @Test func firebaseConfigurationAndURLSchemeMatchProject() throws {
        FirebaseAuthService.configureIfNeeded()
        #expect(Bundle.main.bundleIdentifier == "com.company.leaseTracker")

        let app = try #require(FirebaseApp.app())
        #expect(app.options.projectID == "lease-tracker-4529b")
        #expect(app.options.bundleID == "com.company.leaseTracker")

        let plistURL = try #require(Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist"))
        let plistData = try Data(contentsOf: plistURL)
        let plist = try #require(PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any])
        let reversedClientID = try #require(plist["REVERSED_CLIENT_ID"] as? String)

        let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        let configuredSchemes = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        #expect(configuredSchemes.contains(reversedClientID))
    }

    @Test func emailAndPasswordValidationRules() {
        #expect(AuthValidation.isValidEmail("owner@lease-tracker.com"))
        #expect(AuthValidation.isValidEmail("private.user@privaterelay.appleid.com"))
        #expect(!AuthValidation.isValidEmail("not-an-email"))
        #expect(!AuthValidation.isValidEmail("missing@domain"))

        #expect(AuthValidation.validatePassword("short") != nil)
        #expect(AuthValidation.validatePassword("alllowercase1!") != nil)
        #expect(AuthValidation.validatePassword("ALLUPPERCASE1!") != nil)
        #expect(AuthValidation.validatePassword("NoDigitsHere!") != nil)
        #expect(AuthValidation.validatePassword("SecurePass1") != nil)
        #expect(AuthValidation.validatePassword("SecurePass1!") == nil)
    }

    @MainActor
    @Test func appleSignInNonceAndSha256() {
        let testKeychain = KeychainStore(service: "com.company.leaseTracker.tests.\(UUID().uuidString)")
        let manager = AppleSignInManager(keychain: testKeychain)

        let nonce1 = manager.randomNonceString()
        let nonce2 = manager.randomNonceString()
        #expect(nonce1.count == 32)
        #expect(nonce2.count == 32)
        #expect(nonce1 != nonce2)

        let hash = manager.sha256("abc")
        #expect(hash == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @MainActor
    @Test func userProfileDeduplicationAndAppleNamePersistence() async {
        let testService = "com.company.leaseTracker.tests.\(UUID().uuidString)"
        let keychain = KeychainStore(service: testService)
        let profileService = UserProfileService(keychain: keychain, baseURL: nil)

        let uid = "firebase-uid-apple-123"
        let first = await profileService.upsertAndSyncProfile(
            firebaseUID: uid,
            fullName: "Jordan Patel",
            email: "xyz123@privaterelay.appleid.com",
            authProvider: .apple,
            profileImageURL: nil,
            creationDate: Date(timeIntervalSince1970: 1_700_000_000)
        )
        #expect(first.firebaseUID == uid)
        #expect(first.fullName == "Jordan Patel")
        #expect(first.authProvider == .apple)

        // Subsequent Apple login returns nil fullName and nil email; both must be preserved without duplication.
        let second = await profileService.upsertAndSyncProfile(
            firebaseUID: uid,
            fullName: nil,
            email: nil,
            authProvider: .apple,
            profileImageURL: nil,
            creationDate: nil
        )
        #expect(second.firebaseUID == uid)
        #expect(second.fullName == "Jordan Patel")
        #expect(second.email == "xyz123@privaterelay.appleid.com")
        #expect(second.createdAt == Date(timeIntervalSince1970: 1_700_000_000))

        keychain.setBiometricEnabled(true, for: uid)
        #expect(keychain.isBiometricEnabled(for: uid))
        keychain.clearActiveSession()
        #expect(keychain.activeFirebaseUID == nil)
    }

    @MainActor
    @Test func authenticationViewModelValidationAndNavigation() async {
        let authManager = AuthenticationManager(
            keychain: KeychainStore(service: "com.company.leaseTracker.tests.\(UUID().uuidString)"),
            profileService: UserProfileService(
                keychain: KeychainStore(service: "com.company.leaseTracker.tests.\(UUID().uuidString)"),
                baseURL: nil
            )
        )
        let vm = AuthenticationViewModel(manager: authManager)

        vm.selectedLandingTab = .signUp
        vm.openEmailFlow()
        #expect(vm.emailPath == [.signUp])

        vm.fullName = "Alex Morgan"
        vm.email = "alex@example.com"
        vm.password = "StrongPass1!"
        vm.confirmPassword = "MismatchPass1!"
        await vm.signUpWithEmail()
        #expect(vm.errorMessage == "Passwords do not match.")

        vm.navigateToLogin()
        #expect(vm.emailPath == [.login])
        #expect(vm.password.isEmpty)

        vm.navigateToForgotPassword()
        #expect(vm.emailPath.last == .forgotPassword)

        vm.resetEmail = "invalid-email"
        await vm.sendPasswordReset()
        #expect(vm.resetErrorMessage == "Please enter a valid email address.")

        // Inline mode switching resets transient password/error state while preserving email
        vm.email = "owner@lease-tracker.com"
        vm.password = "TempPass1!"
        vm.confirmPassword = "TempPass1!"
        vm.errorMessage = "Previous error"
        vm.switchLandingMode(to: .login)
        #expect(vm.selectedLandingTab == .login)
        #expect(vm.email == "owner@lease-tracker.com")
        #expect(vm.password.isEmpty)
        #expect(vm.confirmPassword.isEmpty)
        #expect(vm.errorMessage == nil)

        // Login validation catches empty password and invalid email directly on AuthViewModel
        await vm.loginWithEmail()
        #expect(vm.errorMessage == "Please enter your password.")

        vm.email = "bad-email"
        await vm.loginWithEmail()
        #expect(vm.errorMessage == "Please enter a valid email address.")

        // Forgot password prefills typed email
        vm.email = "  landlord@example.com  "
        vm.navigateToForgotPassword()
        #expect(vm.resetEmail == "landlord@example.com")
    }

    @MainActor
    @Test func propertyStorePreservesExistingPortfolioFeatures() {
        let repo = PropertyRepository(fileName: "properties-test-\(UUID().uuidString).json")
        let store = PropertyStore(repository: repo)
        let dashboard = DashboardViewModel(store: store)
        #expect(!store.properties.isEmpty)
        #expect(dashboard.monthlyIncome > 0)
    }

    // MARK: - Tenant PDF Reporting & Financial Accuracy Tests

    @Test func filenameSanitizationAndIndianCurrencyFormatting() {
        let date = Date(timeIntervalSince1970: 1_780_000_000) // 2026
        let filename = PDFFormatter.fileName(
            propertyName: "Green Villa / #12",
            tenantName: "Karthik R.",
            reportType: "Rental_History",
            date: date
        )
        #expect(filename == "GreenVilla12_KarthikR_Rental_History_2026.pdf")
        #expect(!filename.contains("/"))

        let formatted = CurrencyFormatter.string(from: 28000)
        #expect(formatted.contains("₹"))
        #expect(formatted.contains("28,000"))
    }

    @Test func currentApartmentTenantPDFGeneration() throws {
        let properties = SampleData.properties()
        let apartment = try #require(properties.first { $0.category == .apartment && $0.name == "Lakeview Residency" })
        let tenant = try #require(apartment.currentTenant)

        let report = TenantReportService.generateReport(property: apartment, tenant: tenant)
        #expect(report.monthlyRentTotals.paidMonthsCount >= 6)
        #expect(report.monthlyRentTotals.partiallyPaidMonthsCount == 1)
        #expect(report.advanceRent.totalReceived == 32000)
        #expect(report.securityDeposit.totalReceived == 64000)

        let generated = try PDFReportService.generatePDF(for: report)
        #expect(FileManager.default.fileExists(atPath: generated.fileURL.path))
        let pdf = try #require(PDFDocument(url: generated.fileURL))
        #expect(pdf.pageCount >= 1)

        let fullText = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
        #expect(fullText.contains("TENANT RENTAL & FINANCIAL"))
        #expect(fullText.contains("Ananya Rao"))
        #expect(fullText.contains("Lakeview Residency"))
        #expect(fullText.contains("Partially Paid"))
        #expect(fullText.contains("Page 1 of \(pdf.pageCount)"))
    }

    @Test func villaCurrentAndPreviousTenantIsolationAndMultiPagePDF() throws {
        let properties = SampleData.properties()
        let villa = try #require(properties.first { $0.category == .villa && $0.name == "Palm Grove Villa" })
        let currentTenant = try #require(villa.currentTenant)
        let previousTenant = try #require(villa.previousTenants.first { $0.fullName == "Arun Kumar" })

        // Current tenant (Rahul Menon): overdue, partial, advance adjustment, multi-page
        let currentReport = TenantReportService.generateReport(property: villa, tenant: currentTenant)
        #expect(currentReport.monthlyRentTotals.overdueMonthsCount >= 1)
        #expect(currentReport.monthlyRentTotals.partiallyPaidMonthsCount == 1)
        #expect(currentReport.advanceRent.totalReceived == 85000)
        #expect(currentReport.advanceRent.adjustedAgainstRent == 42500)
        #expect(currentReport.advanceRent.remainingBalance == 42500)
        #expect(currentReport.overduePendingSummary.totalOverdueRent == currentReport.monthlyRentTotals.totalOverdueRent)

        let currentPDF = try PDFReportService.generatePDF(for: currentReport)
        #expect(currentPDF.pageCount >= 2)
        let currentText = try #require(PDFDocument(data: currentPDF.data)).string ?? ""
        #expect(currentText.contains("Rahul Menon"))
        #expect(!currentText.contains("Arun Kumar"))

        // Previous tenant (Arun Kumar): completed lease, deposit deductions + refund, isolated from Rahul Menon
        let prevReport = TenantReportService.generateReport(property: villa, tenant: previousTenant)
        #expect(prevReport.securityDeposit.totalReceived == 150000)
        #expect(prevReport.securityDeposit.deductionsAmount == 5000)
        #expect(prevReport.securityDeposit.finalRefundAmount == 145000)
        #expect(prevReport.securityDeposit.amountRefunded == 145000)
        #expect(prevReport.securityDeposit.remainingRefundableAmount == 0)
        #expect(prevReport.securityDeposit.refundStatus == .refunded)

        let prevPDF = try PDFReportService.generatePDF(for: prevReport)
        let prevText = try #require(PDFDocument(data: prevPDF.data)).string ?? ""
        #expect(prevText.contains("Arun Kumar"))
        #expect(!prevText.contains("Rahul Menon"))
    }

    @Test func noTransactionHistoryAndEmptyLedgerHandlesGracefully() throws {
        let properties = SampleData.properties()
        let studio = try #require(properties.first { $0.category == .studio && $0.name == "Skyline Studio" })
        let tenant = try #require(studio.tenants.first)

        let report = TenantReportService.generateReport(property: studio, tenant: tenant)
        #expect(report.transactions.isEmpty)
        #expect(report.monthlyRentTotals.totalRentCollected == 0)
        #expect(report.advanceRent.totalReceived == 0)
        #expect(report.securityDeposit.totalReceived == 0)

        let generated = try PDFReportService.generatePDF(for: report)
        let doc = try #require(PDFDocument(data: generated.data))
        #expect(doc.pageCount >= 1)
        let text = doc.string ?? ""
        #expect(text.contains("No financial transactions recorded"))
    }

    @Test func noDoubleCountingAndReportFilterModes() throws {
        let properties = SampleData.properties()
        let villa = try #require(properties.first { $0.name == "Palm Grove Villa" })
        let rahul = try #require(villa.currentTenant)

        let txnOnly = TenantReportService.generateReport(
            property: villa,
            tenant: rahul,
            filter: ReportFilterConfiguration(
                filterType: .transactionsOnly,
                startDate: Date().addingTimeInterval(-86400 * 365),
                endDate: Date()
            )
        )
        #expect(!txnOnly.includesMonthlyRentSection)
        #expect(txnOnly.monthlyRentRecords.isEmpty)
        #expect(!txnOnly.transactions.isEmpty)

        let now = Date()
        let customFilter = ReportFilterConfiguration(
            filterType: .customDateRange,
            startDate: now.addingTimeInterval(-86400 * 45),
            endDate: now
        )
        let customReport = TenantReportService.generateReport(property: villa, tenant: rahul, filter: customFilter)
        #expect(customReport.monthlyRentRecords.count <= 3)

        var dupTenant = rahul
        if let rentTxn = dupTenant.transactions.first(where: { $0.category == .monthlyRent }) {
            dupTenant.transactions.append(rentTxn)
        }
        let baselineReport = TenantReportService.generateReport(property: villa, tenant: rahul)
        let dedupedReport = TenantReportService.generateReport(property: villa, tenant: dupTenant)
        #expect(baselineReport.monthlyRentTotals.totalRentCollected == dedupedReport.monthlyRentTotals.totalRentCollected)
    }

    // MARK: - Finance Redesign Scenarios (Scenarios 1 - 7)

    @MainActor
    @Test func scenario1CurrentTenantFiveMonthsPaidSeparatesAdvanceAndDeposit() throws {
        let repo = PropertyRepository(fileName: "properties-s1-\(UUID().uuidString).json")
        let store = PropertyStore(repository: repo)
        let gm = try #require(store.properties.first { $0.name == "Green Meadows" })
        let priya = try #require(gm.currentTenant)

        let report = TenantReportService.generateReport(property: gm, tenant: priya)
        #expect(report.monthlyRentTotals.paidMonthsCount >= 5)
        #expect(report.monthlyRentTotals.totalRentCollected == 27500 * 5) // Security deposit ₹55,000 NOT included!
        #expect(report.securityDeposit.totalReceived == 55000)
        #expect(report.advanceRent.totalReceived == 0)
        #expect(report.lastRentPaymentDate != nil)
    }

    @MainActor
    @Test func scenario2And3And6VacateWithDeductionsAndAssignNewTenantPreservingHistory() throws {
        let repo = PropertyRepository(fileName: "properties-s236-\(UUID().uuidString).json")
        let store = PropertyStore(repository: repo)
        let lakeview = try #require(store.properties.first { $0.name == "Lakeview Residency" })
        let ananya = try #require(lakeview.currentTenant)

        // Scenario 6: Ananya vacates with ₹4,000 painting deduction and ₹60,000 deposit refund
        store.markTenantVacated(
            tenantID: ananya.id,
            in: lakeview.id,
            vacatedDate: Date(),
            refundStatus: .refunded,
            deductionsAmount: 4000,
            deductionNotes: "Wall repainting",
            refundDate: Date(),
            recordRefundTransactionAmount: 60000,
            refundPaymentMethod: .bankTransfer,
            refundReference: "NEFT-LV-REF01"
        )

        // Scenario 7: Property is now vacant with no current tenant, yet previous tenant preserved
        let vacantProp = try #require(store.property(with: lakeview.id))
        #expect(vacantProp.status == .vacant)
        #expect(vacantProp.currentTenant == nil)
        #expect(vacantProp.previousTenants.count == 1)

        let ananyaAfterVacate = try #require(vacantProp.previousTenants.first)
        let ananyaReport = TenantReportService.generateReport(property: vacantProp, tenant: ananyaAfterVacate)
        #expect(ananyaReport.securityDeposit.totalReceived == 64000)
        #expect(ananyaReport.securityDeposit.deductionsAmount == 4000)
        #expect(ananyaReport.securityDeposit.finalRefundAmount == 60000)
        #expect(ananyaReport.securityDeposit.amountRefunded == 60000)
        #expect(ananyaReport.securityDeposit.refundStatus == .refunded)

        // Scenario 2 & 3: New tenant moves in; Ananya's previous lease & rent remain preserved
        store.assignNewTenant(
            in: lakeview.id,
            fullName: "Karthik Subramanian",
            phoneNumber: "+91 99801 11223",
            monthlyRent: 35000,
            rentDueDay: 5,
            startDate: Date(),
            endDate: Calendar.current.date(byAdding: .month, value: 11, to: Date()),
            advanceRequired: 35000,
            advanceReceived: 35000,
            depositRequired: 70000,
            depositReceived: 70000
        )

        let reoccupied = try #require(store.property(with: lakeview.id))
        #expect(reoccupied.status == .occupied)
        #expect(reoccupied.currentTenant?.fullName == "Karthik Subramanian")
        #expect(reoccupied.previousTenants.contains(where: { $0.fullName == "Ananya Rao" }))
        // Historical rent for Ananya stayed at 32,000 while new tenant Karthik is 35,000
        let preservedAnanya = try #require(reoccupied.previousTenants.first { $0.fullName == "Ananya Rao" })
        #expect(preservedAnanya.primaryLease?.monthlyRent == 32000)
        #expect(reoccupied.currentTenant?.primaryLease?.monthlyRent == 35000)
    }

    @MainActor
    @Test func scenario5FutureRentIsPendingNotOverdueAndTransactionFilteringWorks() throws {
        let repo = PropertyRepository(fileName: "properties-s5-\(UUID().uuidString).json")
        let store = PropertyStore(repository: repo)

        // Create a property with a lease starting next month / due day 28 in the future
        let futureStart = Calendar.current.date(byAdding: .day, value: 2, to: Date()) ?? Date()
        store.assignNewTenant(
            in: try #require(store.properties.first { $0.name == "Skyline Studio" }).id,
            fullName: "Future Pending Tenant",
            phoneNumber: "+91 90000 00000",
            monthlyRent: 20000,
            rentDueDay: 28,
            startDate: futureStart,
            endDate: nil,
            advanceRequired: 20000,
            advanceReceived: 20000,
            depositRequired: 40000,
            depositReceived: 40000
        )

        let studio = try #require(store.properties.first { $0.name == "Skyline Studio" })
        let tenant = try #require(studio.currentTenant)
        // Reference date BEFORE the lease's 28th due day ensures future rent is Pending, not Overdue
        let beforeDueRef = Calendar.current.date(from: DateComponents(
            year: Calendar.current.component(.year, from: futureStart),
            month: Calendar.current.component(.month, from: futureStart),
            day: 1
        )) ?? futureStart
        let report = TenantReportService.generateReport(property: studio, tenant: tenant, referenceDate: beforeDueRef)
        #expect(report.monthlyRentTotals.totalOverdueRent == 0)

        // Verify TransactionHistoryViewModel filtering
        let txnVM = TransactionHistoryViewModel(store: store)
        txnVM.selectedCategory = .securityDeposit
        #expect(!txnVM.filteredItems.isEmpty)
        #expect(txnVM.filteredItems.allSatisfy { $0.transaction.category == .securityDeposit })
    }
}
