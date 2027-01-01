import Combine
import Foundation
import WebKit

/// Compiles the bundled WKContentRuleList JSON (built by
/// tools/convert_filters.py from EasyList/EasyPrivacy/uBlock-style lists)
/// and hands the compiled lists to every tab's WKWebView.
///
/// WebKit caps a single rule list and compiles slowly with tens of
/// thousands of regexes, so the JSON is split into chunks, each compiled
/// under its own identifier. WKContentRuleListStore caches the compiled
/// form on disk, so only the first launch pays the full cost.
final class AdBlockEngine: ObservableObject {
    static let shared = AdBlockEngine()

    @Published private(set) var isReady = false
    @Published private(set) var ruleCount = 0
    /// Shield state is SESSION-ONLY: every launch starts ON.
    /// v1.3 screenshot (Dec 19) showed ADBLOCK OFF on the home page
    /// because a shield tap persisted under ugblock.enabled.v2 and
    /// survived relaunch — looks broken, ads everywhere. Turning the
    /// shield off now lasts only until the app closes.
    @Published var isEnabled = true

    private(set) var ruleLists: [WKContentRuleList] = []
    /// Hosts extracted from the block rules, for popup/navigation checks
    /// (WKContentRuleList itself never reports what it blocked).
    private(set) var blockedHosts: Set<String> = []

    private let chunkSize = 4000
    private let version = "v3"
    private var isPreparing = false
    private var prepareCallbacks: [() -> Void] = []

    private init() {
        // Clear the old persisted OFF (v1/v2 keys) so nothing can
        // resurrect it; isEnabled always starts true (see above).
        UserDefaults.standard.removeObject(forKey: "ugblock.enabled")
        UserDefaults.standard.removeObject(forKey: "ugblock.enabled.v2")
    }

    func prepare(completion: @escaping () -> Void) {
        if isReady { completion(); return }
        prepareCallbacks.append(completion)
        guard !isPreparing else { return }
        isPreparing = true
        guard let url = Bundle.main.url(forResource: "rules", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let all = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]]
        else {
            NSLog("UG Browser: rules.json missing or unreadable")
            finishPreparing()
            return
        }
        ruleCount = all.count
        blockedHosts = Self.extractHosts(from: all)

        // WKContentRuleListStore.default() is Optional in the current
        // SDK: unwrap once, before entering the dispatch group, so a
        // nil store can never strand the group or crash on a force
        // unwrap. Cosmetic scripts still apply without rule lists.
        guard let store = WKContentRuleListStore.default() else {
            NSLog("UG Browser: WKContentRuleListStore unavailable")
            finishPreparing()
            return
        }

        let chunks = stride(from: 0, to: all.count, by: chunkSize).map {
            Array(all[$0..<min($0 + chunkSize, all.count)])
        }
        let group = DispatchGroup()
        // Boxed so completion closures (unknown queue) never mutate a
        // captured var; all access is lock-guarded.
        final class CompiledBox {
            private var lists: [Int: WKContentRuleList] = [:]
            private let lock = NSLock()
            func set(_ list: WKContentRuleList, at index: Int) {
                lock.lock(); lists[index] = list; lock.unlock()
            }
            func sortedLists() -> [WKContentRuleList] {
                lock.lock(); defer { lock.unlock() }
                return lists.sorted { $0.key < $1.key }.map { $0.value }
            }
        }
        let compiled = CompiledBox()

        for (index, chunk) in chunks.enumerated() {
            guard let chunkData = try? JSONSerialization.data(withJSONObject: chunk),
                  let json = String(data: chunkData, encoding: .utf8) else { continue }
            group.enter()
            let identifier = "ugbrowser-\(version)-\(index)"
            store.lookUpContentRuleList(forIdentifier: identifier) { cached, _ in
                if let cached = cached {
                    compiled.set(cached, at: index)
                    group.leave()
                    return
                }
                store.compileContentRuleList(
                    forIdentifier: identifier,
                    encodedContentRuleList: json
                ) { list, error in
                    if let list = list {
                        compiled.set(list, at: index)
                    } else {
                        NSLog("UG Browser: rule chunk \(index) failed: \(String(describing: error))")
                    }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) {
            self.ruleLists = compiled.sortedLists()
            NSLog("UG Browser: \(self.ruleLists.count) rule lists, \(self.ruleCount) rules")
            self.finishPreparing()
        }
    }

    /// Main-queue only (prepare callers and the group notify are main).
    private func finishPreparing() {
        isReady = true
        isPreparing = false
        let callbacks = prepareCallbacks
        prepareCallbacks = []
        callbacks.forEach { $0() }
    }

    func isBlocked(host: String?) -> Bool {
        guard isEnabled, let host = host?.lowercased() else { return false }
        if blockedHosts.contains(host) { return true }
        // walk parent domains: ads.foo.doubleclick.net -> doubleclick.net
        var parts = host.split(separator: ".").map(String.init)
        while parts.count > 2 {
            parts.removeFirst()
            if blockedHosts.contains(parts.joined(separator: ".")) { return true }
        }
        return false
    }

    private static func extractHosts(from rules: [[String: Any]]) -> Set<String> {
        var hosts = Set<String>()
        for rule in rules {
            guard let action = rule["action"] as? [String: Any],
                  action["type"] as? String == "block",
                  let trigger = rule["trigger"] as? [String: Any],
                  let filter = trigger["url-filter"] as? String,
                  let start = filter.range(of: ")?"),
                  let end = filter.range(of: "[/:?#]"),
                  end.lowerBound > start.upperBound
            else { continue }
            let raw = String(filter[start.upperBound..<end.lowerBound])
            hosts.insert(raw.replacingOccurrences(of: "\\.", with: ".")
                            .replacingOccurrences(of: "\\-", with: "-"))
        }
        return hosts
    }
}
