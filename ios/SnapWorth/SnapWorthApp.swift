import SwiftUI
import SwiftData

/// Installs the notification delegate before launch finishes.
///
/// A SwiftUI `.task` does not run until the view appears — after the scene is
/// connected and launch has completed — and `UNUserNotificationCenterDelegate`
/// has to be in place before then, because the response for the notification
/// that *caused* the launch is delivered at exactly that moment. With no
/// delegate installed there was nothing to receive it: `handleOpen` never ran,
/// no route was posted, `markRecapViewed()` never fired, and the user landed on
/// the Scan tab instead of the screen they tapped for. Every notification deep
/// link was dead on a cold launch and worked perfectly from the background,
/// which is the shape of bug that survives manual testing.
///
/// An `AppDelegate` rather than `SnapWorthApp.init()`: `NotificationManager` is
/// `@MainActor`, and nothing else that initialiser calls is, so there is no
/// evidence in this file that it is main-actor isolated.
/// `UIApplicationDelegate`'s methods are annotated `@MainActor` by the SDK, so
/// this needs no assumption about where it runs.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        NotificationManager.shared.registerAsDelegate()
        return true
    }
}

@main
struct SnapWorthApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    // ── Purchase service ──────────────────────────────────────────────────────
    @StateObject private var purchaseService = StoreKitPurchaseService()

    // ── Onboarding state ──────────────────────────────────────────────────────
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    // ── Lifecycle ─────────────────────────────────────────────────────────────
    // Read here rather than in MainTabView because the Control Centre button's
    // App Intent has to be drained above the tab bar: it may arrive before any
    // tab exists.
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Wires the analytics backend (no-op until a TelemetryDeck ID is set)
        // and fires app_opened — the top of the launch funnel.
        AnalyticsBootstrap.start()

        // Subscription analytics only: StoreKit still makes every purchase.
        // Same opt-out as above; no-op until a RevenueCat key is set.
        RevenueCatObserver.start()

        // Reported here, not from inside the container closure.
        //
        // Stored-property initialisers run before this body, and
        // `Analytics.track` is a no-op while no backend is configured — so
        // firing the event at the point of failure would be silently dropped,
        // leaving the code looking instrumented while reporting nothing.
        if let reason = AppLaunchState.persistentStoreFallbackReason {
            Analytics.shared.track(.persistentStoreFallback(reason: reason))
        }

        // After bootstrap, for the same reason: MetricKit delivers
        // asynchronously, and a payload arriving while the analytics backend
        // is still unconfigured would be dropped by the no-op `track`.
        CrashReporter.shared.start()

        // Before any view: onboarding finishing is what tells a new install
        // from an update, and it must not have run yet (`WhatsNew`).
        WhatsNew.recordLaunch(currentVersion: WhatsNew.currentVersion)
    }

    // ── SwiftData container ───────────────────────────────────────────────────
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([ScanResult.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            let container = try ModelContainer(for: schema, configurations: [config])
            // After creation, not before: SwiftData materialises the store file
            // (and its -wal/-shm siblings) as part of opening the container, so
            // there is nothing to set attributes on until this point.
            //
            // `configurations` is a Set, so the URL is read from the config we
            // passed in rather than by indexing into an unordered collection.
            StoreProtection.apply(to: config.url)
            return container
        } catch {
            // Persistent store is corrupt or unreadable; fall back to in-memory
            // so the app stays functional rather than crash-looping on every launch.
            //
            // Behaviour is unchanged — this only records that it happened. The
            // user's history appears empty and this session's work is lost on
            // quit, so a fallback launch must be distinguishable from a healthy
            // one in the data.
            AppLaunchState.recordPersistentStoreFallback(error)
            let fallback = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do {
                return try ModelContainer(for: schema, configurations: [fallback])
            } catch let fallbackError {
                fatalError("SwiftData failed to create even an in-memory container: \(fallbackError). This is a schema programming error.")
            }
        }
    }()

    var body: some Scene {
        WindowGroup {
            // No `preferredColorScheme` — the app follows the system theme.
            // Every palette token resolves per trait collection (DesignSystem).
            // `isPro` travels as a *value*, not just inside the service.
            //
            // `StoreKitPurchaseService` is an `ObservableObject` and this is
            // the only `@StateObject` in the app, so a change re-runs *this*
            // body — but every view below took the service as a plain `let`,
            // so SwiftUI was handed an identical view value each time and had
            // no registered dependency to re-render on. Buying Pro on the Scan
            // tab therefore left Settings painting "Free Plan · Upgrade" for a
            // paying subscriber, and a lapse noticed by `refreshEntitlements`
            // left it painting "Pro · Active". Passing the flag down makes the
            // view values differ, which is what SwiftUI actually compares.
            RootView(purchaseService: purchaseService,
                     isPro: purchaseService.isSubscribed)
                .onOpenURL(perform: handleWidgetURL)
                .task {
                    // A no-op except on the first launch after the pricing
                    // rules change — see `PricingRules`.
                    ScanRepository(context: sharedModelContainer.mainContext)
                        .applyPricingRulesIfNeeded()
                    seedWidgetData()
                }
                .task { drainPendingWidgetAction() }
                .task { drainSharedImage() }
                .task { await WidgetInstallReport.sendIfDue() }
                .onChange(of: scenePhase) { _, phase in
                    // Also on resume: a Control Centre press while the app is
                    // already running never triggers `.task`, and the App
                    // Intent that wrote the request cannot reach a view.
                    guard phase == .active else { return }
                    drainPendingWidgetAction()
                    drainSharedImage()
                    // "Once a day" has to include the days a resident app is
                    // only ever resumed, never launched.
                    Task { await WidgetInstallReport.sendIfDue() }
                }
                .onChange(of: hasCompletedOnboarding) { _, done in
                    // The press that arrived mid-onboarding, once there is
                    // somebody to serve it. One turn later on purpose: this
                    // fires as the flag flips, before SwiftUI has built the
                    // `MainTabView` branch and its subscriber exists, so
                    // draining synchronously here would post into the void for
                    // the second time. The hop is best-effort — if it is still
                    // early the request simply ages out of its five-minute
                    // window, which is the honest outcome and not a camera
                    // opening by itself later.
                    guard done else { return }
                    Task { @MainActor in
                        drainPendingWidgetAction()
                        drainSharedImage()
                    }
                }
                .onChange(of: purchaseService.isSubscribed) { _, isPro in
                    // A purchase, a restore, or a lapse moves every Pro-gated
                    // widget. Nothing else writes the blob until the next scan,
                    // so without this a new subscriber's "Profit this month"
                    // widget keeps showing the upsell for as long as they don't
                    // scan — and an expired one keeps showing a paid figure.
                    // Passed explicitly rather than left to the persisted cache
                    // so the write cannot race the store.
                    seedWidgetData(isPro: isPro)
                }
                .onReceive(NotificationCenter.default.publisher(for: .snapFreeScansChanged)) { _ in
                    seedWidgetData()
                }
        }
        .modelContainer(sharedModelContainer)
    }

    // ── Widget URL handling ───────────────────────────────────────────────────
    // snapworth://scan    → navigates to the camera tab
    // snapworth://history → navigates to the history tab
    // snapworth://flips   → navigates to the profit ledger
    // Each may carry `?src=<surface>`, naming what was tapped — see
    // `WidgetSource`.

    /// Act on a Control Centre press.
    ///
    /// The Control Widget runs an App Intent rather than opening a URL, and
    /// that intent races the app's launch — on a cold start nothing is
    /// listening for the navigation notification yet. The intent therefore
    /// leaves its request in the App Group and this drains it once the scene
    /// exists. `takePendingAction` clears as it reads, so a single press opens
    /// the camera once rather than on every subsequent foreground.
    private func drainPendingWidgetAction() {
        // Do not consume a request there is nobody to serve. `RootView` sits in
        // *both* branches of its own `Group`, so this runs while
        // `OnboardingView` is on screen — and the only subscriber to
        // `.snapWidgetOpenScan` lives on `MainTabView`, which is not in the
        // hierarchy then. `takePendingAction` clears as it reads, so the post
        // went to zero observers and the request was destroyed. A fresh install
        // is exactly when someone adds the Control Centre button and presses it.
        guard hasCompletedOnboarding else { return }
        switch WidgetBridge.takePendingAction() {
        case .scan:
            NotificationCenter.default.post(name: .snapWidgetOpenScan, object: nil)
        case nil:
            break
        }
    }

    /// Value a photo shared from another app (#410), waiting in the App Group.
    ///
    /// On the scene's first `.task`, on every edge to `.active` (the share
    /// extension's notification, or the user opening the app themselves) and
    /// when onboarding finishes. Not before then: nothing is listening, and
    /// `take` empties the inbox.
    ///
    /// The scan route goes first, so the Scan tab is selected and whatever was
    /// presented over the camera is cleared, then the photo. A turn later, as
    /// the onboarding hop above does, so a cold launch has its `ScanView`.
    ///
    /// A visual intelligence result tapped on the way in (#412) is drained the
    /// same way; see `ValueVisualLookupIntent`. Both are taken, so neither
    /// lingers to open by itself later, and the tap wins: it is what brought
    /// the user in.
    private func drainSharedImage() {
        guard hasCompletedOnboarding else { return }
        let visual = VisualLookupInbox.takeReady().flatMap(UIImage.init(data:))
        let shared = SharedImageInbox.take().flatMap(UIImage.init(data:))
        if let visual {
            Task { @MainActor in Self.scanSharedImage(visual, origin: .visualIntelligence) }
        } else if let shared {
            Task { @MainActor in Self.scanSharedImage(shared, origin: .share) }
        }
    }

    /// The scan route, so the Scan tab is selected and whatever was presented
    /// over the camera is cleared, then the picture for `ScanView` to value.
    @MainActor
    static func scanSharedImage(_ image: UIImage, origin: SharedImageOrigin,
                                center: NotificationCenter = .default) {
        Analytics.shared.track(.widgetOpened(source: origin.source.rawValue))
        LaunchAnnouncement.routeArrivedThisForeground = true
        center.post(name: .snapWidgetOpenScan, object: nil)
        center.post(name: .snapScanSharedImage, object: image,
                    userInfo: [SharedImageOrigin.userInfoKey: origin])
    }

    private func handleWidgetURL(_ url: URL) {
        guard let name = Self.route(url, onboarded: hasCompletedOnboarding) else { return }
        Self.open(name)
    }

    /// Post a deep link that arrived from outside the app — a widget URL or a
    /// tapped notification.
    ///
    /// Every route but the scan one is preceded by `.snapDismissForRoute`.
    /// `MainTabView` answers a route by changing the selected tab and nothing
    /// else, and a sheet or cover presented over the tab bar stays in front
    /// of the new tab: the user tapped "trial ends tomorrow" or the Profit
    /// widget and the app came forward still showing a scan result, with
    /// Settings or My Flips selected out of sight underneath. The scan route
    /// is left out because `ScanView` and `HaulView` already clear their own
    /// presentations for it, and keep the Haul cover, which is a camera.
    ///
    /// In-app navigation posts its route directly; it has nothing to dismiss.
    static func open(_ name: Notification.Name, center: NotificationCenter = .default) {
        LaunchAnnouncement.routeArrivedThisForeground = true
        if name != .snapWidgetOpenScan {
            center.post(name: .snapDismissForRoute, object: nil)
        }
        center.post(name: name, object: nil)
    }

    /// Where a `snapworth://` URL goes, and what has to happen on the way.
    ///
    /// Static, with the side effects here rather than in the handler, so a test
    /// can drive it without an `App`.
    static func route(_ url: URL, onboarded: Bool) -> Notification.Name? {
        guard url.scheme == "snapworth" else { return nil }
        let name: Notification.Name
        switch url.host {
        case "scan":
            // The Control Centre intent both leaves an App Group request and
            // opens this URL, and says whichever arrives first consumes the
            // request. This side never did: it posted and left the request
            // lying there for its five-minute life, so the next inactive-to-
            // active edge — locking and unlocking, pulling down Notification
            // Centre, the StoreKit sheet closing — drained it and reset the
            // Scan tab, closing a result sheet, a Thrift Flip with its typed
            // prices, or the paywall mid-purchase.
            //
            // Not before onboarding: the drain holds the request back then,
            // because nothing is listening yet, and taking it here would
            // destroy it for the same reason.
            if onboarded { _ = WidgetBridge.takePendingAction() }
            name = .snapWidgetOpenScan
        case "history":
            name = .snapWidgetOpenHistory
        case "guess":
            name = .snapOpenDailyGuess
        case "flips":
            // Reuses the name the notification deep links already post, rather
            // than adding a second route to the same screen.
            name = .snapOpenFlips
        // The three below exist for the App Store: the deep link a custom
        // product page or an in-app event sends someone to when they tap Open
        // (`marketing/STORE-DEEP-LINKS.md`). Haul and Rack reuse the trial
        // tip's routes, which already open the feature or its paywall.
        case "haul":
            name = .snapOpenHaul
        case "rack":
            name = .snapOpenRack
        case "pro":
            name = .snapOpenPaywall
        default:
            return nil
        }
        if let source = WidgetSource(url: url) {
            Analytics.shared.track(.widgetOpened(source: source.rawValue))
        } else if let campaign = StoreCampaign(url: url) {
            Analytics.shared.track(.storeLinkOpened(route: url.host ?? "", campaign: campaign))
        }
        return name
    }

    /// Seed widget data on every launch so the widget is never stale after reinstall.
    ///
    /// `isPro` is nil on the launch path — `writeHaul` reads the persisted
    /// entitlement — and explicit when an entitlement change is what triggered
    /// the write.
    private func seedWidgetData(isPro: Bool? = nil) {
        // A fallback launch has nothing to seed *from*, and the guard below
        // cannot tell: the fetch does not throw, it succeeds and returns `[]`.
        // `writeHaul` refuses the write in that case — see its own comment;
        // the rule lives there because this is not the only caller that would
        // otherwise publish a fallback session's empty library to the widget.
        let ctx = sharedModelContainer.mainContext
        guard let results = try? ctx.fetch(FetchDescriptor<ScanResult>()) else { return }
        WidgetDataStore.writeHaul(results: results, isPro: isPro)
        // The guess streak lives outside SwiftData; seeded here so a widget
        // added before this build's first guess still shows it.
        WidgetDataStore.writeGuess(DailyGuessRecord.load())
        // The run too, for the launch the Activity itself asked for: a stale
        // one says "open SnapWorth to refresh", and a cold launch from it
        // reaches here, not `ScanView`'s foreground handler. A no-op without
        // a live run, and on a fallback launch — `update` refuses that itself,
        // for the reason `writeHaul` gives: its empty library would zero a
        // real run.
        Task { await ThriftRunController.update(results: results) }
    }
}

