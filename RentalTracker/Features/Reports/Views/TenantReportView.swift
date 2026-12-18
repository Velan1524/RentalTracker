//
//  TenantReportView.swift
//  RentalTracker
//
//  Unified screen presenting both:
//  1) Tenant Details (personal profile, property & lease info, advance rent, security deposit)
//  2) Tenant Financial History (overdue/pending summary, monthly rent table, full transactions)
//  with a prominent "Download Tenant Report" button inside both screens.
//

import SwiftUI

struct TenantReportView: View {
    @StateObject private var viewModel: TenantReportViewModel

    init(
        propertyID: UUID,
        tenantID: UUID,
        store: PropertyStore,
        initialTab: TenantReportSectionTab = .details
    ) {
        _viewModel = StateObject(
            wrappedValue: TenantReportViewModel(
                propertyID: propertyID,
                tenantID: tenantID,
                store: store,
                initialTab: initialTab
            )
        )
    }

    var body: some View {
        ScrollView {
            if let report = viewModel.report {
                VStack(spacing: 16) {
                    tenantHeaderBanner(report: report)

                    Picker("Section", selection: $viewModel.selectedTab) {
                        ForEach(TenantReportSectionTab.allCases) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)

                    downloadReportButton

                    switch viewModel.selectedTab {
                    case .details:
                        tenantDetailsContent(report: report)
                    case .financialHistory:
                        financialHistoryContent(report: report)
                    }
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.vertical, 12)
            } else {
                EmptyStateView(
                    symbolName: "person.crop.circle.badge.exclamationmark",
                    title: "Tenant Record Unavailable",
                    message: "This tenant record could not be found for the selected property."
                )
                .padding(.top, 48)
            }
        }
        .background(AppBackground())
        .navigationTitle(viewModel.selectedTab.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    viewModel.prepareNewTransaction()
                } label: {
                    Image(systemName: "plus.circle.fill")
                }
                .accessibilityLabel("Record Transaction")
            }
        }
        .sheet(isPresented: $viewModel.showingReportOptions) {
            if let property = viewModel.property, let tenant = viewModel.tenant {
                PDFReportOptionsView(property: property, tenant: tenant)
            }
        }
        .sheet(isPresented: $viewModel.showingAddTransaction) {
            addTransactionSheet
        }
    }

    // MARK: - Download Tenant Report Button

    private var downloadReportButton: some View {
        Button {
            Haptics.selection()
            viewModel.showingReportOptions = true
        } label: {
            Label("Download Tenant Report", systemImage: "arrow.down.doc.fill")
        }
        .buttonStyle(PrimaryButtonStyle())
    }

    // MARK: - Header Banner

    private func tenantHeaderBanner(report: TenantFinancialReport) -> some View {
        HStack(spacing: 14) {
            ZStack {
                if let data = report.tenant.profilePhotoData, let img = UIImage(data: data) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    Theme.gradient
                    Text(initials(from: report.tenant.fullName))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.white)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(report.tenant.fullName)
                    .font(.headline)
                    .foregroundStyle(Theme.navy)
                Text("\(report.property.name)  ·  \(report.tenant.tenantCode)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Text(report.tenant.statusTag)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(report.tenant.isCurrent ? Theme.financeGreen : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            (report.tenant.isCurrent ? Theme.financeGreen : Color.secondary).opacity(0.12),
                            in: Capsule()
                        )
                    if let lease = report.primaryLease {
                        Text(lease.status.rawValue)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.royalBlue)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    // MARK: - Tab 1: Tenant Details

    @ViewBuilder
    private func tenantDetailsContent(report: TenantFinancialReport) -> some View {
        // Personal Info
        VStack(alignment: .leading, spacing: 12) {
            ReportSectionHeader(
                title: "Tenant Personal Information",
                symbolName: "person.text.rectangle.fill"
            )
            keyValueRow("Tenant ID", report.tenant.tenantCode)
            keyValueRow("Full Name", report.tenant.fullName)
            keyValueRow("Phone Number", PDFFormatter.nonEmpty(report.tenant.phoneNumber))
            keyValueRow("Email Address", PDFFormatter.nonEmpty(report.tenant.email))
            keyValueRow("Permanent Address", PDFFormatter.nonEmpty(report.tenant.permanentAddress))
            keyValueRow("Emergency Contact", PDFFormatter.nonEmpty(report.tenant.emergencyContact))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()

        // Property Info
        VStack(alignment: .leading, spacing: 12) {
            ReportSectionHeader(
                title: "Property Information",
                symbolName: report.property.category.symbolName
            )
            keyValueRow("Property Name", report.property.name)
            keyValueRow("Property ID", report.property.propertyCode)
            keyValueRow("Category", report.property.category.rawValue)
            keyValueRow("Full Address", report.property.fullAddress)
            keyValueRow("Rental Type", report.property.rentalType.rawValue)
            keyValueRow("Occupancy Status", report.property.status.rawValue)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()

        // Lease Info
        VStack(alignment: .leading, spacing: 12) {
            ReportSectionHeader(
                title: "Lease Information",
                subtitle: report.includedLeases.count > 1 ? "\(report.includedLeases.count) lease records" : nil,
                symbolName: "doc.plaintext.fill"
            )

            ForEach(report.includedLeases) { lease in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(lease.leaseCode)
                            .font(.subheadline.weight(.bold))
                        Spacer()
                        Text(lease.status.rawValue)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.royalBlue)
                    }
                    keyValueRow("Lease Start Date", ReportDateFormatter.shortDate(lease.startDate))
                    keyValueRow("Lease End Date", lease.endDate.map(ReportDateFormatter.shortDate) ?? "Ongoing")
                    if let vacated = lease.vacatedDate {
                        keyValueRow("Vacated Date", ReportDateFormatter.shortDate(vacated))
                    }
                    keyValueRow("Total Duration", lease.durationDescription(referenceDate: report.generatedAt))
                    keyValueRow("Monthly Rent", CurrencyFormatter.string(from: lease.monthlyRent))
                    keyValueRow("Payment Due Day", "\(OrdinalFormatter.string(from: lease.rentDueDay)) of every month")
                    keyValueRow("Renewal Info", PDFFormatter.nonEmpty(lease.renewalInfo, fallback: "Not Recorded"))
                }
                .padding(12)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()

        // Advance Rent Details (Separate)
        VStack(alignment: .leading, spacing: 12) {
            ReportSectionHeader(
                title: "Advance Rent Details",
                subtitle: "Tracked separately from security deposit & monthly rent",
                symbolName: "indianrupeesign.arrow.circlepath"
            )
            keyValueRow("Advance Rent Required", CurrencyFormatter.string(from: report.advanceRent.totalRequired))
            keyValueRow("Advance Rent Received", CurrencyFormatter.string(from: report.advanceRent.totalReceived))
            keyValueRow("Adjusted Against Rent", CurrencyFormatter.string(from: report.advanceRent.adjustedAgainstRent))
            keyValueRow("Advance Rent Remaining", CurrencyFormatter.string(from: report.advanceRent.remainingBalance))
            keyValueRow("Payment Date", ReportDateFormatter.optionalDate(report.advanceRent.paymentDate))
            keyValueRow(
                "Transaction References",
                report.advanceRent.transactionReferences.isEmpty ? "Not Recorded" : report.advanceRent.transactionReferences.joined(separator: ", ")
            )

            if !report.advanceRent.adjustmentHistory.isEmpty {
                Divider()
                Text("Advance Adjustment History")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.navy)
                ForEach(report.advanceRent.adjustmentHistory) { adj in
                    HStack {
                        Text(adj.allocatedMonth.map(ReportDateFormatter.monthYear) ?? ReportDateFormatter.shortDate(adj.date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(CurrencyFormatter.string(from: adj.amount))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.financeBlue)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()

        // Security Deposit Details (Separate)
        VStack(alignment: .leading, spacing: 12) {
            ReportSectionHeader(
                title: "Security Deposit Details",
                subtitle: "Refundable non-rental security deposit ledger",
                symbolName: "lock.shield.fill"
            )
            keyValueRow("Security Deposit Required", CurrencyFormatter.string(from: report.securityDeposit.totalRequired))
            keyValueRow("Security Deposit Received", CurrencyFormatter.string(from: report.securityDeposit.totalReceived))
            keyValueRow("Approved Deductions", CurrencyFormatter.string(from: report.securityDeposit.deductionsAmount))
            keyValueRow("Final Refund Amount", CurrencyFormatter.string(from: report.securityDeposit.finalRefundAmount))
            keyValueRow("Amount Refunded", CurrencyFormatter.string(from: report.securityDeposit.amountRefunded))
            keyValueRow("Remaining Balance", CurrencyFormatter.string(from: report.securityDeposit.remainingRefundableAmount))
            keyValueRow("Refund Date", ReportDateFormatter.optionalDate(report.securityDeposit.refundDate, fallback: "Pending / Not Applicable"))
            keyValueRow("Refund Status", report.securityDeposit.refundStatus.rawValue)
            if !report.securityDeposit.deductionNotes.isEmpty {
                keyValueRow("Deduction Notes", report.securityDeposit.deductionNotes)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    // MARK: - Tab 2: Tenant Financial History

    @ViewBuilder
    private func financialHistoryContent(report: TenantFinancialReport) -> some View {
        // Overdue & Pending Summary
        VStack(alignment: .leading, spacing: 12) {
            ReportSectionHeader(
                title: "Monthly Rent & Pending Summary",
                subtitle: "Calculated on \(ReportDateFormatter.shortDate(report.overduePendingSummary.calculationDate))",
                symbolName: "exclamationmark.triangle.fill"
            )
            keyValueRow("Monthly Rent Amount", CurrencyFormatter.string(from: report.primaryLease?.monthlyRent ?? report.property.monthlyRent))
            keyValueRow("Total Rent Paid", CurrencyFormatter.string(from: report.monthlyRentTotals.totalRentCollected))
            keyValueRow("Pending Rent", CurrencyFormatter.string(from: report.monthlyRentTotals.totalPendingRent + report.monthlyRentTotals.totalPartiallyPaidBalance))
            keyValueRow("Overdue Rent", CurrencyFormatter.string(from: report.overduePendingSummary.totalOverdueRent))
            keyValueRow("Last Payment Date", ReportDateFormatter.optionalDate(report.lastRentPaymentDate, fallback: "No Rent Paid Yet"))
            keyValueRow("Next Rent Due Date", ReportDateFormatter.optionalDate(report.nextRentDueDate, fallback: "No Active Lease"))
            keyValueRow("Advance Rent Balance", CurrencyFormatter.string(from: report.overduePendingSummary.outstandingAdvanceBalance))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()

        // Complete Monthly Rent History Table
        VStack(alignment: .leading, spacing: 12) {
            ReportSectionHeader(
                title: "Monthly Rent History",
                subtitle: "\(report.monthlyRentRecords.count) billing months",
                symbolName: "calendar.badge.clock"
            )

            MonthlyRentTableView(
                records: report.monthlyRentRecords,
                totals: report.monthlyRentTotals
            )
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()

        // Complete Transaction History
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ReportSectionHeader(
                    title: "Transaction History",
                    subtitle: "\(report.transactions.count) chronological entries",
                    symbolName: "list.bullet.rectangle.portrait.fill"
                )
                Spacer()
                Button {
                    viewModel.prepareNewTransaction()
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
            }

            if report.transactions.isEmpty {
                Text("No financial transactions recorded for this tenant yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                ForEach(report.transactions) { txn in
                    TransactionHistoryRowView(transaction: txn)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    // MARK: - Add Transaction Sheet

    private var addTransactionSheet: some View {
        NavigationStack {
            Form {
                Section("Transaction Details") {
                    Picker("Category", selection: $viewModel.newTxnCategory) {
                        ForEach(TransactionCategory.allCases) { category in
                            Text(category.rawValue).tag(category)
                        }
                    }

                    TextField("Amount (₹)", text: $viewModel.newTxnAmountText)
                        .keyboardType(.decimalPad)

                    DatePicker("Transaction Date", selection: $viewModel.newTxnDate, displayedComponents: .date)

                    Picker("Payment Method", selection: $viewModel.newTxnMethod) {
                        ForEach(PaymentMethod.allCases) { method in
                            Text(method.rawValue).tag(method)
                        }
                    }

                    Picker("Payment Status", selection: $viewModel.newTxnStatus) {
                        ForEach(TransactionStatus.allCases) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }
                }

                if viewModel.newTxnCategory.countsTowardMonthlyRent {
                    Section("Rent Allocation") {
                        Toggle("Allocate to Specific Rent Month", isOn: $viewModel.includeAllocatedMonth)
                        if viewModel.includeAllocatedMonth {
                            DatePicker("Rent Month", selection: $viewModel.newTxnAllocatedMonth, displayedComponents: .date)
                        }
                    }
                }

                Section("Reference & Notes") {
                    TextField("Reference Number (UPI / NEFT / Receipt)", text: $viewModel.newTxnReference)
                    TextField("Notes (optional)", text: $viewModel.newTxnNotes)
                }

                if let error = viewModel.txnErrorMessage {
                    Section {
                        Text(error)
                            .foregroundStyle(.red)
                            .font(.caption)
                    }
                }
            }
            .navigationTitle("Record Transaction")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { viewModel.showingAddTransaction = false }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        if viewModel.saveNewTransaction() {
                            Haptics.success()
                            viewModel.showingAddTransaction = false
                        } else {
                            Haptics.warning()
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - Helpers

    private func keyValueRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 10)
            Text(value)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.trailing)
        }
    }

    private func initials(from name: String) -> String {
        let letters = name.split(separator: " ").prefix(2).compactMap { $0.first.map { String($0).uppercased() } }
        return letters.isEmpty ? "T" : letters.joined()
    }
}
