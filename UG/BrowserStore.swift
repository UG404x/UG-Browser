//
//  BrowserStore.swift
//  UG
//

import Foundation

struct Bookmark: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var url: String
    var createdAt: Date
}

struct HistoryEntry: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var url: String
    var date: Date
}

final class BrowserStore: ObservableObject {
    static let shared = BrowserStore()

    @Published private(set) var bookmarks: [Bookmark] = []
    @Published private(set) var history: [HistoryEntry] = []
    @Published private(set) var isAdBlockerEnabled = true

    private let defaults: UserDefaults
    private let bookmarksKey = "ug.bookmarks.v1"
    private let historyKey = "ug.history.v1"
    private let adBlockerKey = "ug.adBlocker.enabled.v1"
    private let historyLimit = 400

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Shield starts ON every launch; turning it off lasts
        // only for this session (persisted OFF looks broken).
        defaults.removeObject(forKey: adBlockerKey)
        isAdBlockerEnabled = true
        load()
    }

    func setAdBlockerEnabled(_ enabled: Bool) {
        guard isAdBlockerEnabled != enabled else { return }
        isAdBlockerEnabled = enabled
    }

    // MARK: - Bookmarks

    func isBookmarked(_ urlString: String) -> Bool {
        bookmarks.contains { $0.url == urlString }
    }

    func toggleBookmark(title: String, urlString: String) {
        if let index = bookmarks.firstIndex(where: { $0.url == urlString }) {
            bookmarks.remove(at: index)
        } else {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let bookmark = Bookmark(
                id: UUID(),
                title: trimmed.isEmpty ? displayHost(urlString) : trimmed,
                url: urlString,
                createdAt: Date()
            )
            bookmarks.insert(bookmark, at: 0)
        }
        saveBookmarks()
    }

    func removeBookmark(_ bookmark: Bookmark) {
        bookmarks.removeAll { $0.id == bookmark.id }
        saveBookmarks()
    }

    // MARK: - History

    func addHistory(title: String, urlString: String) {
        guard let scheme = URL(string: urlString)?.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return }

        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = cleanTitle.isEmpty ? displayHost(urlString) : cleanTitle
        let now = Date()

        if let index = history.firstIndex(where: { $0.url == urlString && now.timeIntervalSince($0.date) < 60 }) {
            history[index].date = now
            history[index].title = resolvedTitle
        } else {
            history.insert(
                HistoryEntry(id: UUID(), title: resolvedTitle, url: urlString, date: now),
                at: 0
            )
            if history.count > historyLimit {
                history.removeLast(history.count - historyLimit)
            }
        }
        saveHistory()
    }

    func removeHistory(_ entry: HistoryEntry) {
        history.removeAll { $0.id == entry.id }
        saveHistory()
    }

    func clearHistory() {
        history.removeAll()
        saveHistory()
    }

    // MARK: - Persistence

    private func load() {
        if let data = defaults.data(forKey: bookmarksKey),
           let decoded = try? JSONDecoder().decode([Bookmark].self, from: data) {
            bookmarks = decoded
        }
        if let data = defaults.data(forKey: historyKey),
           let decoded = try? JSONDecoder().decode([HistoryEntry].self, from: data) {
            history = decoded
        }
    }

    private func saveBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            defaults.set(data, forKey: bookmarksKey)
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: historyKey)
        }
    }

    private func displayHost(_ urlString: String) -> String {
        URL(string: urlString)?.host ?? urlString
    }
}
