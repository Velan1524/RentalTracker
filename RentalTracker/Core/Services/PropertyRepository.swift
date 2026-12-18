//
//  PropertyRepository.swift
//  RentalTracker
//
//  Persists the property list as JSON in the app's Documents directory.
//

import Foundation

struct PropertyRepository {
    private let fileURL: URL

    init(fileName: String = "properties.json") {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = directory.appendingPathComponent(fileName)
    }

    /// Returns the saved properties, or `nil` when nothing has been saved yet.
    func load() -> [Property]? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode([Property].self, from: data)
    }

    func save(_ properties: [Property]) {
        do {
            let data = try JSONEncoder().encode(properties)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("PropertyRepository: failed to save – \(error.localizedDescription)")
        }
    }
}
