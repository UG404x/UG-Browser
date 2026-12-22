//
//  SharedContentStore.swift
//  UG
//

import Foundation

enum SharedContentStore {
    static let appGroupIdentifier = "group.com.organizationName.UG.shared"
    static let pendingItemsKey = "ug.pendingShares.v1"

    static func takePendingItems() -> [[String: String]] {
        guard let defaults = UserDefaults(suiteName: appGroupIdentifier) else { return [] }
        let items = defaults.array(forKey: pendingItemsKey) as? [[String: String]] ?? []
        defaults.removeObject(forKey: pendingItemsKey)
        return items
    }

    static func copyToDocuments(from sourceURL: URL) -> URL? {
        let fileManager = FileManager.default
        guard let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        let importsFolder = documents.appendingPathComponent("Imported", isDirectory: true)
        do {
            try fileManager.createDirectory(at: importsFolder, withIntermediateDirectories: true)
            var destination = importsFolder.appendingPathComponent(UUID().uuidString)
            if !sourceURL.pathExtension.isEmpty {
                destination.appendPathExtension(sourceURL.pathExtension)
            }
            try fileManager.copyItem(at: sourceURL, to: destination)
            return destination
        } catch {
            return nil
        }
    }
}
