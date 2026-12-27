import Foundation

/// Keeps the pop-ups nobody asked for apart (1.12.1).
///
/// Each one had its own rule for when it was due and none knew about the
/// others, so one visit could open What's New, prime for notifications as the
/// first result closed and put Apple's rating sheet over the next one.
///
/// Two rules, over a visit:
/// - A launch pop-up (What's New, the Free vs Pro table, the icon alert) is
///   the only one. The rest stay due and wait for the next visit.
/// - The others (the reminder alert, the rating request, the paywall after
///   the first result) never come twice around the same result: a new item
///   has to be valued in between.
///
/// Not a flat one per visit. Most people's first visit is their only one, and
/// it is where nearly all ratings and notification opt-ins can come from.
///
/// Cards inside a page (the first result's Pro offer, "Where did you hear
/// about SnapWorth?", the feature vote) cover nothing and are not counted;
/// `ResultView` decides when the rating request may join one.
struct AskPacing: Equatable {
    enum Ask {
        /// What's New, the Free vs Pro table or the icon alert.
        case launch
        /// "Want a reminder…?", as a result closes.
        case notifications
        /// Apple's rating sheet.
        case review
        /// The paywall after the first result (`AfterFirstResultPaywall`),
        /// as that result closes. Claimed before the notification prompt on
        /// the same close, which then waits for the next result.
        case paywall
    }

    /// Away for this long, and coming back is a new visit.
    static let visitGap: TimeInterval = 30 * 60

    private var launchShown = false
    /// How many items had been valued when the last pop-up was shown.
    private var lastAskAtScan: Int?
    private var leftAt: Date?

    /// Whether `ask` may be shown now, and if so records that it was. Call it
    /// last, once everything else about the ask is settled: a yes is spent.
    mutating func claim(_ ask: Ask, scans: Int) -> Bool {
        guard allows(ask, scans: scans) else { return false }
        switch ask {
        case .launch:                 launchShown = true
        case .notifications, .review, .paywall: lastAskAtScan = scans
        }
        return true
    }

    /// Whether `claim` would say yes, without spending it.
    func allows(_ ask: Ask, scans: Int) -> Bool {
        guard !launchShown else { return false }
        switch ask {
        case .launch:                 return lastAskAtScan == nil
        case .notifications, .review, .paywall: return lastAskAtScan != scans
        }
    }

    mutating func appLeft(now: Date = Date()) { leftAt = now }

    mutating func appReturned(now: Date = Date()) {
        guard let leftAt else { return }
        self.leftAt = nil
        if now.timeIntervalSince(leftAt) >= Self.visitGap {
            self = AskPacing()
        }
    }

    /// The one the app uses.
    @MainActor static var current = AskPacing()

    @MainActor static func claim(_ ask: Ask) -> Bool {
        current.claim(ask, scans: ScanTally.completedCount())
    }

    @MainActor static func allows(_ ask: Ask) -> Bool {
        current.allows(ask, scans: ScanTally.completedCount())
    }
}
