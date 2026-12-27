import SwiftUI
import SwiftData

extension Notification.Name {
    static let snapSwitchToScan = Notification.Name("snapSwitchToScan")
}

struct MainTabView: View {
    let purchaseService: any PurchaseService
    /// Threaded from `SnapWorthApp` so an entitlement change actually makes
    /// this view value differ — see the comment at that call site.
    ///
    /// Load-bearing for more than the one view it is handed to: the other three
    /// tabs read `purchaseService.isSubscribed` directly, which registers no
    /// dependency, and they re-render only because a change to this property
    /// re-runs *this* body and rebuilds them. Removing it because "only
    /// Settings uses it" would put the stale-Pro-chrome bug back on all four.
    let isPro: Bool
    @State private var selectedTab = Config.startTab
    /// A week earned from a referral (#97) that this device has not been told
    /// about yet. Shown once per code; the code stays under Invite a friend.
    @State private var earnedReward: ReferralStatus.Reward?
    /// The one-time "choose your app icon" alert (`AppIconAnnouncement`).
    @State private var showIconAnnouncement = false
    @State private var showIconPicker = false
    /// What's New or the Free vs Pro table, opened by itself at most once a
    /// launch (`LaunchAnnouncement`).
    @State private var announcement: LaunchAnnouncement?
    @State private var hasAnnouncedThisLaunch = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext

    /// Only *listed* items, filtered in the fetch rather than in Swift.
    ///
    /// This previously fetched every `ScanResult` the user had ever created —
    /// on the root view that hosts all four tabs — purely to compute a badge.
    /// Two costs: every scan mutation invalidated the whole `TabView` body, and
    /// a power user with thousands of records faulted them all in on each pass.
    ///
    /// The predicate must reference `statusRaw` (the stored property), not
    /// `status` (a computed accessor) — SwiftData predicates cannot call
    /// computed properties and would silently fail to compile the fetch.
    @Query(filter: #Predicate<ScanResult> { $0.statusRaw == "listed" })
    private var listedItems: [ScanResult]

    /// Fallback surface for the ledger reminder: how many listed items are due
    /// for an update (listed ≥14 days ago, still unsold). Works regardless of
    /// notification permission.
    private var ledgerNeedsUpdateCount: Int {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -14, to: Date()) else { return 0 }
        return listedItems.reduce(into: 0) { count, item in
            if (item.listedDate ?? item.timestamp) <= cutoff { count += 1 }
        }
    }

    /// The `Tab` API from iOS 18. On iOS 26 the tab bar also shrinks on
    /// scroll, so the My Finds grid gets the room, and carries a search tab
    /// (`FindsSearchView`). iOS 17 keeps `tabItem`.
    @ViewBuilder
    private var tabs: some View {
        if #available(iOS 26, *) {
            TabView(selection: $selectedTab) {
                Tab("Scan", systemImage: selectedTab == 0 ? "camera.fill" : "camera", value: 0) {
                    ScanView(purchaseService: purchaseService)
                }
                Tab("My Finds", systemImage: selectedTab == 1 ? "bag.fill" : "bag", value: 1) {
                    HistoryView(purchaseService: purchaseService)
                }
                Tab("My Flips", systemImage: "chart.line.uptrend.xyaxis", value: 2) {
                    FlipsView(purchaseService: purchaseService)
                }
                .badge(ledgerBadge)
                Tab("Settings", systemImage: selectedTab == 3 ? "gearshape.fill" : "gearshape", value: 3) {
                    SettingsView(purchaseService: purchaseService, isPro: isPro)
                }
                Tab(value: 4, role: .search) {
                    FindsSearchView(purchaseService: purchaseService)
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
        } else if #available(iOS 18, *) {
            TabView(selection: $selectedTab) {
                Tab("Scan", systemImage: selectedTab == 0 ? "camera.fill" : "camera", value: 0) {
                    ScanView(purchaseService: purchaseService)
                }
                Tab("My Finds", systemImage: selectedTab == 1 ? "bag.fill" : "bag", value: 1) {
                    HistoryView(purchaseService: purchaseService)
                }
                Tab("My Flips", systemImage: "chart.line.uptrend.xyaxis", value: 2) {
                    FlipsView(purchaseService: purchaseService)
                }
                .badge(ledgerBadge)
                Tab("Settings", systemImage: selectedTab == 3 ? "gearshape.fill" : "gearshape", value: 3) {
                    SettingsView(purchaseService: purchaseService, isPro: isPro)
                }
            }
        } else {
            TabView(selection: $selectedTab) {
                ScanView(purchaseService: purchaseService)
                    .tabItem {
                        Label("Scan", systemImage: selectedTab == 0 ? "camera.fill" : "camera")
                    }
                    .tag(0)

                HistoryView(purchaseService: purchaseService)
                    .tabItem {
                        Label("My Finds", systemImage: selectedTab == 1 ? "bag.fill" : "bag")
                    }
                    .tag(1)

                FlipsView(purchaseService: purchaseService)
                    .tabItem {
                        Label("My Flips", systemImage: "chart.line.uptrend.xyaxis")
                    }
                    .badge(ledgerBadge)
                    .tag(2)

                SettingsView(purchaseService: purchaseService, isPro: isPro)
                    .tabItem {
                        Label("Settings", systemImage: selectedTab == 3 ? "gearshape.fill" : "gearshape")
                    }
                    .tag(3)
            }
        }
    }

