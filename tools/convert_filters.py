#!/usr/bin/env python3
"""
Convert EasyList / EasyPrivacy / uBlock-Origin style filter lists into
Apple WKContentRuleList JSON for UG Browser.

Supported (the subset WebKit can express):
  ||domain^                     -> block requests to domain + subdomains
  ||domain^$third-party         -> block, third-party only
  @@||domain^                   -> ignore-previous-rules (exception)
  ##selector                    -> css-display-none on every site
  domain##selector              -> css-display-none on that domain
Skipped (WebKit has no equivalent): scriptlets (##+js), procedural
cosmetics (:has-text etc.), regex rules (/.../), $redirect/$csp/etc.
Those are counted and reported, never silently claimed as converted.

Usage:
  python3 convert_filters.py                 # bundled seed domains only
  python3 convert_filters.py --download      # fetch EasyList+EasyPrivacy+uBlock
  python3 convert_filters.py --input list.txt --input other.txt
Output: app/Resources/rules.json  (list of WKContentRuleList rules)

Filter lists are NOT redistributed in this repo; --download fetches them
at build time. EasyList/EasyPrivacy: CC BY-SA 3.0 / GPLv3, easylist.to.
uBlock Origin filters: GPLv3, github.com/uBlockOrigin/uAssets.
"""
import argparse, json, re, sys, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCES = [
    "https://easylist.to/easylist/easylist.txt",
    "https://easylist.to/easylist/easyprivacy.txt",
    "https://raw.githubusercontent.com/uBlockOrigin/uAssets/master/filters/filters.txt",
    "https://raw.githubusercontent.com/uBlockOrigin/uAssets/master/filters/privacy.txt",
]

