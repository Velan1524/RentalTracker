//
//  PropertyListViewModel.swift
//  RentalTracker
//
//  Search, category / status filtering and deletion for the property list.
//

import Foundation
import Combine

final class PropertyListViewModel: ObservableObject {
    @Published var searchText = ""
    @Published var selectedCategory: PropertyCategory?
    @Published var selectedStatus: OccupancyStatus?
    @Published var pendingDeletion: Property?
    @Published private(set) var visibleProperties: [Property] = []
    @Published private(set) var totalCount = 0

    private let store: PropertyStore

    init(store: PropertyStore) {
        self.store = store

        Publishers.CombineLatest4(
            store.$properties,
            $searchText,
            $selectedCategory,
            $selectedStatus
        )
        .map { properties, text, category, status in
            PropertyListViewModel.filter(properties, text: text, category: category, status: status)
        }
        .assign(to: &$visibleProperties)

        store.$properties
            .map { $0.count }
            .assign(to: &$totalCount)
    }

    var isFiltering: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || selectedCategory != nil
            || selectedStatus != nil
    }

    func toggleCategory(_ category: PropertyCategory) {
        selectedCategory = (selectedCategory == category) ? nil : category
    }

    func clearFilters() {
        searchText = ""
        selectedCategory = nil
        selectedStatus = nil
    }

    func delete(_ property: Property) {
        store.delete(id: property.id)
        pendingDeletion = nil
    }

    private static func filter(
        _ properties: [Property],
        text: String,
        category: PropertyCategory?,
        status: OccupancyStatus?
    ) -> [Property] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)

        return properties.filter { property in
            if let category, property.category != category { return false }
            if let status, property.status != status { return false }
            if query.isEmpty { return true }
            return property.name.localizedCaseInsensitiveContains(query)
                || property.location.localizedCaseInsensitiveContains(query)
                || property.unit.localizedCaseInsensitiveContains(query)
        }
    }
}
