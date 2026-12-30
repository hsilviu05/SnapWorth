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

  // The site's palette and type (the --surface, --ink, --border and
  // --terra-* tokens in index.html), light and dark, so the notice reads as
  // part of the page. Reject and Accept are the same size and weight; Accept
  // is filled, Reject outlined in the same colour.
  var CSS =
    "#sw-consent{--c-bg:#FFFFFF;--c-ink:#1C1410;--c-line:#E8DDD7;--c-fill:#A94E29;--c-text:#A94E29;" +
    "position:fixed;left:12px;right:12px;bottom:12px;z-index:2147483000;max-width:560px;margin:0 auto;" +
    "background:var(--c-bg);color:var(--c-ink);border:1px solid var(--c-line);border-radius:16px;" +
    "box-shadow:0 10px 34px rgba(28,20,16,.22);padding:16px 18px;" +
    "font:15px/1.5 'DM Sans',system-ui,-apple-system,sans-serif}" +
    "#sw-consent p{margin:0 0 12px}" +
    "#sw-consent a{color:var(--c-text);text-decoration:underline;text-underline-offset:2px}" +
    "#sw-consent .sw-row{display:flex;gap:10px}" +
    "#sw-consent button{flex:1;min-height:46px;border-radius:999px;border:1.5px solid var(--c-fill);" +
    "font:600 15px 'DM Sans',system-ui,-apple-system,sans-serif;cursor:pointer}" +
    "#sw-consent .sw-no{background:transparent;color:var(--c-text);border-color:var(--c-text)}" +
    "#sw-consent .sw-yes{background:var(--c-fill);color:#FFFFFF}" +
    "#sw-consent button:focus-visible{outline:2px solid var(--c-text);outline-offset:2px}" +
    "@media (prefers-color-scheme:dark){#sw-consent{--c-bg:#2A2320;--c-ink:#F6F1ED;--c-line:#382D27;" +
    "--c-text:#EC8A63;box-shadow:0 10px 34px rgba(0,0,0,.5)}}";

  function show() {
    if (banner) return;
    if (!document.getElementById("sw-consent-css")) {
      var st = el("style", { id: "sw-consent-css" });
      st.textContent = CSS;
      document.head.appendChild(st);
    }
    banner = el("div", { id: "sw-consent", role: "dialog", "aria-label": t.settings, "aria-live": "polite" });
    var p = el("p", {}, t.msg + " ");
    p.appendChild(el("a", { href: POLICY, target: "_blank", rel: "noopener" }, t.more));
    var row = el("div", { "class": "sw-row" });
    var no = el("button", { type: "button", "class": "sw-no" }, t.no);
    var yes = el("button", { type: "button", "class": "sw-yes" }, t.yes);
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
