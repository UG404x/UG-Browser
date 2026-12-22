//
//  AdBlocker.swift
//  UG
//

import Foundation
import WebKit

enum AdBlocker {
    private static let ruleListIdentifier = "ug-adblock-rules-v1"

    // Resource types safe on every WKWebView version, covering scripts, images,
    // stylesheets, fonts, media, XHR/fetch (raw) and other subresources.
    private static let resourceTypes = [
        "script", "image", "style-sheet", "font", "media",
        "svg-document", "raw", "other"
    ]

    // Ad networks, analytics beacons and tracking endpoints.
    private static let blockedDomains: [String] = [
        "doubleclick.net",
        "googlesyndication.com",
        "googleadservices.com",
        "googletagservices.com",
        "googletagmanager.com",
        "google-analytics.com",
        "ads.google.com",
        "adnxs.com",
        "adsrvr.org",
        "criteo.com",
        "criteo.net",
        "taboola.com",
        "outbrain.com",
        "amazon-adsystem.com",
        "scorecardresearch.com",
        "quantserve.com",
        "quantcount.com",
        "moatads.com",
        "adform.net",
        "rubiconproject.com",
        "pubmatic.com",
        "openx.net",
        "casalemedia.com",
        "serving-sys.com",
        "flashtalking.com",
        "media.net",
        "bidswitch.net",
        "adroll.com",
        "2mdn.net",
        "imasdk.googleapis.com",
        "hotjar.com",
        "mixpanel.com",
        "segment.io",
        "amplitude.com",
        "connect.facebook.net",
        "sc-static.net",
        "ads.yahoo.com",
        "yieldmo.com",
        "teads.tv",
        "sharethrough.com",
        "spotxchange.com",
        "tremorhub.com",
        "innovid.com",
        "springserve.com",
        "undertone.com",
        "simpli.fi",
        "pippio.com",
        "krxd.net",
        "bluekai.com",
        "demdex.net",
        "everesttech.net",
        "omtrdc.net",
        "2o7.net",
        "clarity.ms"
    ]

    // Cosmetic selectors hidden natively by the content rule list.
    private static let cosmeticSelectors: [String] = [
        ".adsbygoogle",
        "ins.adsbygoogle",
        "iframe[id^=\"google_ads_iframe\"]",
        "iframe[src*=\"doubleclick.net\"]",
        "iframe[src*=\"googlesyndication.com\"]",
        "iframe[src*=\"adnxs.com\"]",
        "iframe[src*=\"amazon-adsystem.com\"]",
        "iframe[src*=\"taboola.com\"]",
        "iframe[src*=\"outbrain.com\"]",
        "[id^=\"google_ads_iframe\"]",
        "[id^=\"div-gpt-ad\"]",
        "[id*=\"gpt-ad\"]",
        "[data-ad-slot]",
        "[data-google-query-id]",
        ".ad-banner",
        ".ad-container",
        ".ad-wrapper",
        ".ad-slot",
        ".ad-unit",
        ".advertisement",
        ".advertising",
        ".ad-holder",
        ".ad-box",
        ".ad-top",
        ".ad-sidebar",
        ".ad-inline",
        ".ad-placeholder",
        ".ad-overlay",
        ".ad-banner-wrapper",
        ".sponsored-ad",
        ".banner-ad",
        ".sidebar-ad",
        ".native-ad",
        ".sticky-ad",
        ".top-ad",
        ".bottom-ad",
        ".trc_related_container",
        "div[id^=\"taboola\"]",
        "div[class*=\"taboola\"]",
        "div[id^=\"outbrain\"]"
    ]

    // Extra, more aggressive selectors applied by the injected script.
    private static let scriptSelectors: [String] = [
        "[id^=\"ad-\"]",
        "[class^=\"ad-\"]",
        "[id*=\"-ad-\"]",
        "[class*=\"-ad-\"]",
        "[id*=\"advert\"]",
        "[class*=\"advert\"]",
        "[id*=\"sponsored\"]",
        "[class*=\"sponsored\"]",
        "iframe[src*=\"ads\"]",
        "iframe[src*=\"adserver\"]",
        "iframe[src*=\"adservice\"]",
        "[data-ad]",
        "[data-ad-unit]"
    ]