# Bundled seed: major ad / tracker / popunder networks, so the app blocks
# well even before a --download build. Not a substitute for the full lists.
SEED_DOMAINS = """
doubleclick.net googlesyndication.com googleadservices.com google-analytics.com
googletagmanager.com googletagservices.com adservice.google.com pagead2.googlesyndication.com
amazon-adsystem.com ads.yahoo.com advertising.com adnxs.com appnexus.com
criteo.com criteo.net taboola.com outbrain.com mgid.com revcontent.com
content.ad zergnet.com disqusads.com pubmatic.com rubiconproject.com
openx.net smartadserver.com adform.net adroll.com quantserve.com scorecardresearch.com
chartbeat.com hotjar.com fullstory.com mixpanel.com amplitude.com heap.io mouseflow.com luckyorange.com crazyegg.com optimizely.com
appsflyer.com adjust.com kochava.com singular.net tenjin.io
analytics.twitter.com ads.twitter.com
ads.linkedin.com snap.licdn.com ads.pinterest.com analytics.pinterest.com
bat.bing.com ads.microsoft.com clarity.ms ads.tiktok.com analytics.tiktok.com
monetate.net evergage.com bluekai.com demdex.net omtrdc.net everesttech.net
adsrvr.org adition.com yieldlab.net teads.tv teads.com spotxchange.com
spotx.tv springserve.com cedexis.com moatads.com adsafeprotected.com doubleverify.com
integralads.com viewdeos.com vidazoo.com conatix.com primis.tech anyclip.com
exoclick.com exosrv.com trafficjunky.net juicyads.com adsterra.com adsterra.net
propellerads.com popads.net popcash.net hilltopads.net evadav.com richads.com
push.house megapush.com notix.io gravitec.net webpush.io pushwoosh.com clevertap.com moengage.com webengage.com
inmobi.com chartboost.com applovin.com applvn.com unityads.unity3d.com vungle.com
ironsrc.com iron-src.com adcolony.com tapjoy.com fyber.com smaato.net
mopub.com admob.com googleads.g.doubleclick.net static.doubleclick.net
ad.doubleclick.net adclick.g.doubleclick.net partner.googleadservices.com
tpc.googlesyndication.com syndication.twitter.com ads-api.twitter.com
media.net contextual.media.net gumgum.com triplelift.com sharethrough.com
indexexchange.com casalemedia.com districtm.io sovrn.com lijit.com
bidswitch.net bttrack.com rlcdn.com crwdcntrl.net lotame.com blueconic.com
permutive.com nativo.com plista.com
ligatus.com outbrainimg.com taboolasyndication.com trc.taboola.com
cdn.taboola.com images.taboola.com widgets.outbrain.com vr.outbrain.com
aax.amazon-adsystem.com s.amazon-adsystem.com z-na.amazon-adsystem.com
fls-na.amazon.com unagi.amazon.com advertising-api-eu.amazon.com
adsystem.amazon.com adtago.s3.amazonaws.com analyticsengine.s3.amazonaws.com
advice-ads.s3.amazonaws.com analytics.s3.amazonaws.com clicks.aweber.com
pixel.wp.com stats.wp.com widget.quantcast.com quantcast.com
connect.quantserve.com pixel.quantserve.com secure.quantserve.com
b.scorecardresearch.com sb.scorecardresearch.com beacon.krxd.net
cdn.krxd.net usermatch.krxd.net sync.crwdcntrl.net tags.crwdcntrl.net
ad.crwdcntrl.net bcp.crwdcntrl.net cookie.crwdcntrl.net
match.adsrvr.org insight.adsrvr.org insightapi.adsrvr.org
cm.g.doubleclick.net stats.g.doubleclick.net ad.doubleclick.net
securepubads.g.doubleclick.net pubads.g.doubleclick.net
partnerad.l.doubleclick.net m.doubleclick.net fls.doubleclick.net
googleads4.g.doubleclick.net googleads6.g.doubleclick.net
creativecdn.com cdn.creativecdn.com track.creativecdn.com
ad.360yield.com acdn.adnxs.com an.facebook.com px.ads.linkedin.com
analytics.yahoo.com ads.yahoo.com gemini.yahoo.com beap.gemini.yahoo.com adserver.yahoo.com click.yahoo.com
innovid.com ads.innovid.com
serving-sys.com bs.serving-sys.com ad.serving-sys.com
2mdn.net ads.youtube.com
s0.2mdn.net tpc.googlesyndication.com
pagead.googlesyndication.com adwords.google.com ads.google.com
adservice.google.co.uk adservice.google.de adservice.google.fr
adservice.google.ca adservice.google.com.au adservice.google.co.jp
adservice.google.co.in adservice.google.com.br adservice.google.es
adservice.google.it adservice.google.nl adservice.google.pl
adservice.google.ru adservice.google.se adservice.google.ch
adservice.google.at adservice.google.be adservice.google.dk
adservice.google.fi adservice.google.no adservice.google.pt
adservice.google.gr adservice.google.cz adservice.google.hu
adservice.google.ro adservice.google.sk adservice.google.bg
adservice.google.hr adservice.google.si adservice.google.lt
adservice.google.lv adservice.google.ee adservice.google.ie
adservice.google.lu adservice.google.mt adservice.google.cy
coinzilla.com coinmedia.co a-ads.com adbit.co coinad.com
bitmedia.io cointraffic.io adshares.net bitcoset.com
popunder.net popundertotal.com adskeeper.co.uk adskeeper.com
mgid.com servicer.mgid.com js.mgid.com widget.mgid.com
native.mgid.com images.mgid.com cdn.mgid.com
clickadu.com clickadu.net adcash.com adcash.net propellerads.net
ad-maven.com admaven.com popmyads.com adbuff.com
admaven.net bidvertiser.com bidvertiser.net adstract.com
yllix.com yllix.net adnium.com adnium.net trafficfactory.biz
trafficfactory.com exoclick.net exoclick.co exosrv.net
syndication.exoclick.com main.exoclick.com static.exoclick.com
ads.exoclick.com video.exoclick.com banner.exoclick.com
yektanet.com sabavision.com adro.co mediaad.org clickyab.com
tablighat.com anetwork.ir adivery.com najva.com pushe.co
""".split()

