//
//  BrowserViewModel.swift
//  UG
//

import Combine
import Foundation
import WebKit

struct DownloadItem: Identifiable {
    enum State: Equatable {
        case downloading
        case finished
        case failed(String)
        case cancelled
    }

    let id: UUID
    var filename: String
    let sourceURL: URL?
    var fileURL: URL?
    var progress: Double
    var receivedBytes: Int64
    var totalBytes: Int64
    var state: State
    let createdAt: Date
}

final class BrowserViewModel: NSObject, ObservableObject, Identifiable {
    let id = UUID()
    let isPrivate: Bool
    let webView: WKWebView
    let store: BrowserStore
    var onOpenNewTab: ((URLRequest) -> Void)?

    @Published var addressText = ""
    @Published var progress: Double = 0
    @Published var isLoading = false
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var hasStarted = false
    @Published var pageTitle = ""
    @Published var downloads: [DownloadItem] = []

    private var cancellables = Set<AnyCancellable>()
    private var activeDownloadIDs: [ObjectIdentifier: UUID] = [:]
    private var downloadObjects: [UUID: WKDownload] = [:]
    private var downloadCancellables: [UUID: AnyCancellable] = [:]

    override convenience init() {
        self.init(isPrivate: false)
    }

    init(isPrivate: Bool) {
        self.isPrivate = isPrivate
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.suppressesIncrementalRendering = false
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.websiteDataStore = isPrivate ? .nonPersistent() : .default()
        AdBlocker.setEnabled(BrowserStore.shared.isAdBlockerEnabled, on: configuration.userContentController)

        webView = WKWebView(frame: .zero, configuration: configuration)
        store = BrowserStore.shared
        super.init()

        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black

        bind()
    }

    deinit {
        AdBlocker.forget(webView.configuration.userContentController)
    }

    func setAdBlockerEnabled(_ enabled: Bool) {
        AdBlocker.setEnabled(enabled, on: webView.configuration.userContentController)
        if hasStarted {
            webView.reload()
        }
    }

    var addressIsSecure: Bool {
        addressText.lowercased().hasPrefix("https://")
    }

    var canBookmarkCurrent: Bool {
        guard !isPrivate, hasStarted, let scheme = URL(string: addressText)?.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    var isCurrentBookmarked: Bool {
        canBookmarkCurrent && store.isBookmarked(addressText)
    }

    var activeDownloadCount: Int {
        downloads.filter { $0.state == .downloading }.count
    }

    // MARK: - Navigation

    func load(_ input: String) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let url = resolve(trimmed)
        load(request: URLRequest(url: url))
    }

    func load(request: URLRequest) {
        guard let url = request.url else { return }
        hasStarted = true
        addressText = url.absoluteString
        webView.load(request)
    }

    func goBack() {
        webView.goBack()
    }

    func goForward() {
        webView.goForward()
    }

    func reload() {
        if hasStarted {
            webView.reload()
        } else if !addressText.isEmpty {
            load(addressText)
        }
    }

    /// Switching away from a tab pauses its video/audio at once.
    /// The page stays loaded so switching back is instant.
    func pauseMedia() {
        webView.evaluateJavaScript(
            "document.querySelectorAll('video,audio').forEach(function(m){try{m.pause();}catch(e){}});"
        )
    }

    /// Closing a tab must kill its video/audio for good.
    /// stopLoading() alone does NOT pause media already playing,
    /// so pause every media element, unload the page, then stop.
    func stop() {
        webView.evaluateJavaScript(
            "document.querySelectorAll('video,audio').forEach(function(m){try{m.pause();m.removeAttribute('src');m.load();}catch(e){}});"
        )
        webView.loadHTMLString("", baseURL: nil)
        webView.stopLoading()
    }

    func load(fileURL: URL) {
        hasStarted = true
        addressText = fileURL.lastPathComponent
        pageTitle = fileURL.lastPathComponent
        webView.loadFileURL(fileURL, allowingReadAccessTo: fileURL.deletingLastPathComponent())
    }