// ── Widget sources ────────────────────────────────────────────────────────────

/// The `src` a widget, Live Activity or control puts on its `snapworth://` URL.
///
/// Nothing recorded a widget opening the app, so whether the 1.4.0 widgets
/// were used at all was unknowable. A closed set rather than whatever the
/// query says: any app or web page can open this scheme, and an arbitrary
/// string has no business reaching the analytics payload. The widget files
/// spell these out by hand — the extension cannot import this type — and
/// `WidgetSourceTests` holds the two sides to each other.
enum WidgetSource: String, CaseIterable {
    case quickScan     = "quick_scan"
    case haul
    case haulScan      = "haul_scan"
    case lockHaul      = "lock_haul"
    case recentFinds   = "recent_finds"
    case scansLeft     = "scans_left"
    case monthProfit   = "month_profit"
    case dailyGuess    = "daily_guess"
    case liveActivity  = "live_activity"
    case dynamicIsland = "dynamic_island"
    case control
    /// Siri, Spotlight or the Shortcuts app (`ValueItemIntent`, #412). Not a
    /// widget, but the same "came in from outside" question.
    case siri
    /// A photo shared to SnapWorth from another app (#410). Also app-only.
    case share
    /// A "Value this with SnapWorth" result in iOS 26's visual intelligence
    /// (#412). Also app-only.
    case visualIntelligence = "visual_intelligence"

