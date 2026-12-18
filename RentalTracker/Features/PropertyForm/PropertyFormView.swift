//
//  PropertyFormView.swift
//  RentalTracker
//
//  Add / Edit sheet for a property or lease record.
//

import SwiftUI

struct PropertyFormView: View {
    @StateObject private var viewModel: PropertyFormViewModel
    @FocusState private var focusedField: PropertyFormViewModel.Field?
    @Environment(\.dismiss) private var dismiss

    private let categoryColumns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    init(store: PropertyStore, mode: PropertyFormViewModel.Mode) {
        _viewModel = StateObject(wrappedValue: PropertyFormViewModel(store: store, mode: mode))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    detailsSection
                    categorySection
                    statusSection
                    leaseSection
                    notesSection

                    Button(viewModel.saveTitle) {
                        focusedField = nil
                        if viewModel.save() {
                            Haptics.success()
                            dismiss()
                        } else {
                            Haptics.warning()
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 6)
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle(viewModel.screenTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    // MARK: - Sections

    private var detailsSection: some View {
        FormSection(title: "Property Details") {
            FormField(
                title: "Property name",
                symbolName: "building.fill",
                error: viewModel.error(for: .name)
            ) {
                TextField("e.g. Lakeview Residency", text: $viewModel.name)
                    .focused($focusedField, equals: .name)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .location }
            }

            FormField(title: "Unit / flat number (optional)", symbolName: "number") {
                TextField("e.g. Flat 4B", text: $viewModel.unit)
            }

            FormField(
                title: "Location",
                symbolName: "mappin.and.ellipse",
                error: viewModel.error(for: .location)
            ) {
                TextField("e.g. Whitefield, Bengaluru", text: $viewModel.location)
                    .focused($focusedField, equals: .location)
                    .submitLabel(.done)
                    .onSubmit { focusedField = nil }
            }
        }
    }

    private var categorySection: some View {
        FormSection(title: "Category & Rental Type") {
            LazyVGrid(columns: categoryColumns, spacing: 10) {
                ForEach(PropertyCategory.allCases) { category in
                    FilterChip(
                        title: category.rawValue,
                        symbolName: category.symbolName,
                        isSelected: viewModel.category == category
                    ) {
                        Haptics.selection()
                        viewModel.category = category
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 10) {
                ForEach(RentalType.allCases) { type in
                    FilterChip(
                        title: "\(type.rawValue) Rental",
                        symbolName: type == .monthly ? "calendar" : "clock",
                        isCompact: true,
                        isSelected: viewModel.rentalType == type
                    ) {
                        Haptics.selection()
                        viewModel.rentalType = type
                    }
                }
            }
        }
    }

    private var statusSection: some View {
        FormSection(title: "Occupancy Status") {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    ForEach(OccupancyStatus.allCases) { status in
                        FilterChip(
                            title: status.rawValue,
                            tint: status.color,
                            isCompact: true,
                            isSelected: viewModel.status == status
                        ) {
                            Haptics.selection()
                            viewModel.status = status
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var leaseSection: some View {
        FormSection(title: "Lease & Rent") {
            if viewModel.showsTenantFields {
                FormField(
                    title: "Tenant",
                    symbolName: "person.fill",
                    error: viewModel.error(for: .tenant)
                ) {
                    TextField("Tenant or lease name", text: $viewModel.tenantName)
                        .focused($focusedField, equals: .tenant)
                }
            }

            FormField(
                title: "Monthly rent",
                symbolName: "indianrupeesign.circle.fill",
                error: viewModel.error(for: .rent)
            ) {
                TextField("0", text: $viewModel.rentText)
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .rent)
            }

            HStack {
                Label("Lease start", systemImage: "calendar")
                    .font(.subheadline.weight(.medium))
                Spacer()
                DatePicker("Lease start", selection: $viewModel.leaseStartDate, displayedComponents: .date)
                    .labelsHidden()
            }

            HStack {
                Label("Rent due day", systemImage: "calendar.badge.clock")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Picker("Rent due day", selection: $viewModel.rentDueDay) {
                    ForEach(1...28, id: \.self) { day in
                        Text(OrdinalFormatter.string(from: day)).tag(day)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
        }
    }

    private var notesSection: some View {
        FormSection(title: "Notes") {
            TextEditor(text: $viewModel.notes)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 110)
                .padding(8)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

// MARK: - Reusable form pieces

private struct FormSection<Content: View>: View {
    private let title: String
    private let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}

private struct FormField<Content: View>: View {
    private let title: String
    private let symbolName: String
    private let error: String?
    private let content: Content

    init(title: String, symbolName: String, error: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbolName = symbolName
        self.error = error
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Image(systemName: symbolName)
                    .foregroundStyle(error == nil ? Theme.primary : Color.red)
                    .frame(width: 22)
                content
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(error == nil ? Color.clear : Color.red.opacity(0.7), lineWidth: 1)
            )

            if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Color.red)
            }
        }
    }
}
