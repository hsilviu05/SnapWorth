import StoreKit
import UIKit

/// Asks for an App Store rating after a few *successful* scans — a positive
/// moment when the user has just seen the app's value. More ratings lift both
/// search ranking and conversion, so this is a deliberate growth lever.
///
/// We only *request*; iOS throttles the actual prompt (≈3×/year) and decides
/// whether to show it. On top of that we self-limit to one request per
/// `minimumGap` so we never nag. Fully no-op safe if there's no active scene.
///
/// The request is made from the result sheet once the price is on screen, not
/// from the scan. It used to fire 1.2 seconds after the result opened — which,
/// since the guess-first cover became the default, is while the price is still
/// covered: the user was asked to rate the app before seeing the number they
/// scanned for. And "once per version" re-armed it on every update, four times
/// in eleven days in September, so the three prompts iOS allows a year went on
/// the one moment with nothing to show for it.
@MainActor
enum ReviewPrompt {
    private static let scanCountKey = "snapworth_successful_scans"
    /// Written by builds that limited to once per version. Read only to seed
    /// `lastRequestKey` on upgrade; see `requestIfDue`.
    private static let promptedVersionKey = "snapworth_review_prompted_version"
    private static let lastRequestKey = "snapworth_review_last_requested"

    /// Ask from the first successful scan. The confidence and reveal gates
    /// already make it a moment of value; the count only has to reach users.
    ///
    /// It was 3. The free tier is one scan a day (`FREE_SCANS_PER_DAY`), so a
    /// free user's third scan is on their third day of use at the earliest,
    /// and day-7 retention was about 2% in October 2026: almost nobody was
    /// ever asked, and the store page sat on two ratings.
    nonisolated private static var promptAtScan: Int { 1 }

    /// The shortest time between two requests. iOS shows at most three prompts
    /// a year and drops the rest silently, so asking more often than this only
    /// spends the budget on moments that were not chosen.
    nonisolated static var minimumGap: TimeInterval { 60 * 86_400 }

    /// Call after every successful scan. Only counts it: the request waits for
    /// the price to be on screen.
    static func recordSuccessfulScan(defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: scanCountKey) + 1, forKey: scanCountKey)
    }

    /// Only an estimate the app stands behind is a moment of value. A Low
    /// read is the app saying it is unsure — no time to ask for five stars.
    nonisolated static func isWorthAskingAbout(confidence: String) -> Bool {
        switch confidence.lowercased() {
        case "high", "medium": return true
        default:               return false
        }
    }

    /// The decision, apart from UserDefaults and the scene. Pure, for the tests.
    ///
    /// A clock that moved backwards makes the gap meaningless rather than
    /// small, so it counts as not yet due.
    nonisolated static func isDue(scanCount: Int, lastRequest: Date?, now: Date) -> Bool {
        guard scanCount >= promptAtScan else { return false }
        guard let lastRequest else { return true }
        return now.timeIntervalSince(lastRequest) >= minimumGap
    }

    /// The last request to measure the gap from. Pure, for the tests.
    ///
    /// A build that limited to once per version left only the version it
    /// asked in, not when. That ask is treated as happening at `now` — the
    /// first moment worth asking at on this build, which is the only place
    /// this is reached — rather than as long ago: the likeliest case is an
    /// ask during the run of updates just gone. So anyone an earlier build
    /// ever prompted waits the full gap from their first confident, revealed
    /// estimate after updating, not from the update itself.
    nonisolated static func effectiveLastRequest(stored: Date?, promptedVersion: String?,
                                                 now: Date) -> Date? {
        if let stored { return stored }
        return promptedVersion == nil ? nil : now
    }

    /// Which moment of value asked. Sent with `review_prompt_requested`, so
    /// each moment's effect on ratings can be read apart from the others.
    enum Moment: String {
        /// A fresh estimate, revealed, that the app is confident in.
        case estimate
        /// A haul's summary with at least one confident estimate.
        case haul
        /// A flip saved as sold at a profit (#413).
        case soldAtProfit = "sold_at_profit"
        /// Pro started (trial, purchase or restore) from the result on screen,
        /// once the paywall has closed over it (1.12.1).
        case subscribed
    }

    /// Whether a request made now would get past the app's own limits: the
    /// scan count, the gap and the pop-up pacing. iOS can still decline.
    /// Read-only, so a card that would share the screen with the rating sheet
    /// can step aside for it (`ResultView`'s "Where did you hear…").
    static func wouldRequest(defaults: UserDefaults = .standard, now: Date = Date()) -> Bool {
        let lastRequest = effectiveLastRequest(
            stored: defaults.object(forKey: lastRequestKey) as? Date,
            promptedVersion: defaults.string(forKey: promptedVersionKey), now: now)
        return isDue(scanCount: defaults.integer(forKey: scanCountKey),
                     lastRequest: lastRequest, now: now)
            && AskPacing.allows(.review)
    }

    /// Request a review if one is due. Call at a moment of value, with the
    /// payoff already on screen: a fresh estimate, revealed, that the app is
    /// confident in (`ResultView`); a haul's summary; or a sale at a profit.
    ///
    /// The sale asks only once the typing is over (`ResultView.asksForSaleReview`):
    /// marking a flip sold opens the sold-price and fees fields, and a system
    /// prompt there would interrupt the user in the middle of typing the one
    /// number the ledger needs.
    static func requestIfDue(_ moment: Moment, defaults: UserDefaults = .standard,
                             now: Date = Date()) {
        let stored = defaults.object(forKey: lastRequestKey) as? Date
        let lastRequest = effectiveLastRequest(
            stored: stored, promptedVersion: defaults.string(forKey: promptedVersionKey), now: now)
        if stored == nil, let lastRequest { defaults.set(lastRequest, forKey: lastRequestKey) }
        guard isDue(scanCount: defaults.integer(forKey: scanCountKey),
                    lastRequest: lastRequest, now: now) else { return }

        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
        else { return }
        // Last, because a yes is spent: not around another pop-up. It stays
        // due, and the next moment of value asks.
        guard AskPacing.claim(.review) else { return }

        AppStore.requestReview(in: scene)
        defaults.set(now, forKey: lastRequestKey)
        Analytics.shared.track(.reviewPromptRequested(moment: moment))
    }
}