    init?(url: URL) {
        guard let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "src" })?.value
        else { return nil }
        self.init(rawValue: raw)
    }
}

/// The App Store page or in-app event a `snapworth://` link came from, named
/// by its `src`: `cpp_<name>` for a custom product page, `event_<name>` for an
/// in-app event (`marketing/STORE-DEEP-LINKS.md`).
///
/// Unlike `WidgetSource` the names are open, because a new product page or
/// event should not need an app update to be counted. Any app or page can
/// open this scheme, so the name is held to a short lowercase slug, and
/// anything else is not counted at all rather than trimmed into one.
struct StoreCampaign: Equatable {
    enum Kind: String { case productPage = "cpp", event }

    let kind: Kind
    let name: String

    static let maxNameLength = 24

    init?(src: String) {
        guard let underscore = src.firstIndex(of: "_"),
              let kind = Kind(rawValue: String(src[..<underscore])) else { return nil }
        let name = String(src[src.index(after: underscore)...])
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-")
        guard !name.isEmpty, name.count <= Self.maxNameLength,
              name.allSatisfy(allowed.contains) else { return nil }
        self.kind = kind
        self.name = name
    }

    init?(url: URL) {
        guard let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "src" })?.value
        else { return nil }
        self.init(src: raw)
    }
}

