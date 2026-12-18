//
//  PropertyListView.swift
//  RentalTracker
//
//  Scrollable list of all rental units with search and filters.
//

import SwiftUI

struct PropertyListView: View {
    @StateObject private var viewModel: PropertyListViewModel
    @State private var showingAddSheet = false
    @State private var propertyBeingEdited: Property?

    private let store: PropertyStore

    init(store: PropertyStore) {
        self.store = store
        _viewModel = StateObject(wrappedValue: PropertyListViewModel(store: store))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                categoryFilters
                content
            }
            .background(AppBackground())
            .navigationTitle("Properties")
            .searchable(text: $viewModel.searchText, prompt: "Search by name or location")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    statusFilterMenu
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .accessibilityLabel("Add property")
                }
            }
            .navigationDestination(for: UUID.self) { id in
                PropertyDetailView(propertyID: id, store: store)
            }
            .sheet(isPresented: $showingAddSheet) {
                PropertyFormView(store: store, mode: .add)
            }
            .sheet(item: $propertyBeingEdited) { property in
                PropertyFormView(store: store, mode: .edit(property))
            }
            .alert(
                "Delete Property?",
                isPresented: Binding(
                    get: { viewModel.pendingDeletion != nil },
                    set: { isPresented in
                        if !isPresented { viewModel.pendingDeletion = nil }
                    }
                ),
                presenting: viewModel.pendingDeletion
            ) { property in
                Button("Delete", role: .destructive) {
                    viewModel.delete(property)
                }
                Button("Cancel", role: .cancel) {}
            } message: { property in
                Text("\"\(property.name)\" will be removed from your tracker. This can't be undone.")
            }
        }
    }

    // MARK: - Filters

    private var categoryFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                FilterChip(
                    title: "All",
                    symbolName: "square.grid.2x2.fill",
                    isSelected: viewModel.selectedCategory == nil
                ) {
                    viewModel.selectedCategory = nil
                }

                ForEach(PropertyCategory.allCases) { category in
                    FilterChip(
                        title: category.rawValue,
                        symbolName: category.symbolName,
                        isSelected: viewModel.selectedCategory == category
                    ) {
                        viewModel.toggleCategory(category)
                    }
                }
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.vertical, 10)
        }
    }

    private var statusFilterMenu: some View {
        Menu {
            Picker("Status", selection: $viewModel.selectedStatus) {
                Text("All Statuses").tag(OccupancyStatus?.none)
                ForEach(OccupancyStatus.allCases) { status in
                    Text(status.rawValue).tag(Optional(status))
                }
            }
        } label: {
            Image(systemName: viewModel.selectedStatus == nil
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("Filter by status")
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if viewModel.visibleProperties.isEmpty {
            emptyState
        } else {
            propertyList
        }
    }

    private var propertyList: some View {
        List {
            ForEach(viewModel.visibleProperties) { property in
                ZStack {
                    PropertyRowView(property: property)
                    NavigationLink(value: property.id) {
                        EmptyView()
                    }
                    .opacity(0)
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: Theme.screenPadding, bottom: 6, trailing: Theme.screenPadding))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        viewModel.pendingDeletion = property
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .swipeActions(edge: .leading) {
                    Button {
                        propertyBeingEdited = property
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .tint(Theme.primary)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var emptyState: some View {
        VStack {
            Spacer()
            if viewModel.totalCount == 0 {
                EmptyStateView(
                    symbolName: "building.2",
                    title: "No properties yet",
                    message: "Add your first rental property or lease to start tracking.",
                    actionTitle: "Add Property"
                ) {
                    showingAddSheet = true
                }
            } else {
                EmptyStateView(
                    symbolName: "magnifyingglass",
                    title: "No matches",
                    message: "Try a different name, location or filter.",
                    actionTitle: viewModel.isFiltering ? "Clear Filters" : nil
                ) {
                    viewModel.clearFilters()
                }
            }
            Spacer()
        }
    }
}
