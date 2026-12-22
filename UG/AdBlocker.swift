//
//  AdBlocker.swift
//  UG
//
//  Adapter between the toggle UI and the best UG adblocker
//  (v1.5 aggressive engine: AdBlockEngine + CosmeticScripts +
//  rules.json with ~35k EasyList/EasyPrivacy/uBlock rules).
//  Replaces the weak ~50-domain list FreeMilk shipped.
//

import Foundation
import WebKit

enum AdBlocker {
    private static let lock = NSLock()
    private static var generations: [ObjectIdentifier: UUID] = [:]

    static func install(on controller: WKUserContentController) {
        setEnabled(true, on: controller)
    }

    static func setEnabled(_ enabled: Bool, on controller: WKUserContentController) {
        let key = ObjectIdentifier(controller)
        let generation = UUID()
        lock.lock()
        generations[key] = generation
        lock.unlock()

        controller.removeAllUserScripts()
        controller.removeAllContentRuleLists()
        AdBlockEngine.shared.isEnabled = enabled
        guard enabled else { return }

        for script in CosmeticScripts.userScripts() {
            controller.addUserScript(script)
        }
        AdBlockEngine.shared.prepare {
            lock.lock()
            let isCurrent = generations[key] == generation
            lock.unlock()
            guard isCurrent, AdBlockEngine.shared.isEnabled else { return }
            for list in AdBlockEngine.shared.ruleLists {
                controller.add(list)
            }
        }
    }

    static func forget(_ controller: WKUserContentController) {
        lock.lock()
        generations.removeValue(forKey: ObjectIdentifier(controller))
        lock.unlock()
    }
}