/// Where a picture posted with `.snapScanSharedImage` came from. Visual
/// intelligence is Pro, so `ScanView` asks.
enum SharedImageOrigin {
    case share
    case visualIntelligence

    static let userInfoKey = "origin"

    var source: WidgetSource {
        switch self {
        case .share: return .share
        case .visualIntelligence: return .visualIntelligence
        }
    }
}

// ── Notification names for widget deep links ──────────────────────────────────

extension Notification.Name {
    static let snapWidgetOpenScan    = Notification.Name("snapWidgetOpenScan")
    static let snapWidgetOpenHistory = Notification.Name("snapWidgetOpenHistory")
    /// The Daily guess widget: the Scan tab, with the game open over it.
    static let snapOpenDailyGuess    = Notification.Name("snapOpenDailyGuess")
    /// `snapworth://pro`: the Scan tab with the paywall over it, for a
    /// custom product page or in-app event about Pro. Nothing for a subscriber.
    static let snapOpenPaywall       = Notification.Name("snapOpenPaywall")
    /// A photo shared from another app or tapped in visual intelligence, as
    /// the notification's `object` (`UIImage`), with its `SharedImageOrigin`
    /// in `userInfo`, for `ScanView` to value. See `scanSharedImage`.
    static let snapScanSharedImage   = Notification.Name("snapScanSharedImage")
    /// Posted just before a deep link to another tab, so whatever is presented
    /// over the tab bar gets out of the way. See `SnapWorthApp.open(_:center:)`.
    static let snapDismissForRoute   = Notification.Name("snapDismissForRoute")
    /// Posted on the main actor when a token mint moved the free-scan count,
    /// so the widget blob is rewritten. See `AttestationService.post`.
    static let snapFreeScansChanged  = Notification.Name("snapFreeScansChanged")
}