# Generic cosmetic selectors (ad containers / banners / popups / sticky bars).
# Deliberately conservative: no bare "aside"/"header" that would break sites.
SEED_SELECTORS = [
    ".adsbygoogle", "ins.adsbygoogle", ".ad-banner", ".adBanner", ".banner-ad",
    ".advertisement", ".advert", ".ads-container", ".ad-container", ".ad-wrapper",
    ".ad-slot", ".adslot", ".dfp-ad", ".gpt-ad", ".google-ad", "#google_ads_iframe",
    "iframe[src*='doubleclick']", "iframe[src*='googlesyndication']",
    "iframe[src*='amazon-adsystem']", "iframe[src*='taboola']",
    "iframe[src*='outbrain']", "iframe[id^='google_ads']",
    "[id^='div-gpt-ad']", "[id^='google_ads_']", "[class*='ad-slot']",
    ".taboola", ".trc_related_container", ".OUTBRAIN", ".outbrain-widget",
    ".mgid-widget", ".revcontent", ".zergnet", ".content-ad",
    ".sticky-ad", ".sticky-ads", ".fixed-ad", ".bottom-ad", ".top-ad",
    ".sidebar-ad", ".side-ad", ".in-article-ad", ".instream-ad",
    ".popunder", ".popup-ad", ".ad-popup", ".interstitial-ad",
    "[class*='cookie-banner']", "[id*='cookie-banner']",
    ".newsletter-popup", ".subscribe-popup", ".paywall-popup",
    ".sponsored-content", ".sponsored-post", ".promoted-content",
    "[data-ad-slot]", "[data-ad-client]", "[data-google-query-id]",
    ".ad-label", ".ads-label", ".advert-label", ".ad-choices",
    "a[href*='doubleclick.net']", "a[href*='adclick']",
    ".video-ads", ".ytp-ad-module", ".ytp-ad-overlay-container",
    ".ytp-ad-player-overlay", ".ytp-ad-image-overlay",
    "ytd-ad-slot-renderer", "ytd-in-feed-ad-layout-renderer",
    "ytd-promoted-sparkles-web-renderer", "ytd-display-ad-renderer",
    "ytd-companion-slot-renderer", "ytd-action-companion-ad-renderer",
    "[class*='yektanet']", "[id^='yektanet']", "[class*='sabavision']",
    "[class*='tablighat']", "[id*='tablighat']", "[id*='mediaad']",
    "#player-ads", "#masthead-ad", "ytm-promoted-sparkles-web-renderer",
]

DOMAIN_RE = re.compile(r"^(?:@@)?\|\|([a-z0-9][a-z0-9\-\.]+\.[a-z]{2,})(?:\^|/|\$|$)")
BAD_SELECTOR = re.compile(r":has-text|:has\(|:xpath|:contains|\+js|:-abp|::|>>|\^")
# Selectors that can hide the whole page/app shell if a list ships them.
DANGEROUS_SELECTOR = re.compile(
    r"^(html|body|\*|main|header|footer|nav|#root|#app|#__next|#content|"
    r"\.container|\.wrapper|\.content|video|iframe)([\s>+~.:#\[]|$)")


def esc(domain: str) -> str:
    return re.escape(domain)


def block_rule(domain: str, third_party: bool = False) -> dict:
    # NEVER block main documents or first-party resources: that broke
    # browsing outright (sites whose own host/resources matched a list
    # entry loaded blank). Ads are third-party subresources.
    trigger = {"url-filter": r"^https?://([^/]*\.)?" + esc(domain) + r"[/:?#]",
               "url-filter-is-case-sensitive": False,
               "load-type": ["third-party"],
               "resource-type": ["script", "image", "style-sheet", "font",
                                  "media", "raw", "svg-document", "ping"]}
    return {"trigger": trigger, "action": {"type": "block"}}


def exception_rule(domain: str) -> dict:
    return {"trigger": {"url-filter": r"^https?://([^/]*\.)?" + esc(domain) + r"[/:?#]",
                         "url-filter-is-case-sensitive": False},
            "action": {"type": "ignore-previous-rules"}}