    func clearPrivateData() {
        guard isPrivate else { return }
        webView.configuration.websiteDataStore.removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
            modifiedSince: .distantPast
        ) {}
    }

    func goHome() {
        stop()
        hasStarted = false
        addressText = ""
        pageTitle = ""
    }

    // MARK: - Bookmarks

    func toggleBookmarkForCurrentPage() {
        guard canBookmarkCurrent else { return }
        let title = pageTitle.isEmpty ? (webView.title ?? "") : pageTitle
        store.toggleBookmark(title: title, urlString: addressText)
    }

    private func resolve(_ input: String) -> URL {
        if let url = URL(string: input),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            return url
        }

        let lower = input.lowercased()
        if lower.hasPrefix("localhost") || lower.hasPrefix("127.0.0.1") || lower.hasPrefix("192.168.") {
            if let url = URL(string: "http://" + input) { return url }
        }

        let looksLikeHost = !input.contains(" ") && input.contains(".") && !input.hasPrefix(".")
        if looksLikeHost, let url = URL(string: "https://" + input) {
            return url
        }

        var search = URLComponents()
        search.scheme = "https"
        search.host = "duckduckgo.com"
        search.queryItems = [URLQueryItem(name: "q", value: input)]
        return search.url ?? URL(string: "https://duckduckgo.com")!
    }

    // MARK: - Downloads

    func cancelDownload(_ item: DownloadItem) {
        guard item.state == .downloading else { return }
        updateDownload(item.id) { $0.state = .cancelled }

        if let download = downloadObjects.removeValue(forKey: item.id) {
            download.cancel { _ in }
            activeDownloadIDs.removeValue(forKey: ObjectIdentifier(download))
        }
        downloadCancellables[item.id] = nil

        if let fileURL = item.fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    func removeDownload(_ item: DownloadItem) {
        if item.state == .downloading {
            cancelDownload(item)
        }
        if let fileURL = item.fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
        downloads.removeAll { $0.id == item.id }
    }

    private func registerDownload(_ download: WKDownload, filename: String, sourceURL: URL?) {
        let fallbackName = sourceURL?.lastPathComponent ?? ""
        let name = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = name.isEmpty ? (fallbackName.isEmpty ? "download" : fallbackName) : name

        let id = UUID()
        let item = DownloadItem(
            id: id,
            filename: sanitizeFilename(resolvedName),
            sourceURL: sourceURL,
            fileURL: nil,
            progress: 0,
            receivedBytes: 0,
            totalBytes: -1,
            state: .downloading,
            createdAt: Date()
        )

        download.delegate = self
        activeDownloadIDs[ObjectIdentifier(download)] = id
        downloadObjects[id] = download
        downloads.insert(item, at: 0)

        observeProgress(of: download, id: id)
    }

    private func observeProgress(of download: WKDownload, id: UUID) {
        let downloadProgress = download.progress
        let cancellable = downloadProgress.publisher(for: \.fractionCompleted, options: [.initial, .new])
            .receive(on: DispatchQueue.main)
            .sink { [weak self] fraction in
                self?.updateDownload(id) { item in
                    guard item.state == .downloading else { return }
                    item.progress = min(max(fraction, 0), 1)
                    item.totalBytes = downloadProgress.totalUnitCount
                    item.receivedBytes = downloadProgress.completedUnitCount
                }
            }
        downloadCancellables[id] = cancellable
    }

    private func updateDownload(_ id: UUID, _ transform: (inout DownloadItem) -> Void) {
        guard let index = downloads.firstIndex(where: { $0.id == id }) else { return }
        transform(&downloads[index])
    }

    private func downloadsFolder() -> URL {
        let manager = FileManager.default
        let folder = manager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        if !manager.fileExists(atPath: folder.path) {
            try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder
    }

    private func uniqueFileURL(in folder: URL, filename: String) -> URL {
        let manager = FileManager.default
        let baseName = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        var candidate = folder.appendingPathComponent(filename)
        var counter = 1

        while manager.fileExists(atPath: candidate.path) {
            let nextName = ext.isEmpty ? "\(baseName) (\(counter))" : "\(baseName) (\(counter)).\(ext)"
            candidate = folder.appendingPathComponent(nextName)
            counter += 1
        }
        return candidate
    }

    private func sanitizeFilename(_ filename: String) -> String {
        let cleaned = filename
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "download" : cleaned
    }

    // MARK: - Observation

    private func bind() {
        let main = DispatchQueue.main

        webView.publisher(for: \.estimatedProgress, options: [.initial, .new])
            .receive(on: main)
            .sink { [weak self] value in self?.progress = value }
            .store(in: &cancellables)

        webView.publisher(for: \.isLoading, options: [.initial, .new])
            .receive(on: main)
            .sink { [weak self] value in self?.isLoading = value }
            .store(in: &cancellables)

        webView.publisher(for: \.canGoBack, options: [.initial, .new])
            .receive(on: main)
            .sink { [weak self] value in self?.canGoBack = value }
            .store(in: &cancellables)

        webView.publisher(for: \.canGoForward, options: [.initial, .new])
            .receive(on: main)
            .sink { [weak self] value in self?.canGoForward = value }
            .store(in: &cancellables)

        webView.publisher(for: \.title)
            .compactMap { $0 }
            .receive(on: main)
            .sink { [weak self] value in self?.pageTitle = value }
            .store(in: &cancellables)
    }

    private func showError(_ message: String) {
        let escaped = message
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")

        let html = """
        <!doctype html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        html, body { margin: 0; height: 100%; background: #000; }
        body {
            font-family: -apple-system, system-ui, sans-serif;
            color: #fff;
            display: flex;
            align-items: center;
            justify-content: center;
            text-align: center;
        }
        .brand {
            font-size: 46px;
            font-weight: 900;
            color: #ff2033;
            text-shadow: 0 0 26px rgba(255, 32, 51, 0.65);
        }
        .title { font-size: 17px; font-weight: 600; margin: 20px 0 6px; }
        .detail { font-size: 14px; color: rgba(255, 255, 255, 0.5); margin: 0; }
        </style>
        </head>
        <body>
        <div style="padding: 32px;">
            <div class="brand">UG</div>
            <p class="title">Can&rsquo;t open this page</p>
            <p class="detail">\(escaped)</p>
        </div>
        </body>
        </html>
        """
        hasStarted = true
        webView.loadHTMLString(html, baseURL: nil)
    }
}

// MARK: - WKNavigationDelegate

extension BrowserViewModel: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        hasStarted = true
        if let url = webView.url, url.absoluteString != "about:blank" {
            addressText = url.absoluteString
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let url = webView.url,
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            if !isPrivate {
                let title = webView.title ?? pageTitle
                BrowserStore.shared.addHistory(title: title, urlString: url.absoluteString)
            }
        }
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            onOpenNewTab?(navigationAction.request)
        } else if navigationAction.targetFrame?.isMainFrame == false {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        preferences: WKWebpagePreferences,
        decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
    ) {
        if #available(iOS 14.5, *), navigationAction.shouldPerformDownload {
            decisionHandler(.download, preferences)
        } else {
            decisionHandler(.allow, preferences)
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        if #available(iOS 14.5, *) {
            if !navigationResponse.canShowMIMEType {
                decisionHandler(.download)
                return
            }
            if let http = navigationResponse.response as? HTTPURLResponse,
               let disposition = http.value(forHTTPHeaderField: "Content-Disposition"),
               disposition.lowercased().contains("attachment") {
                decisionHandler(.download)
                return
            }
        }
        decisionHandler(.allow)
    }

    @available(iOS 14.5, *)
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        let url = navigationAction.request.url
        registerDownload(
            download,
            filename: url?.lastPathComponent ?? "download",
            sourceURL: url
        )
    }

    @available(iOS 14.5, *)
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        let url = navigationResponse.response.url
        registerDownload(
            download,
            filename: navigationResponse.response.suggestedFilename ?? url?.lastPathComponent ?? "download",
            sourceURL: url
        )
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        showError(error.localizedDescription)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        showError(error.localizedDescription)
    }
}

