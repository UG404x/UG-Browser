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
}