    private var ledgerBadge: Text? {
        ledgerNeedsUpdateCount > 0 ? Text("\(ledgerNeedsUpdateCount)") : nil
    }

    /// The tabs and the deep links that select one. Split from `body`, whose
    /// single modifier chain had grown past what the type checker finishes
    /// in reasonable time.
    private var routedTabs: some View {
        tabs
        .tint(Color.snapTerracotta)
        .onReceive(NotificationCenter.default.publisher(for: .snapSwitchToScan)) { _ in
            selectedTab = 0
        }
        // Widget deep links
        .onReceive(NotificationCenter.default.publisher(for: .snapWidgetOpenScan)) { _ in
            selectedTab = 0
        }
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenDailyGuess)) { _ in
            selectedTab = 0
        }
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenHaul)) { _ in
            selectedTab = 0
        }
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenRack)) { _ in
            selectedTab = 0
        }
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenPaywall)) { _ in
            selectedTab = 0
        }
        .onReceive(NotificationCenter.default.publisher(for: .snapWidgetOpenHistory)) { _ in
            selectedTab = 1
        }
        // Notification deep links
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenFlips)) { _ in
            selectedTab = 2
        }
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenSettings)) { _ in
            selectedTab = 3
        }
    }

    var body: some View {
        routedTabs
        // Every schedule in NotificationManager is idempotent, so rebuilding
        // them on each foreground is the simplest way to keep the daily
        // free-scan reminder honest: after a scan it moves past the next UTC
        // reset, when the allowance is actually back — east of UTC that can be
        // the same evening, west of it the day after tomorrow — and it
        // disappears the moment the user goes Pro. Previously schedules were
        // only rebuilt when notifications were first granted.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                LaunchAnnouncement.routeArrivedThisForeground = false
                AskPacing.current.appLeft()
            }
            guard phase == .active else { return }
            AskPacing.current.appReturned()
            // A return on a later day is when the Free vs Pro table is due, and
            // a resident app may never be launched again to get there.
            Task { await presentAnnouncementIfDue() }
            Task {
                // An expiry produces no `Transaction.updates` event, so a
                // long-resident session kept painting Pro chrome after the
                // subscription lapsed. Re-read entitlements first: the
                // notification sync below branches on `isSubscribed`.
                await purchaseService.refreshEntitlements()
                await NotificationManager.shared.syncEligible(
                    context: modelContext, purchaseService: purchaseService)
                await checkForEarnedReward()
            }
        }
        .task { await announceOnLaunch() }
        .alert("Choose your app icon", isPresented: $showIconAnnouncement) {
            Button("Choose icon") { showIconPicker = true }
            Button("Keep this one", role: .cancel) {}
        } message: {
            Text("SnapWorth has a new icon. Prefer another? Pick Night, Wow or the classic one, here or any time in Settings.")
        }
        .sheet(isPresented: $showIconPicker) {
            AppIconPickerSheet()
        }
        .modifier(LaunchAnnouncementPresentation(announcement: $announcement,
                                                 purchaseService: purchaseService,
                                                 isPro: isPro))
        .alert("You earned a week of Pro",
               isPresented: Binding(get: { earnedReward != nil }, set: { if !$0 { earnedReward = nil } }),
               presenting: earnedReward) { reward in
            Button("Redeem") {
                Analytics.shared.track(.referralRewardOpened(source: "alert"))
                openURL(reward.redeemURL)
            }
            Button("Later", role: .cancel) {}
        } message: { _ in
            Text(ReferralRewardNotice.alertMessage)
        }
    }

    /// The launch's one thing by itself, if any: What's New or the Free vs
    /// Pro table, else the one-time icon alert.
    private func announceOnLaunch() async {
        // Once per install, after launch has settled, and never on top of
        // the referral alert: two alerts on one view and only one shows.
        try? await Task.sleep(for: .seconds(1.5))
        // One thing by itself per launch. The icon alert is asked second,
        // and not at all when a sheet opened: `shouldShow` records the
        // decision as it answers, so asking would spend it unseen.
        if await presentAnnouncementIfDue(settled: true) { return }
        let hasFinds = ((try? modelContext.fetchCount(FetchDescriptor<ScanResult>())) ?? 0) > 0
        // `shouldShow` records its decision as it answers, so it is asked
        // last, once nothing else could turn a yes down.
        guard !LaunchAnnouncement.isAnythingPresented, earnedReward == nil,
              AppIconAnnouncement.shouldShow(
            hasSavedFinds: hasFinds,
            supportsAlternateIcons: UIApplication.shared.supportsAlternateIcons),
              AskPacing.claim(.launch) else { return }
        showIconAnnouncement = true
    }

    /// Opens What's New or the Free vs Pro table if one is due, and says
    /// whether it did.
    ///
    /// Not over anything: a deep link that brought the user here, a sheet or
    /// alert already up, or the referral alert. Each of those leaves the
    /// announcement due for the next launch or return, rather than spending
    /// it. `settled` is the launch path, which has already waited; a return
    /// waits here for the same reason, so a route posted on the way in lands
    /// first.
    @discardableResult
    private func presentAnnouncementIfDue(settled: Bool = false) async -> Bool {
        if !settled { try? await Task.sleep(for: .seconds(1.5)) }
        guard !hasAnnouncedThisLaunch, announcement == nil, isClearToAnnounce,
              earnedReward == nil, !showIconAnnouncement else { return false }
        // The cached entitlement can trail a renewal or a lapse; the table is
        // never shown to a subscriber.
        await purchaseService.refreshEntitlements()
        let hasFinds = ((try? modelContext.fetchCount(FetchDescriptor<ScanResult>())) ?? 0) > 0
        let next = LaunchAnnouncement.next(
            whatsNew: WhatsNew.pending(currentVersion: WhatsNew.currentVersion),
            comparisonDue: PlanComparison.isDue(isPro: purchaseService.isSubscribed,
                                                hasSavedFinds: hasFinds))
        // Again after the wait: a route may have landed, or the launch and
        // a return may both have got this far.
        guard let next, !hasAnnouncedThisLaunch, announcement == nil,
              isClearToAnnounce, AskPacing.claim(.launch) else { return false }
        switch next {
        case .whatsNew(let release):
            WhatsNew.markSeen(release)
            Analytics.shared.track(.whatsNewShown(version: release.version))
        case .planComparison:
            PlanComparison.markShown()
        }
        hasAnnouncedThisLaunch = true
        announcement = next
        return true
    }

    /// Nothing the user came for or is in the middle of would be covered.
    private var isClearToAnnounce: Bool {
        !LaunchAnnouncement.routeArrivedThisForeground
            && !LaunchAnnouncement.isScanInFlight
            && !LaunchAnnouncement.isAnythingPresented
    }

    /// Announces the newest unannounced referral reward, once. Only the newest,
    /// so three friends at once is one alert, not three; the rest are listed
    /// under Invite a friend.
    private func checkForEarnedReward() async {
        let status = await ReferralAPIClient.shared.status()
        guard status.enabled else { return }
        let fresh = ReferralRewardNotice.unannounced(status.rewards)
        guard let newest = fresh.max(by: { $0.earnedAt < $1.earnedAt }) else { return }
        ReferralRewardNotice.markAnnounced(fresh)
        earnedReward = newest
    }
}

/// The sheet `MainTabView` opens by itself (`LaunchAnnouncement`), in a
/// modifier of its own to keep that view's body within what the type checker
/// finishes.
private struct LaunchAnnouncementPresentation: ViewModifier {
    @Binding var announcement: LaunchAnnouncement?
    let purchaseService: any PurchaseService
    let isPro: Bool

    func body(content: Content) -> some View {
        content
            // A deep link that arrives with the announcement up closes it, as
            // `.snapDismissForRoute` closes every other sheet. The scan route
            // too: this sheet is not one of `ScanView`'s, so nothing else
            // would.
            .onReceive(NotificationCenter.default.publisher(for: .snapDismissForRoute)) { _ in
                announcement = nil
            }
            .onReceive(NotificationCenter.default.publisher(for: .snapWidgetOpenScan)) { _ in
                announcement = nil
            }
            .sheet(item: $announcement) { shown in
                switch shown {
                case .whatsNew(let release):
                    WhatsNewView(release: release, purchaseService: purchaseService, isPro: isPro)
                case .planComparison:
                    PlanComparisonView(purchaseService: purchaseService, source: .launch)
                }
            }
    }
}