    // MARK: - Install

    private static let generationLock = NSLock()
    private static var generations: [ObjectIdentifier: UUID] = [:]

    static func install(on controller: WKUserContentController) {
        setEnabled(true, on: controller)
    }

    static func setEnabled(_ enabled: Bool, on controller: WKUserContentController) {
        let key = ObjectIdentifier(controller)
        let generation = UUID()
        generationLock.lock()
        generations[key] = generation
        generationLock.unlock()

        controller.removeAllUserScripts()
        controller.removeAllContentRuleLists()
        guard enabled else { return }

        controller.addUserScript(
            WKUserScript(
                source: scriptSource,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: false
            )
        )

        let variants = [fullRulesJSON, fallbackRulesJSON, minimalRulesJSON]
        compile(attempt: 0, variants: variants, generation: generation, on: controller)
    }

    static func forget(_ controller: WKUserContentController) {
        generationLock.lock()
        generations.removeValue(forKey: ObjectIdentifier(controller))
        generationLock.unlock()
    }

    private static func compile(
        attempt: Int,
        variants: [String],
        generation: UUID,
        on controller: WKUserContentController
    ) {
        guard attempt < variants.count else { return }
        let identifier = attempt == 0 ? ruleListIdentifier : "\(ruleListIdentifier)-\(attempt)"

        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: identifier,
            encodedContentRuleList: variants[attempt]
        ) { list, _ in
            if let list {
                DispatchQueue.main.async {
                    generationLock.lock()
                    let isCurrent = generations[ObjectIdentifier(controller)] == generation
                    generationLock.unlock()
                    guard isCurrent else { return }
                    controller.add(list)
                }
            } else {
                compile(attempt: attempt + 1, variants: variants, generation: generation, on: controller)
            }
        }
    }

    // MARK: - Rules

    private static func urlPattern(for domain: String) -> String {
        let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
        return "^https?://([a-z0-9-]+\\.)*" + escaped + "([/:]|$)"
    }

    private static var cosmeticRule: [String: Any] {
        [
            "trigger": ["url-filter": "^https?://"],
            "action": [
                "type": "css-display-none",
                "selector": cosmeticSelectors.joined(separator: ", ")
            ]
        ]
    }

    private static var fullRulesJSON: String {
        var rules: [[String: Any]] = blockedDomains.map { domain in
            [
                "trigger": [
                    "url-filter": urlPattern(for: domain),
                    "resource-type": resourceTypes
                ],
                "action": ["type": "block"]
            ]
        }
        rules.append(cosmeticRule)
        return jsonString(rules)
    }

    private static var fallbackRulesJSON: String {
        var rules: [[String: Any]] = blockedDomains.map { domain in
            [
                "trigger": ["url-filter": urlPattern(for: domain)],
                "action": ["type": "block"]
            ]
        }
        rules.append(cosmeticRule)
        return jsonString(rules)
    }

    private static var minimalRulesJSON: String {
        let rules: [[String: Any]] = blockedDomains.map { domain in
            [
                "trigger": ["url-filter": urlPattern(for: domain)],
                "action": ["type": "block"]
            ]
        }
        return jsonString(rules)
    }

    private static func jsonString(_ object: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let string = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return string
    }

    // MARK: - Script fallback

    private static var scriptSource: String {
        let selectors = (cosmeticSelectors + scriptSelectors).joined(separator: ",")
        let css = selectors + "{display:none !important;}"

        return """
        (function () {
          var css = \(jsStringLiteral(css));
          function apply() {
            try {
              if (document.getElementById("ug-adblock-style")) { return; }
              var style = document.createElement("style");
              style.id = "ug-adblock-style";
              style.textContent = css;
              (document.head || document.documentElement).appendChild(style);
            } catch (e) {}
          }
          apply();
          if (document.readyState === "loading") {
            document.addEventListener("DOMContentLoaded", apply);
          }
        })();
        """
    }

    private static func jsStringLiteral(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [value]),
              let arrayString = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return String(arrayString.dropFirst().dropLast())
    }
}
