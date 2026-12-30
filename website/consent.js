/* Google Analytics 4, loaded only after the visitor says yes.
 *
 * Vercel Web Analytics stays on every page as the cookieless count. GA sets
 * cookies (_ga, _ga_<id>), which the ePrivacy rules require consent for, so
 * nothing of Google's is requested until "Accept" is pressed: no Consent Mode
 * "denied" pings either, which some EU regulators also treat as needing
 * consent. "Reject" is as large and as close as "Accept".
 *
 * GA_ID empty means the file does nothing at all: no banner, no link. Pages
 * can load it before the property exists.
 *
 * The choice is kept in localStorage under KEY, never sent anywhere. Bump
 * VERSION when what GA is used for changes, and everyone is asked again.
 * "Cookie settings" is added to the page's <footer> so the choice can be
 * withdrawn as easily as it was given; withdrawing deletes the GA cookies.
 */
(function () {
  "use strict";
  var GA_ID = "G-SBDZ4CW2HC";
  var KEY = "sw-consent";
  var VERSION = 1;
  var POLICY = "https://api.snapworth.eu/privacy#website";

  if (!/^G-[A-Z0-9]+$/.test(GA_ID)) return;

  var TEXT = {
    en: { msg: "May we use Google Analytics cookies to see how visitors use this site? We never use them for ads.",
          yes: "Accept", no: "Reject", more: "Privacy policy", settings: "Cookie settings" },
    fr: { msg: "Pouvons-nous utiliser les cookies de Google Analytics pour voir comment ce site est utilisé ? Jamais pour de la publicité.",
          yes: "Accepter", no: "Refuser", more: "Politique de confidentialité", settings: "Paramètres des cookies" },
    de: { msg: "Dürfen wir Cookies von Google Analytics nutzen, um zu sehen, wie diese Website genutzt wird? Nie für Werbung.",
          yes: "Akzeptieren", no: "Ablehnen", more: "Datenschutzerklärung", settings: "Cookie-Einstellungen" },
    it: { msg: "Possiamo usare i cookie di Google Analytics per capire come viene usato questo sito? Mai per la pubblicità.",
          yes: "Accetta", no: "Rifiuta", more: "Informativa sulla privacy", settings: "Impostazioni cookie" },
    es: { msg: "¿Podemos usar cookies de Google Analytics para ver cómo se usa este sitio? Nunca para publicidad.",
          yes: "Aceptar", no: "Rechazar", more: "Política de privacidad", settings: "Configuración de cookies" },
    ro: { msg: "Putem folosi cookie-uri Google Analytics ca să vedem cum este folosit acest site? Niciodată pentru reclame.",
          yes: "Accept", no: "Refuz", more: "Politica de confidențialitate", settings: "Setări cookie-uri" }
  };
  var lang = (document.documentElement.lang || "en").slice(0, 2).toLowerCase();
  var t = TEXT[lang] || TEXT.en;

  function stored() {
    try {
      var v = JSON.parse(localStorage.getItem(KEY) || "null");
      return v && v.v === VERSION && (v.c === "granted" || v.c === "denied") ? v.c : null;
    } catch (e) { return null; }
  }
  function store(choice) {
    try { localStorage.setItem(KEY, JSON.stringify({ v: VERSION, c: choice })); } catch (e) { /* private mode: ask again next visit */ }
  }

  // An invite code is one person's referral handle (invite.html), so it is
  // masked in the page address and in the referrer of the page after it.
  function mask(url) { return url ? url.replace(/\/i\/[^\/?#]+/, "/i/[code]") : url; }

  var loaded = false;
  function loadGA() {
    if (loaded) return;
    loaded = true;
    window.dataLayer = window.dataLayer || [];
    window.gtag = function () { window.dataLayer.push(arguments); };
    window.gtag("js", new Date());
    window.gtag("config", GA_ID, {
      page_location: mask(location.href),
      page_referrer: mask(document.referrer),
      allow_google_signals: false,
      allow_ad_personalization_signals: false
    });
    var s = document.createElement("script");
    s.async = true;
    s.src = "https://www.googletagmanager.com/gtag/js?id=" + encodeURIComponent(GA_ID);
    document.head.appendChild(s);
  }

  // The same taps WEB_CLICK_BEACON counts, as a GA event, so a campaign's
  // taps can be set beside the pages and sources that led to them.
  document.addEventListener("click", function (e) {
    if (!loaded) return;
    var a = e.target.closest && e.target.closest('a[href*="apps.apple.com"]');
    var m = a && /[?&]ct=([a-z0-9_-]+)/.exec(a.href);
    if (m) window.gtag("event", "app_store_click", { campaign: m[1], transport_type: "beacon" });
  }, true);

  function clearGACookies() {
    var host = location.hostname.split(".");
    var domains = [""];
    for (var i = 0; i < host.length - 1; i++) domains.push("; domain=." + host.slice(i).join("."));
    document.cookie.split(";").forEach(function (c) {
      var name = c.split("=")[0].trim();
      if (name === "_ga" || name.indexOf("_ga_") === 0 || name === "_gid") {
        domains.forEach(function (d) {
          document.cookie = name + "=; expires=Thu, 01 Jan 1970 00:00:00 GMT; path=/" + d;
        });
      }
    });
  }

  var banner = null;
  function close() { if (banner) { banner.remove(); banner = null; } }
  function decide(choice) {
    var was = stored();
    store(choice);
    close();
    if (choice === "granted") loadGA();
    else if (was === "granted" || loaded) {
      clearGACookies();
      // gtag.js is already running in this page; a reload is the only way to stop it.
      if (loaded) location.reload();
    }
  }

  function el(tag, attrs, text) {
    var n = document.createElement(tag);
    for (var k in attrs) n.setAttribute(k, attrs[k]);
    if (text) n.textContent = text;
    return n;
  }

  function show() {
    if (banner) return;
    banner = el("div", { id: "sw-consent", role: "dialog", "aria-label": t.settings, "aria-live": "polite",
      style: "position:fixed;left:12px;right:12px;bottom:12px;z-index:2147483000;max-width:560px;margin:0 auto;" +
             "background:#fff;color:#1a1a1a;border:1px solid rgba(0,0,0,.12);border-radius:14px;" +
             "box-shadow:0 8px 30px rgba(0,0,0,.18);padding:14px 16px;font:15px/1.45 system-ui,-apple-system,sans-serif" });
    var p = el("p", { style: "margin:0 0 10px" }, t.msg + " ");
    var link = el("a", { href: POLICY, target: "_blank", rel: "noopener", style: "color:inherit;text-decoration:underline" }, t.more);
    p.appendChild(link);
    var row = el("div", { style: "display:flex;gap:8px" });
    var btn = "flex:1;min-height:44px;border-radius:10px;font:600 15px system-ui,-apple-system,sans-serif;cursor:pointer;";
    var no = el("button", { type: "button", style: btn + "background:#fff;color:#1a1a1a;border:1.5px solid #1a1a1a" }, t.no);
    var yes = el("button", { type: "button", style: btn + "background:#1a1a1a;color:#fff;border:1.5px solid #1a1a1a" }, t.yes);
    no.addEventListener("click", function () { decide("denied"); });
    yes.addEventListener("click", function () { decide("granted"); });
    row.appendChild(no);
    row.appendChild(yes);
    banner.appendChild(p);
    banner.appendChild(row);
    document.body.appendChild(banner);
  }

  function addSettingsLink() {
    var footer = document.querySelector("footer");
    if (!footer) return;
    var a = el("a", { href: "#cookie-settings", style: "cursor:pointer" }, t.settings);
    a.addEventListener("click", function (e) { e.preventDefault(); show(); });
    var wrap = el("p", { style: "margin:8px 0 0;font-size:inherit" });
    wrap.appendChild(a);
    footer.appendChild(wrap);
  }

  function start() {
    addSettingsLink();
    var c = stored();
    if (c === "granted") loadGA();
    else if (c === null) show();
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start);
  else start();
})();
