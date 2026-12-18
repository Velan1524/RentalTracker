//
//  PropertyDetailView.swift
//  RentalTracker
//
//  Redesigned Property Details & Finance Management screen with 7 structured sections:
//  1. Property Overview
//  2. Current Tenant
//  3. Financial Overview (6 KPI Cards + Advance / Monthly Rent breakdown)
//  4. Rent Payment History (Month-wise schedule with payment dates & quick payment)
//  5. Property Rental History (Current & previous tenants preserved cleanly)
//  6. Security Deposit (Deposit, deductions, refundable balance & refund management)
//  7. Recent Transactions + Download Tenant Report PDF Export
//

import SwiftUI

struct PropertyDetailView: View {
    @StateObject private var viewModel: PropertyDetailViewModel
    @Environment(\.dismiss) private var dismiss

    private let store: PropertyStore
    private let financeGridColumns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    init(propertyID: UUID, store: PropertyStore) {
        self.store = store
        _viewModel = StateObject(wrappedValue: PropertyDetailViewModel(propertyID: propertyID, store: store))
    }

    var body: some View {
        ScrollView {
            if let property = viewModel.property {
                VStack(spacing: 18) {
                    section1PropertyOverview(for: property)
                    section2CurrentTenant(for: property)
                    section3FinancialOverview(for: property)
                    section4RentPaymentHistory(for: property)
                    section5PropertyRentalHistory(for: property)
                    section6SecurityDeposit(for: property)
                    section7RecentTransactions(for: property)
                    downloadTenantReportSection(for: property)
                    deleteButton
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.vertical, 12)
            }
        }
        .background(AppBackground())
        .navigationTitle(viewModel.property?.name ?? "Property Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Edit") {
                    viewModel.showingEditor = true
                }
                .disabled(viewModel.property == nil)
            }
        }
        .sheet(isPresented: $viewModel.showingEditor) {
            if let property = viewModel.property {
                PropertyFormView(store: store, mode: .edit(property))
            }
        }
        .sheet(isPresented: $viewModel.showingReportOptions) {
            if let property = viewModel.property, let tenant = viewModel.selectedTenant {
                PDFReportOptionsView(property: property, tenant: tenant)
            }
        }
        .sheet(isPresented: $viewModel.showingRecordPaymentSheet) {
            recordRentPaymentSheet
        }
        .sheet(isPresented: $viewModel.showingDepositRefundSheet) {
            depositRefundManagementSheet
        }
        .sheet(isPresented: $viewModel.showingAssignTenantSheet) {
            assignNewTenantSheet
        }
        .sheet(isPresented: $viewModel.showingVacateSheet) {
            vacateTenantSheet
        }
        .sheet(item: $viewModel.selectedMonthDetail) { record in
            monthlyRecordDetailSheet(record)
        }
        .confirmationDialog(
            "Delete this property?",
            isPresented: $viewModel.showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Property", role: .destructive) {
                Haptics.warning()
                viewModel.deleteProperty()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Use this for sold, vacated or obsolete records. This can't be undone.")
        }
        .onReceive(viewModel.$property) { property in
            if property == nil {
                dismiss()
            }
        }
    }

    // MARK: - SECTION 1: PROPERTY OVERVIEW

    private func section1PropertyOverview(for property: Property) -> some View {
        VStack(spacing: 14) {
            Color.clear
                .frame(height: 200)
                .overlay {
                    if let data = property.photoData, let photo = UIImage(data: data) {
                        Image(uiImage: photo)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(property.category.thumbnailName)
                            .resizable()
                            .scaledToFill()
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    ZStack(alignment: .bottomLeading) {
                        LinearGradient(
                            colors: [Color.clear, Color.black.opacity(0.75)],
                            startPoint: .center,
                            endPoint: .bottom
                        )

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                StatusBadge(status: property.status)
                                    .background(Color.white, in: Capsule())

                                Text(property.category.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Color.white.opacity(0.20), in: Capsule())
                            }

                            Text(property.name)
                                .font(.system(.title2, design: .rounded).weight(.bold))
                                .foregroundStyle(Color.white)
                                .lineLimit(2)

                            Label(property.locationDescription, systemImage: "mappin.and.ellipse")
                                .font(.subheadline)
                                .foregroundStyle(Color.white.opacity(0.92))
                                .lineLimit(1)
                        }
                        .padding(16)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: Color.black.opacity(0.12), radius: 12, x: 0, y: 6)

            DetailCard(title: "Property Overview", subtitle: "Section 1 · \(property.propertyCode)") {
                DetailRow(symbolName: property.category.symbolName, title: "Category", value: property.category.rawValue)
                DetailRow(symbolName: "mappin.and.ellipse", title: "Location", value: property.location)
                if !property.unit.isEmpty {
                    DetailRow(symbolName: "number", title: "Unit / Flat", value: property.unit)
                }
                DetailRow(symbolName: "repeat", title: "Rental Type", value: property.rentalType.rawValue)
                DetailRow(
                    symbolName: property.status.symbolName,
                    title: "Occupancy Status",
                    value: property.status.rawValue,
                    valueColor: property.status.color
                )
            }
        }
    }

    // MARK: - SECTION 2: CURRENT TENANT

    private func section2CurrentTenant(for property: Property) -> some View {
        DetailCard(title: "Current Tenant", subtitle: "Section 2 · Active Lease & Contact") {
            if let tenant = property.currentTenant, let lease = tenant.primaryLease {
                DetailRow(symbolName: "person.fill", title: "Tenant Name", value: tenant.fullName)
                DetailRow(
                    symbolName: "phone.fill",
                    title: "Phone Number",
                    value: PDFFormatter.nonEmpty(tenant.phoneNumber)
                )
                DetailRow(symbolName: "calendar", title: "Lease Start Date", value: ReportDateFormatter.shortDate(lease.startDate))
                DetailRow(
                    symbolName: "calendar.badge.checkmark",
                    title: "Lease End Date",
                    value: lease.endDate.map(ReportDateFormatter.shortDate) ?? "Ongoing"
                )
                DetailRow(
                    symbolName: "indianrupeesign.circle.fill",
                    title: "Monthly Rent",
                    value: CurrencyFormatter.string(from: lease.monthlyRent),
                    valueColor: Theme.financeBlue
                )

                HStack(spacing: 10) {
                    Button {
                        Haptics.selection()
                        viewModel.selectTenant(tenant)
                        viewModel.prepareRecordPayment()
                    } label: {
                        Label("Record Payment", systemImage: "plus.circle.fill")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.royalBlue)

                    Button {
                        Haptics.selection()
                        viewModel.prepareVacateCurrentTenant()
                    } label: {
                        Label("Vacate Tenant", systemImage: "rectangle.portrait.and.arrow.right")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.financeOrange)
                }
                .padding(.top, 4)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("No active tenant is currently occupying this property.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Button {
                        Haptics.selection()
                        viewModel.prepareAssignNewTenant()
                    } label: {
                        Label("Assign New Tenant & Lease", systemImage: "person.badge.plus")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.royalBlue)
                }
            }
        }
    }

    // MARK: - SECTION 3: FINANCIAL OVERVIEW

    private func section3FinancialOverview(for property: Property) -> some View {
        let report = viewModel.activeDashboardReport
        let tenant = viewModel.selectedTenant
        let monthlyRent = report?.primaryLease?.monthlyRent ?? property.monthlyRent
        let collected = report?.monthlyRentTotals.totalRentCollected ?? 0
        let advanceReceived = report?.advanceRent.totalReceived ?? 0
        let depositReceived = report?.securityDeposit.totalReceived ?? 0
        let pendingRent = (report?.monthlyRentTotals.totalPendingRent ?? 0) + (report?.monthlyRentTotals.totalPartiallyPaidBalance ?? 0)
        let overdueRent = report?.monthlyRentTotals.totalOverdueRent ?? 0

        let subtitle: String = {
            if let tenant {
                return "Section 3 · Viewing \(tenant.fullName) (\(tenant.statusTag))"
            }
            return "Section 3 · Property Ledger"
        }()

        return DetailCard(title: "Financial Overview", subtitle: subtitle) {
            LazyVGrid(columns: financeGridColumns, spacing: 10) {
                FinanceOverviewCard(
                    title: "Monthly Rent",
                    value: CurrencyFormatter.string(from: monthlyRent),
                    symbolName: "indianrupeesign.circle.fill",
                    accent: Theme.financeBlue
                )
                FinanceOverviewCard(
                    title: "Total Rent Collected",
                    value: CurrencyFormatter.string(from: collected),
                    symbolName: "checkmark.seal.fill",
                    accent: Theme.financeGreen
                )
                FinanceOverviewCard(
                    title: "Advance Rent Received",
                    value: CurrencyFormatter.string(from: advanceReceived),
                    symbolName: "arrow.up.forward.circle.fill",
                    accent: Theme.navy
                )
                FinanceOverviewCard(
                    title: "Security Deposit Received",
                    value: CurrencyFormatter.string(from: depositReceived),
                    symbolName: "lock.shield.fill",
                    accent: Theme.financeBlue
                )
                FinanceOverviewCard(
                    title: "Pending Rent",
                    value: CurrencyFormatter.string(from: pendingRent),
                    symbolName: "clock.badge.exclamationmark",
                    accent: Theme.financeOrange
                )
                FinanceOverviewCard(
                    title: "Overdue Rent",
                    value: CurrencyFormatter.string(from: overdueRent),
                    symbolName: "exclamationmark.triangle.fill",
                    accent: Theme.financeRed
                )
            }

            if let report {
                Divider().padding(.vertical, 2)

                // Clear separation: Advance Rent & Monthly Rent Dates
                VStack(spacing: 8) {
                    DetailRow(
                        symbolName: "calendar.badge.checkmark",
                        title: "Last Payment Date",
                        value: ReportDateFormatter.optionalDate(report.lastRentPaymentDate, fallback: "No Rent Paid Yet")
                    )
                    DetailRow(
                        symbolName: "bell.fill",
                        title: "Next Rent Due Date",
                        value: viewModel.nextDueText ?? "No Active Lease",
                        valueColor: viewModel.nextDueText == nil ? .secondary : Theme.royalBlue
                    )
                    DetailRow(
                        symbolName: "banknote",
                        title: "Advance Rent Required / Remaining",
                        value: "\(CurrencyFormatter.string(from: report.advanceRent.totalRequired)) / \(CurrencyFormatter.string(from: report.advanceRent.remainingBalance))",
                        valueColor: Theme.navy
                    )
                }

                if !report.advanceRent.adjustmentHistory.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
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
                    .padding(10)
                    .background(Theme.royalBlue.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    // MARK: - SECTION 4: RENT PAYMENT HISTORY

    private func section4RentPaymentHistory(for property: Property) -> some View {
        let report = viewModel.activeDashboardReport
        return DetailCard(
            title: "Rent Payment History",
            subtitle: "Section 4 · Month-Wise Schedule",
            trailingButton: {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.isRentHistoryExpanded.toggle()
                    }
                } label: {
                    Image(systemName: viewModel.isRentHistoryExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.navy)
                        .padding(6)
                        .background(Theme.navy.opacity(0.08), in: Circle())
                }
            }
        ) {
            if let report {
                if viewModel.isRentHistoryExpanded {
                    HStack(spacing: 8) {
                        SummaryChip(label: "Paid", count: "\(report.monthlyRentTotals.paidMonthsCount) mo", color: Theme.financeGreen)
                        SummaryChip(label: "Pending", count: "\(report.monthlyRentTotals.combinedPendingMonthsCount) mo", color: Theme.financeOrange)
                        SummaryChip(label: "Overdue", count: "\(report.monthlyRentTotals.overdueMonthsCount) mo", color: Theme.financeRed)
                    }

                    if report.monthlyRentRecords.isEmpty {
                        Text("No monthly rent billing cycles generated yet.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(report.monthlyRentRecords.reversed().enumerated()), id: \.element.id) { idx, record in
                                Button {
                                    viewModel.selectedMonthDetail = record
                                } label: {
                                    HStack(spacing: 10) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(record.monthLabel)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            if let paidOn = record.paymentDate {
                                                Text("Paid on \(ReportDateFormatter.shortDate(paidOn))")
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            } else {
                                                Text("Due \(ReportDateFormatter.shortDate(record.dueDate))")
                                                    .font(.caption2)
                                                    .foregroundStyle(record.status == .overdue ? Theme.financeRed : .secondary)
                                            }
                                        }

                                        Spacer()

                                        VStack(alignment: .trailing, spacing: 3) {
                                            Text(CurrencyFormatter.string(from: record.amountPaid > 0 ? record.amountPaid : record.rentDue))
                                                .font(.subheadline.weight(.bold).monospacedDigit())
                                                .foregroundStyle(.primary)
                                            MonthlyStatusPill(status: record.status)
                                        }
                                    }
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 10)
                                    .background(idx % 2 == 0 ? Color.clear : Color(.tertiarySystemGroupedBackground).opacity(0.6))
                                }
                                .buttonStyle(.plain)

                                if idx < report.monthlyRentRecords.count - 1 {
                                    Divider()
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color(.separator).opacity(0.35), lineWidth: 0.8)
                        )

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Expected: \(CurrencyFormatter.string(from: report.monthlyRentTotals.totalRentExpected))")
                                Text("Collected: \(CurrencyFormatter.string(from: report.monthlyRentTotals.totalRentCollected))")
                                    .foregroundStyle(Theme.financeGreen)
                            }
                            .font(.caption.weight(.semibold))

                            Spacer()

                            Button {
                                Haptics.selection()
                                viewModel.prepareRecordPayment()
                            } label: {
                                Label("Record Rent", systemImage: "plus")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(Theme.royalBlue)
                        }
                    }
                } else {
                    Text("\(report.monthlyRentRecords.count) billing months · Collected \(CurrencyFormatter.string(from: report.monthlyRentTotals.totalRentCollected))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Select or assign a tenant to view monthly rent history.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - SECTION 5: PROPERTY RENTAL HISTORY

    private func section5PropertyRentalHistory(for property: Property) -> some View {
        let summaries = viewModel.rentalHistorySummaries
        return DetailCard(
            title: "Property Rental History",
            subtitle: "Section 5 · Current & Previous Occupants (\(summaries.count))",
            trailingButton: {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.isRentalHistoryExpanded.toggle()
                    }
                } label: {
                    Image(systemName: viewModel.isRentalHistoryExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.navy)
                        .padding(6)
                        .background(Theme.navy.opacity(0.08), in: Circle())
                }
            }
        ) {
            if summaries.isEmpty {
                Text("No tenant occupancy history recorded for this property yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if viewModel.isRentalHistoryExpanded {
                VStack(spacing: 12) {
                    ForEach(summaries) { summary in
                        let isSelected = viewModel.selectedTenant?.id == summary.tenant.id
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(summary.tenant.fullName)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(Theme.navy)
                                        Text(summary.tenant.statusTag)
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(summary.tenant.isCurrent ? Theme.financeGreen : .secondary)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(
                                                (summary.tenant.isCurrent ? Theme.financeGreen : Color.secondary).opacity(0.12),
                                                in: Capsule()
                                            )
                                    }
                                    Text(summary.rentalPeriodText)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Button {
                                    Haptics.selection()
                                    viewModel.selectTenant(summary.tenant)
                                } label: {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(isSelected ? Theme.royalBlue : .secondary)
                                }
                            }

                            LazyVGrid(columns: financeGridColumns, spacing: 6) {
                                HistoryMiniStat(label: "Monthly Rent", value: CurrencyFormatter.string(from: summary.lease?.monthlyRent ?? 0))
                                HistoryMiniStat(label: "Total Collected", value: CurrencyFormatter.string(from: summary.report.monthlyRentTotals.totalRentCollected))
                                HistoryMiniStat(label: "Advance Received", value: CurrencyFormatter.string(from: summary.report.advanceRent.totalReceived))
                                HistoryMiniStat(label: "Deposit Received", value: CurrencyFormatter.string(from: summary.report.securityDeposit.totalReceived))
                                HistoryMiniStat(label: "Lease Status", value: summary.lease?.status.rawValue ?? "Recorded")
                                HistoryMiniStat(label: "Deposit Refund", value: summary.report.securityDeposit.refundStatus.rawValue)
                            }

                            if !summary.tenant.isCurrent {
                                Text("Vacated Date: \(summary.vacatedDateText)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            HStack(spacing: 8) {
                                NavigationLink {
                                    TenantReportView(
                                        propertyID: property.id,
                                        tenantID: summary.tenant.id,
                                        store: store,
                                        initialTab: .details
                                    )
                                } label: {
                                    Label("Tenant Details", systemImage: "person.text.rectangle")
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                }
                                .buttonStyle(.bordered)
                                .tint(Theme.royalBlue)

                                NavigationLink {
                                    TenantReportView(
                                        propertyID: property.id,
                                        tenantID: summary.tenant.id,
                                        store: store,
                                        initialTab: .financialHistory
                                    )
                                } label: {
                                    Label("Financial History", systemImage: "chart.bar.doc.horizontal")
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                }
                                .buttonStyle(.bordered)
                                .tint(Theme.secondary)
                            }
                        }
                        .padding(12)
                        .background(
                            isSelected ? Theme.royalBlue.opacity(0.06) : Color(.tertiarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isSelected ? Theme.royalBlue.opacity(0.45) : Color.clear, lineWidth: 1)
                        )
                    }

                    Button {
                        Haptics.selection()
                        viewModel.prepareAssignNewTenant()
                    } label: {
                        Label("Add / Move In New Tenant", systemImage: "person.badge.plus")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.navy)
                }
            } else {
                Text("\(summaries.count) tenant record(s) preserved (tap to expand)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - SECTION 6: SECURITY DEPOSIT

    private func section6SecurityDeposit(for property: Property) -> some View {
        DetailCard(title: "Security Deposit", subtitle: "Section 6 · Refundable Deposit & Deductions") {
            if let dep = viewModel.activeDashboardReport?.securityDeposit {
                DetailRow(symbolName: "lock.fill", title: "Deposit Required", value: CurrencyFormatter.string(from: dep.totalRequired))
                DetailRow(
                    symbolName: "checkmark.circle.fill",
                    title: "Deposit Received",
                    value: CurrencyFormatter.string(from: dep.totalReceived),
                    valueColor: Theme.financeGreen
                )
                DetailRow(
                    symbolName: "minus.circle.fill",
                    title: "Approved Deductions",
                    value: CurrencyFormatter.string(from: dep.deductionsAmount),
                    valueColor: dep.deductionsAmount > 0 ? Theme.financeOrange : .secondary
                )
                DetailRow(
                    symbolName: "indianrupeesign.circle.fill",
                    title: "Refundable Balance",
                    value: CurrencyFormatter.string(from: dep.remainingRefundableAmount),
                    valueColor: Theme.navy
                )
                DetailRow(
                    symbolName: "arrow.uturn.backward.circle.fill",
                    title: "Amount Refunded",
                    value: CurrencyFormatter.string(from: dep.amountRefunded),
                    valueColor: dep.amountRefunded > 0 ? Theme.financeBlue : .secondary
                )
                DetailRow(
                    symbolName: "shield.checkerboard",
                    title: "Refund Status",
                    value: dep.refundStatus.rawValue,
                    valueColor: dep.refundStatus == .refunded ? Theme.financeGreen : Theme.financeOrange
                )
                if !dep.deductionNotes.isEmpty {
                    DetailRow(symbolName: "note.text", title: "Deduction Notes", value: dep.deductionNotes)
                }

                Button {
                    Haptics.selection()
                    viewModel.prepareDepositRefundManagement()
                } label: {
                    Label("Manage Deposit & Refund", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .tint(Theme.navy)
                .padding(.top, 2)
            } else {
                Text("No security deposit record found.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - SECTION 7: RECENT TRANSACTIONS

    private func section7RecentTransactions(for property: Property) -> some View {
        DetailCard(
            title: "Recent Transactions",
            subtitle: "Section 7 · Latest Financial Activity",
            trailingButton: {
                NavigationLink {
                    TransactionHistoryView(
                        store: store,
                        initialPropertyID: property.id,
                        initialTenantID: viewModel.selectedTenant?.id
                    )
                } label: {
                    Text("See All")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.royalBlue)
                }
            }
        ) {
            if viewModel.recentTransactions.isEmpty {
                Text("No financial transactions recorded for the selected tenant.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 10) {
                    ForEach(viewModel.recentTransactions) { txn in
                        TransactionHistoryRowView(transaction: txn)
                    }
                }
            }
        }
    }

    // MARK: - PDF Export & Delete

    private func downloadTenantReportSection(for property: Property) -> some View {
        Group {
            if let tenant = viewModel.selectedTenant {
                VStack(spacing: 10) {
                    Button {
                        Haptics.selection()
                        viewModel.showingReportOptions = true
                    } label: {
                        Label("Download Tenant Report", systemImage: "arrow.down.doc.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Text("Generates complete PDF financial report for \(tenant.fullName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            viewModel.showingDeleteConfirmation = true
        } label: {
            Label("Delete Property", systemImage: "trash")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
        .buttonStyle(.bordered)
        .tint(.red)
        .padding(.top, 4)
    }

    // MARK: - Sheets

    private var recordRentPaymentSheet: some View {
        NavigationStack {
            Form {
                Section("Payment Details") {
                    Picker("Category", selection: $viewModel.paymentCategory) {
                        ForEach(TransactionCategory.allCases) { category in
                            Text(category.rawValue).tag(category)
                        }
                    }
                    TextField("Amount (₹)", text: $viewModel.paymentAmountText)
                        .keyboardType(.decimalPad)
                    DatePicker("Payment Date", selection: $viewModel.paymentDate, displayedComponents: .date)
                    if viewModel.paymentCategory.countsTowardMonthlyRent {
                        DatePicker("Rent Month", selection: $viewModel.paymentMonth, displayedComponents: .date)
                    }
                    Picker("Method", selection: $viewModel.paymentMethod) {
                        ForEach(PaymentMethod.allCases) { method in
                            Text(method.rawValue).tag(method)
                        }
                    }
                }

                Section("Reference & Notes") {
                    TextField("Reference Number (UPI / NEFT / Receipt)", text: $viewModel.paymentReference)
                    TextField("Notes (optional)", text: $viewModel.paymentNotes)
                }

                if let error = viewModel.paymentError {
                    Section {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Record Payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { viewModel.showingRecordPaymentSheet = false }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        if viewModel.saveRentPayment() {
                            Haptics.success()
                            viewModel.showingRecordPaymentSheet = false
                        } else {
                            Haptics.warning()
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private var depositRefundManagementSheet: some View {
        let received = viewModel.activeDashboardReport?.securityDeposit.totalReceived ?? 0
        return NavigationStack {
            Form {
                Section("Deposit Calculation") {
                    LabeledContent("Original Security Deposit", value: CurrencyFormatter.string(from: received))
                    TextField("Approved Deductions (₹)", text: $viewModel.depositDeductionsText)
                        .keyboardType(.decimalPad)
                    TextField("Deduction Description / Reason", text: $viewModel.depositDeductionNotes)
                    LabeledContent(
                        "Final Refund Amount",
                        value: CurrencyFormatter.string(from: viewModel.calculatedFinalDepositRefund)
                    )
                    .fontWeight(.bold)
                }

                Section("Refund Settlement") {
                    Picker("Refund Status", selection: $viewModel.depositRefundStatus) {
                        ForEach(DepositRefundStatus.allCases) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }
                    Toggle("Record Refund Payout Transaction Now", isOn: $viewModel.recordRefundPayoutNow)
                    if viewModel.recordRefundPayoutNow || viewModel.depositRefundStatus == .refunded {
                        DatePicker("Refund Date", selection: $viewModel.depositRefundDate, displayedComponents: .date)
                        Picker("Refund Method", selection: $viewModel.depositRefundMethod) {
                            ForEach(PaymentMethod.allCases) { method in
                                Text(method.rawValue).tag(method)
                            }
                        }
                        TextField("Refund Reference Number", text: $viewModel.depositRefundReference)
                    }
                }

                if let error = viewModel.depositFormError {
                    Section {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Security Deposit Refund")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { viewModel.showingDepositRefundSheet = false }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        if viewModel.saveDepositRefundManagement() {
                            Haptics.success()
                            viewModel.showingDepositRefundSheet = false
                        } else {
                            Haptics.warning()
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private var assignNewTenantSheet: some View {
        NavigationStack {
            Form {
                Section("New Tenant Information") {
                    TextField("Full Name *", text: $viewModel.newTenantName)
                    TextField("Phone Number", text: $viewModel.newTenantPhone)
                        .keyboardType(.phonePad)
                    TextField("Email Address", text: $viewModel.newTenantEmail)
                        .keyboardType(.emailAddress)
                    TextField("Permanent Address", text: $viewModel.newTenantAddress)
                    TextField("Emergency Contact", text: $viewModel.newTenantEmergencyContact)
                }

                Section("Lease Terms") {
                    TextField("Monthly Rent (₹) *", text: $viewModel.newLeaseRentText)
                        .keyboardType(.decimalPad)
                    DatePicker("Lease Start Date", selection: $viewModel.newLeaseStartDate, displayedComponents: .date)
                    Toggle("Specify Lease End Date", isOn: $viewModel.hasNewLeaseEndDate)
                    if viewModel.hasNewLeaseEndDate {
                        DatePicker("Lease End Date", selection: $viewModel.newLeaseEndDate, displayedComponents: .date)
                    }
                    Picker("Rent Due Day", selection: $viewModel.newLeaseDueDay) {
                        ForEach(1...28, id: \.self) { day in
                            Text(OrdinalFormatter.string(from: day)).tag(day)
                        }
                    }
                }

                Section("Advance Rent & Security Deposit (Separate)") {
                    TextField("Advance Rent Required (₹)", text: $viewModel.newAdvanceRequiredText)
                        .keyboardType(.decimalPad)
                    TextField("Advance Rent Received Now (₹)", text: $viewModel.newAdvanceReceivedText)
                        .keyboardType(.decimalPad)
                    TextField("Security Deposit Required (₹)", text: $viewModel.newDepositRequiredText)
                        .keyboardType(.decimalPad)
                    TextField("Security Deposit Received Now (₹)", text: $viewModel.newDepositReceivedText)
                        .keyboardType(.decimalPad)
                }

                if let error = viewModel.newTenantError {
                    Section {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Assign New Tenant")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { viewModel.showingAssignTenantSheet = false }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        if viewModel.saveNewTenant() {
                            Haptics.success()
                            viewModel.showingAssignTenantSheet = false
                        } else {
                            Haptics.warning()
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private var vacateTenantSheet: some View {
        let received = viewModel.currentTenantReport?.securityDeposit.totalReceived ?? 0
        return NavigationStack {
            Form {
                Section("Move-Out Details") {
                    DatePicker("Vacated Date", selection: $viewModel.vacateDate, displayedComponents: .date)
                    Text("Previous tenant lease & payment history will be preserved under Property Rental History.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Security Deposit Settlement") {
                    LabeledContent("Deposit Collected", value: CurrencyFormatter.string(from: received))
                    TextField("Deductions (₹)", text: $viewModel.vacateDeductionsText)
                        .keyboardType(.decimalPad)
                    TextField("Deduction Reason", text: $viewModel.vacateDeductionNotes)
                    LabeledContent("Final Refund Amount", value: CurrencyFormatter.string(from: viewModel.calculatedVacateRefund))
                        .fontWeight(.bold)
                    Picker("Refund Status", selection: $viewModel.vacateRefundStatus) {
                        ForEach(DepositRefundStatus.allCases) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }
                    Toggle("Record Refund Payout Now", isOn: $viewModel.vacateRecordRefundPayout)
                    if viewModel.vacateRecordRefundPayout {
                        Picker("Payment Method", selection: $viewModel.vacateRefundMethod) {
                            ForEach(PaymentMethod.allCases) { method in
                                Text(method.rawValue).tag(method)
                            }
                        }
                        TextField("Reference Number", text: $viewModel.vacateRefundReference)
                    }
                }
            }
            .navigationTitle("Vacate Tenant")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { viewModel.showingVacateSheet = false }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Confirm Vacate") {
                        viewModel.saveVacateCurrentTenant()
                        Haptics.success()
                        viewModel.showingVacateSheet = false
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func monthlyRecordDetailSheet(_ record: MonthlyRentRecord) -> some View {
        NavigationStack {
            List {
                Section("Billing Cycle") {
                    LabeledContent("Month", value: record.monthLabel)
                    LabeledContent("Due Date", value: ReportDateFormatter.shortDate(record.dueDate))
                    LabeledContent("Rent Due", value: CurrencyFormatter.string(from: record.rentDue))
                    LabeledContent("Amount Paid", value: CurrencyFormatter.string(from: record.amountPaid))
                    LabeledContent("Balance", value: CurrencyFormatter.string(from: record.balance))
                    LabeledContent("Status", value: record.status.rawValue)
                }

                Section("Payments for \(record.monthLabel)") {
                    if record.transactions.isEmpty {
                        Text("No rent payments recorded for this month.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(record.transactions) { txn in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(txn.category.rawValue)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(CurrencyFormatter.string(from: txn.amount))
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Theme.financeGreen)
                                }
                                Text("\(ReportDateFormatter.shortDate(txn.date)) · \(txn.paymentMethod.rawValue) · \(txn.referenceNumber.isEmpty ? txn.transactionCode : txn.referenceNumber)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                if record.balance > 0 {
                    Section {
                        Button("Record Payment for \(record.monthLabel)") {
                            viewModel.selectedMonthDetail = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                viewModel.prepareRecordPayment(for: record)
                            }
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
            .navigationTitle(record.monthLabel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { viewModel.selectedMonthDetail = nil }
                }
            }
        }
    }
}

// MARK: - Reusable Cards & Components

private struct FinanceOverviewCard: View {
    let title: String
    let value: String
    let symbolName: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: symbolName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent)
                Spacer()
            }

            Text(value)
                .font(.headline.weight(.bold).monospacedDigit())
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.78)

            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(accent.opacity(0.18), lineWidth: 0.8)
        )
    }
}

private struct SummaryChip: View {
    let label: String
    let count: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(label): \(count)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(color.opacity(0.10), in: Capsule())
    }
}

private struct HistoryMiniStat: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct DetailCard<Content: View, Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let trailing: Trailing
    private let content: Content

    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder trailingButton: () -> Trailing = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailingButton()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Theme.navy)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                trailing
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}

private struct DetailRow: View {
    let symbolName: String
    let title: String
    let value: String
    var valueColor: Color = .primary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbolName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.royalBlue)
                .frame(width: 20)

            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            Spacer(minLength: 10)

            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
        }
    }
}
