//
//  TransactionHistoryView.swift
//  RentalTracker
//
//  Dedicated Transaction Management screen with multi-criteria filtering,
//  search, sorting, and live transaction creation.
//

import SwiftUI

struct TransactionHistoryView: View {
    @StateObject private var viewModel: TransactionHistoryViewModel

    init(
        store: PropertyStore,
        initialPropertyID: UUID? = nil,
        initialTenantID: UUID? = nil
    ) {
        _viewModel = StateObject(
            wrappedValue: TransactionHistoryViewModel(
                store: store,
                initialPropertyID: initialPropertyID,
                initialTenantID: initialTenantID
            )
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    summaryHeader
                    filterControls
                    transactionList
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.vertical, 12)
            }
            .background(AppBackground())
            .navigationTitle("Transactions")
            .searchable(text: $viewModel.searchText, prompt: "Search tenant, property, ref or ID")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        Menu {
                            Picker("Sort By", selection: $viewModel.sortOption) {
                                ForEach(TransactionSortOption.allCases) { option in
                                    Text(option.rawValue).tag(option)
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down.circle")
                        }

                        Button {
                            viewModel.prepareNewTransaction()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                    }
                }
            }
            .sheet(isPresented: $viewModel.showingAddTransaction) {
                addTransactionSheet
            }
        }
    }

    private var summaryHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("MATCHING TRANSACTIONS")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                Text("\(viewModel.filteredItems.count)")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.navy)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle()

            VStack(alignment: .leading, spacing: 4) {
                Text("TOTAL COLLECTED")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                Text(CurrencyFormatter.string(from: viewModel.totalFilteredInflow))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.financeGreen)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle()
        }
    }

    private var filterControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    // Property Filter
                    Menu {
                        Button("All Properties") { viewModel.selectedPropertyID = nil }
                        ForEach(viewModel.properties) { prop in
                            Button(prop.name) {
                                viewModel.selectedPropertyID = prop.id
                                viewModel.selectedTenantID = nil
                            }
                        }
                    } label: {
                        filterPill(
                            title: viewModel.selectedPropertyID
                                .flatMap { id in viewModel.properties.first(where: { $0.id == id })?.name }
                                ?? "Property",
                            isActive: viewModel.selectedPropertyID != nil
                        )
                    }

                    // Tenant Filter
                    Menu {
                        Button("All Tenants") { viewModel.selectedTenantID = nil }
                        ForEach(viewModel.availableTenants) { tenant in
                            Button(tenant.fullName) { viewModel.selectedTenantID = tenant.id }
                        }
                    } label: {
                        filterPill(
                            title: viewModel.selectedTenantID
                                .flatMap { id in viewModel.availableTenants.first(where: { $0.id == id })?.fullName }
                                ?? "Tenant",
                            isActive: viewModel.selectedTenantID != nil
                        )
                    }

                    // Category Filter
                    Menu {
                        Button("All Categories") { viewModel.selectedCategory = nil }
                        ForEach(TransactionCategory.allCases) { cat in
                            Button(cat.rawValue) { viewModel.selectedCategory = cat }
                        }
                    } label: {
                        filterPill(
                            title: viewModel.selectedCategory?.rawValue ?? "Category",
                            isActive: viewModel.selectedCategory != nil
                        )
                    }

                    // Status Filter
                    Menu {
                        Button("All Statuses") { viewModel.selectedStatus = nil }
                        ForEach(TransactionStatus.allCases) { status in
                            Button(status.rawValue) { viewModel.selectedStatus = status }
                        }
                    } label: {
                        filterPill(
                            title: viewModel.selectedStatus?.rawValue ?? "Status",
                            isActive: viewModel.selectedStatus != nil
                        )
                    }

                    // Month Filter
                    Menu {
                        Button("All Months") { viewModel.selectedMonth = nil }
                        ForEach(1...12, id: \.self) { month in
                            Button(Calendar.current.monthSymbols[month - 1]) {
                                viewModel.selectedMonth = month
                            }
                        }
                    } label: {
                        filterPill(
                            title: viewModel.selectedMonth.map { Calendar.current.shortMonthSymbols[$0 - 1] } ?? "Month",
                            isActive: viewModel.selectedMonth != nil
                        )
                    }

                    // Year Filter
                    Menu {
                        Button("All Years") { viewModel.selectedYear = nil }
                        ForEach(viewModel.availableYears, id: \.self) { year in
                            Button(String(year)) { viewModel.selectedYear = year }
                        }
                    } label: {
                        filterPill(
                            title: viewModel.selectedYear.map(String.init) ?? "Year",
                            isActive: viewModel.selectedYear != nil
                        )
                    }
                }
            }

            if viewModel.hasActiveFilters {
                Button("Reset All Filters") {
                    Haptics.selection()
                    viewModel.clearFilters()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.royalBlue)
            }
        }
    }

    private func filterPill(title: String, isActive: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.caption2)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(isActive ? Color.white : Theme.navy)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            isActive ? Theme.royalBlue : Color(.secondarySystemGroupedBackground),
            in: Capsule()
        )
        .overlay(
            Capsule().stroke(isActive ? Color.clear : Color.primary.opacity(0.08), lineWidth: 0.8)
        )
    }

    @ViewBuilder
    private var transactionList: some View {
        if viewModel.filteredItems.isEmpty {
            EmptyStateView(
                symbolName: "indianrupeesign.circle",
                title: "No Matching Transactions",
                message: "Adjust your filters or tap + to record a rent, advance, or deposit transaction."
            )
            .padding(.top, 24)
        } else {
            LazyVStack(spacing: 12) {
                ForEach(viewModel.filteredItems) { item in
                    let txn = item.transaction
                    let statusColor = Color(uiColor: PDFFormatter.color(for: txn.paymentStatus))
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(txn.category.rawValue)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(Theme.navy)
                                Text("\(item.propertyName)  ·  \(item.tenantName)")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 8)

                            VStack(alignment: .trailing, spacing: 3) {
                                let prefix = txn.category == .securityDepositRefund ? "-" : ""
                                Text("\(prefix)\(CurrencyFormatter.string(from: txn.amount))")
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(txn.category == .securityDepositRefund ? Theme.financeOrange : Theme.financeGreen)

                                Text(txn.paymentStatus.rawValue)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(statusColor)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(statusColor.opacity(0.12), in: Capsule())
                            }
                        }

                        Divider()

                        HStack(spacing: 8) {
                            Text(ReportDateFormatter.shortDate(txn.date))
                            Text("·")
                            Text(txn.transactionCode)
                            Text("·")
                            Text(txn.paymentMethod.rawValue)
                            if !txn.referenceNumber.isEmpty {
                                Text("·")
                                Text("Ref: \(txn.referenceNumber)")
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                        if !txn.notes.isEmpty {
                            Text(txn.notes)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .italic()
                        }
                    }
                    .padding(14)
                    .cardStyle()
                }
            }
        }
    }

    private var addTransactionSheet: some View {
        NavigationStack {
            Form {
                Section("Property & Tenant") {
                    Picker("Property", selection: Binding(
                        get: { viewModel.formPropertyID ?? UUID() },
                        set: { viewModel.updateFormPropertySelection($0) }
                    )) {
                        ForEach(viewModel.properties.filter { !$0.sortedTenants.isEmpty }) { prop in
                            Text(prop.name).tag(prop.id)
                        }
                    }

                    Picker("Tenant", selection: Binding(
                        get: { viewModel.formTenantID ?? UUID() },
                        set: { viewModel.formTenantID = $0 }
                    )) {
                        ForEach(viewModel.formTenantsForSelectedProperty) { tenant in
                            Text("\(tenant.fullName) (\(tenant.statusTag))").tag(tenant.id)
                        }
                    }
                }

                Section("Transaction Details") {
                    Picker("Category", selection: $viewModel.formCategory) {
                        ForEach(TransactionCategory.allCases) { category in
                            Text(category.rawValue).tag(category)
                        }
                    }
                    TextField("Amount (₹)", text: $viewModel.formAmountText)
                        .keyboardType(.decimalPad)
                    DatePicker("Transaction Date", selection: $viewModel.formDate, displayedComponents: .date)
                    Picker("Payment Method", selection: $viewModel.formMethod) {
                        ForEach(PaymentMethod.allCases) { method in
                            Text(method.rawValue).tag(method)
                        }
                    }
                    Picker("Status", selection: $viewModel.formStatus) {
                        ForEach(TransactionStatus.allCases) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }
                }

                if viewModel.formCategory.countsTowardMonthlyRent {
                    Section("Rent Month Allocation") {
                        Toggle("Allocate to Month", isOn: $viewModel.formIncludeAllocatedMonth)
                        if viewModel.formIncludeAllocatedMonth {
                            DatePicker("Rent Month", selection: $viewModel.formAllocatedMonth, displayedComponents: .date)
                        }
                    }
                }

                Section("Reference & Notes") {
                    TextField("Reference Number (optional)", text: $viewModel.formReference)
                    TextField("Notes (optional)", text: $viewModel.formNotes)
                }

                if let error = viewModel.formError {
                    Section {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Add Transaction")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { viewModel.showingAddTransaction = false }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        if viewModel.saveTransaction() {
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
}
