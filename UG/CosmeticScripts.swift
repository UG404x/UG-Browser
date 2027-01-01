import Foundation
import WebKit

/// Adblock-only injected JS. Runs at document START so ad slots are
/// hidden before first paint.
///  - early CSS for known ad containers
///  - heuristic cleanup of ad-labelled cards and ad-network links/iframes
///  - never hides anything containing a <video>
///  - popunder guard on window.open
///  - YouTube: click Skip Ad, hide overlays, mute unskippable ads
enum CosmeticScripts {

    static func userScripts() -> [WKUserScript] {
        [
            WKUserScript(source: cosmeticJS,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: false),
            WKUserScript(source: youtubeJS,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true),
        ]
    }

    private static let cosmeticJS = """
    (function () {
      if (window.__ugBlockInstalled) return;
      window.__ugBlockInstalled = true;
      var AD_HOSTS = ['doubleclick','googlesyndication','amazon-adsystem',
        'taboola','outbrain','mgid','revcontent','criteo','adnxs','pubmatic',
        'rubiconproject','openx','smartadserver','exoclick','propellerads',
        'popads','adsterra','hilltopads','clickadu','adcash','yllix',
        'yektanet','sabavision','mediaad','clickyab','anetwork','adivery',
        'tablighat','adro.co','najva','pushe.co'];
      var SELECTORS = [
        '.adsbygoogle','ins.adsbygoogle','.ad-banner','.banner-ad',
        '.advertisement','.ads-container','.ad-container','.ad-wrapper',
        '.ad-slot','.dfp-ad','.gpt-ad','[id^="div-gpt-ad"]',
        '[id^="google_ads_"]','.taboola','.OUTBRAIN','.mgid-widget',
        '.sticky-ad','.bottom-ad','.sidebar-ad','.in-article-ad',
        '.popup-ad','.interstitial-ad','.sponsored-content',
        '[data-ad-slot]','[data-ad-client]','.newsletter-popup',
        '[class*="advert"]','[id*="advert"]','[class*="tablighat"]',
        '[id*="tablighat"]','[class*="yektanet"]','[id^="yektanet"]',
        '[class*="sabavision"]','[id*="sabavision"]','[id*="mediaad"]',
        '[class*="ad-box"]','[class*="ads-box"]','[id*="ad-box"]'
      ];
      // Early CSS so slots never paint.
      try {
        var style = document.createElement('style');
        style.textContent = SELECTORS.join(',') +
          '{display:none !important;visibility:hidden !important;}';
        (document.head || document.documentElement).appendChild(style);
      } catch (e) {}
      function report(n) {
        if (n > 0 && window.webkit && webkit.messageHandlers.ugblock) {
          webkit.messageHandlers.ugblock.postMessage({hidden: n});
        }
      }
      function hide(el) {
        if (!el || el.dataset.ugHidden) return 0;
        if (el.querySelector && el.querySelector('video')) return 0;
        el.dataset.ugHidden = '1';
        el.style.setProperty('display', 'none', 'important');
        return 1;
      }
      function isAdURL(u) {
        u = String(u || '').toLowerCase();
        for (var i = 0; i < AD_HOSTS.length; i++) {
          if (u.indexOf(AD_HOSTS[i]) !== -1) return true;
        }
        return false;
      }
      function clean() {
        var n = 0;
        try {
          document.querySelectorAll(SELECTORS.join(',')).forEach(function (el) {
            n += hide(el);
          });
          document.querySelectorAll('iframe').forEach(function (f) {
            if (isAdURL(f.src)) { f.remove(); n++; }
          });
          // Ad-labelled cards: a small element whose whole text is an
          // ad label ("Ad", "Sponsored", Persian تبلیغ) -> hide the
          // card around it, climbing at most 4 levels and never
          // swallowing the video player or a big content block.
          document.querySelectorAll('span,div,small,label').forEach(function (el) {
            if (el.children.length > 0) return;
            var t = (el.textContent || '').trim();
            if (t !== 'تبلیغ' && t !== 'Ad' && t !== 'Ads' &&
                t !== 'Sponsored' && t !== 'Advertisement') return;
            var card = el;
            for (var i = 0; i < 4 && card.parentElement; i++) {
              var parent = card.parentElement;
              if (parent.querySelector('video')) break;
              if ((parent.textContent || '').length > 400) break;
              card = parent;
              if (card.querySelector('a[href],img')) break;
            }
            if (card !== el) n += hide(card);
          });
          // Links straight to ad networks (banner cards).
          document.querySelectorAll('a[href]').forEach(function (a) {
            if (isAdURL(a.href)) {
              var card = a;
              for (var i = 0; i < 3 && card.parentElement; i++) {
                if (card.parentElement.querySelector('video')) break;
                card = card.parentElement;
                if ((card.textContent || '').length > 400) { card = a; break; }
              }
              n += hide(card);
            }
          });
        } catch (e) {}
        report(n);
      }
      if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', clean);
      } else { clean(); }
      var pending = false;
      var observer = new MutationObserver(function () {
        if (pending) return;
        pending = true;
        setTimeout(function () { pending = false; clean(); }, 350);
      });
      if (document.documentElement) {
        observer.observe(document.documentElement,
                         {childList: true, subtree: true});
      }
      setInterval(clean, 2000);
      var realOpen = window.open;
      window.open = function (url) {
        if (isAdURL(url)) { report(1); return null; }
        return realOpen.apply(window, arguments);
      };
    })();
    """

    private static let youtubeJS = """
    (function () {
      if (!/(^|\\.)youtube\\.com$/.test(location.hostname)) return;
      if (window.__ugYouTubeInstalled) return;
      window.__ugYouTubeInstalled = true;
      var mutedByUs = false;
      function tick() {
        try {
          var skip = document.querySelector(
            '.ytp-skip-ad-button, .ytp-ad-skip-button, ' +
            '.ytp-ad-skip-button-modern, button.ytp-skip-ad-button');
          if (skip) skip.click();
          document.querySelectorAll(
            '.ytp-ad-overlay-container, .ytp-ad-player-overlay, ' +
            '.ytp-ad-image-overlay, .ytp-ad-text-overlay, ' +
            'ytd-ad-slot-renderer, ytd-in-feed-ad-layout-renderer, ' +
            'ytd-promoted-sparkles-web-renderer, ytd-display-ad-renderer, ' +
            '#player-ads, #masthead-ad'
          ).forEach(function (el) {
            el.style.setProperty('display', 'none', 'important');
          });
          var player = document.querySelector('.html5-video-player');
          var video = document.querySelector('video');
          if (player && video) {
            var adShowing = player.classList.contains('ad-showing') ||
                            player.classList.contains('ad-interrupting');
            if (adShowing && !video.muted) { video.muted = true; mutedByUs = true; }
            if (!adShowing && mutedByUs) { video.muted = false; mutedByUs = false; }
          }
        } catch (e) {}
      }
      tick();
      setInterval(tick, 500);
    })();
    """
}