// ── Root navigator ────────────────────────────────────────────────────────────

struct RootView: View {
    let purchaseService: any PurchaseService
    /// See the call site in `SnapWorthApp.body` for why this is threaded
    /// separately from the service that owns it.
    let isPro: Bool
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage(ScanView.opensTypeItKey) private var opensTypeItAfterOnboarding = false
    @AppStorage(AIConsent.defaultsName) private var aiConsentGiven = false

    var body: some View {
        Group {
            if !hasCompletedOnboarding {
                // Value-first: no paywall here. It surfaces once the user has
                // seen their first scan result (handled in ScanView).
                OnboardingView(
                    // Its last page is the AI consent, and both ways out are
                    // buttons that agree to it. The consent is stored first,
                    // so the standalone screen below never flashes up between.
                    onFinish: {
                        aiConsentGiven = true
                        hasCompletedOnboarding = true
                    },
                    onTypeIt: {
                        // Read once by `ScanView` when it first appears.
                        opensTypeItAfterOnboarding = true
                        aiConsentGiven = true
                        hasCompletedOnboarding = true
                    }
                )
                .transition(.opacity)
            } else if !aiConsentGiven {
                // Someone who finished onboarding before it asked (1.8.0).
                // Before the app, so no way in reaches the AI first
                // (`AIConsent`).
                AIConsentView(onAgree: { aiConsentGiven = true })
                    .transition(.opacity)
            } else {
                MainTabView(purchaseService: purchaseService, isPro: isPro)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: hasCompletedOnboarding)
        .animation(.easeInOut(duration: 0.35), value: aiConsentGiven)
        // Here rather than on `MainTabView`: this runs under onboarding too, so
        // a new user's token is ready by their first scan.
        .task { await AttestationService.prewarm() }
    }
}