def css_rule(selectors, domains=None) -> dict:
    trigger = {"url-filter": ".*"}
    if domains:
        trigger["if-domain"] = ["*" + d for d in domains]
    return {"trigger": trigger,
            "action": {"type": "css-display-none", "selector": ", ".join(selectors)}}


def parse(lines, max_domains):
    domains, third, exceptions = {}, set(), set()
    generic_css, site_css = [], {}
    stats = {"lines": 0, "skipped": 0, "scriptlets": 0}
    for raw in lines:
        line = raw.strip()
        stats["lines"] += 1
        if not line or line.startswith(("!", "[", "# ")):
            continue
        if "##+js" in line or "#@#+js" in line:
            stats["scriptlets"] += 1
            continue
        m = DOMAIN_RE.match(line)
        if m and "##" not in line:
            d = m.group(1).lower().strip(".")
            if "/" in d or "*" in d:
                stats["skipped"] += 1
                continue
            if line.startswith("@@"):
                exceptions.add(d)
            else:
                opts = line.split("$", 1)[1] if "$" in line else ""
                if any(o in opts for o in ("redirect", "csp", "removeparam", "rewrite")):
                    stats["skipped"] += 1
                    continue
                domains[d] = True
                if "third-party" in opts or "3p" in opts:
                    third.add(d)
            continue
        if "##" in line and "#@#" not in line:
            left, sel = line.split("##", 1)
            sel = sel.strip()
            if not sel or BAD_SELECTOR.search(sel) or DANGEROUS_SELECTOR.search(sel) or len(sel) > 300:
                stats["skipped"] += 1
                continue
            if not left:
                generic_css.append(sel)
            else:
                for d in left.split(","):
                    d = d.strip().lstrip("~").lower()
                    if d and "*" not in d and "/" not in d:
                        site_css.setdefault(d, []).append(sel)
            continue
        stats["skipped"] += 1

    # Seed first (highest value), then list domains up to the cap.
    ordered = list(dict.fromkeys(SEED_DOMAINS + sorted(domains)))
    ordered = ordered[:max_domains]
    rules = [block_rule(d, d in third) for d in ordered]
    # Exceptions must come after the blocks they cancel.
    # Keep every exception: it may cancel a parent-domain block
    # (||example.com^ blocked, @@||good.example.com^ allowed).
    rules += [exception_rule(d) for d in sorted(exceptions)]
    sels = list(dict.fromkeys(SEED_SELECTORS + generic_css))[:8000]
    for i in range(0, len(sels), 40):          # chunk: selector length limits
        rules.append(css_rule(sels[i:i + 40]))
    for d, ds in sorted(site_css.items()):
        ds = list(dict.fromkeys(ds))
        for i in range(0, len(ds), 40):
            rules.append(css_rule(ds[i:i + 40], [d]))
    stats.update(domains=len(ordered), exceptions=len(exceptions),
                 generic_selectors=len(sels),
                 site_css_domains=len(site_css), rules=len(rules))
    return rules, stats


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--download", action="store_true")
    ap.add_argument("--input", action="append", default=[])
    ap.add_argument("--out", default=str(ROOT / "app/Resources/rules.json"))
    ap.add_argument("--max-domains", type=int, default=40000)
    args = ap.parse_args()

    lines = []
    for path in args.input:
        lines += Path(path).read_text(errors="ignore").splitlines()
    if args.download:
        for url in SOURCES:
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "UGBrowser-filter-converter"})
                with urllib.request.urlopen(req, timeout=60) as r:
                    text = r.read().decode("utf-8", "ignore")
                print(f"fetched {url}: {len(text.splitlines())} lines")
                lines += text.splitlines()
            except Exception as e:  # build must not die if a list is down
                print(f"WARNING: could not fetch {url}: {e}", file=sys.stderr)
    if not lines:
        print("no filter lists given; bundled seed domains/selectors only")

    rules, stats = parse(lines, args.max_domains)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(rules, separators=(",", ":")))
    print(json.dumps(stats, indent=2))
    print(f"wrote {out} ({out.stat().st_size/1024:.0f} KB, {len(rules)} rules)")


if __name__ == "__main__":
    main()