// MARK: - WKDownloadDelegate

@available(iOS 14.5, *)
extension BrowserViewModel: WKDownloadDelegate {
    func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        guard let id = activeDownloadIDs[ObjectIdentifier(download)] else {
            completionHandler(nil)
            return
        }

        let folder = downloadsFolder()
        let destination = uniqueFileURL(in: folder, filename: sanitizeFilename(suggestedFilename))
        updateDownload(id) { item in
            item.filename = destination.lastPathComponent
            item.fileURL = destination
        }
        completionHandler(destination)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let id = activeDownloadIDs.removeValue(forKey: ObjectIdentifier(download)) else { return }
        downloadObjects[id] = nil
        downloadCancellables[id] = nil
        updateDownload(id) { item in
            guard item.state == .downloading else { return }
            item.progress = 1
            item.state = .finished
            if item.totalBytes > 0 {
                item.receivedBytes = item.totalBytes
            }
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        guard let id = activeDownloadIDs.removeValue(forKey: ObjectIdentifier(download)) else { return }
        downloadObjects[id] = nil
        downloadCancellables[id] = nil
        if (error as NSError).code == NSURLErrorCancelled { return }
        updateDownload(id) { item in
            guard item.state == .downloading else { return }
            item.state = .failed(error.localizedDescription)
        }
    }
}
