import Foundation

/// What a purchase attempt actually did.
///
/// `purchase` used to return Void, so "StoreKit is waiting for a parent to
/// approve this" and "the subscription is live" were the same answer. The
/// paywall dismissed on both, leaving an Ask to Buy or SCA user with no
/// subscription, no explanation, and the same paywall on their next scan.
enum PurchaseOutcome: Equatable {
    /// Verified, finished, entitlement refreshed.
    case completed
    /// Deferred — Ask to Buy, or a bank's SCA challenge. Nothing is wrong and
    /// nothing is owed yet; `Transaction.updates` finalises it if and when it
    /// is approved, which can be days later.
    case pending
}

/// Display-ready pricing for one subscription option, sourced from StoreKit.
///
/// Every string here comes from `Product`, so it is already in the user's
/// storefront currency with the correct locale formatting. Hardcoding these
/// showed a German user "$39.99" while Apple charged €44,99 — a refund
/// generator and an App Review risk under Guideline 2.3.
/// A StoreKit introductory offer, kept as data rather than as a sentence.
///
/// This used to be a `String?` built in the service, and every caller read
/// "non-nil" as "free trial". StoreKit has three payment modes and two of them
/// charge money, so a paid introductory offer rendered as
///
/// > Try SnapWorth free for $9.99 for 3 months
///
/// — free and priced in one breath, and the half a reader believes is "free".
/// Keeping the mode means the copy can branch on it instead of guessing, and an
/// offer we do not recognise can be dropped rather than described wrongly.
struct IntroOffer: Equatable, Sendable {
    /// StoreKit's `Product.SubscriptionOffer.PaymentMode`, minus the modes we
    /// have no copy for — those become `nil` at the source.
    enum Kind: Equatable, Sendable {
        /// Free for the whole introductory period.
        case freeTrial
        /// One up-front payment covering the whole introductory period.
        case payUpFront
        /// A reduced price charged once per period, for `periodCount` periods.
        case payAsYouGo
    }

    let kind: Kind
    /// Localised price of the offer, already in the user's storefront currency.
    /// Empty for a free trial, which has no price to show.
    let displayPrice: String
    /// Length of one offer period, as a count and a singular unit — 3 + "day".
    let unitCount: Int
    let unit: String
    /// How many of those periods the offer runs for. StoreKit fixes this at 1
    /// for `freeTrial` and `payUpFront`; only `payAsYouGo` repeats.
    let periodCount: Int

    /// Total length of the offer, in `unit`s. Periods are uniform, so the whole
    /// offer is always expressible in the same unit as one period.
    var totalUnits: Int { unitCount * periodCount }

    /// True only for a genuinely free offer. The one thing callers may use to
    /// decide whether the word "free" is allowed on screen.
    var isFree: Bool { kind == .freeTrial }
}

struct PlanPricing: Equatable, Sendable {
    let productID: String
    /// Localised total price, e.g. "$39.99" / "44,99 €".
    let displayPrice: String
    /// The yearly price as a monthly equivalent, for the yearly plan's value
    /// framing: `price ÷ 12`, rounded *up* to the currency's minor unit and
    /// formatted by the product's own `priceFormatStyle` ("$3.34", "3,34 €",
    /// "¥484"). Nil for every other plan. See
    /// `StoreKitPurchaseService.monthlyEquivalent(ofYearly:format:)`.
    ///
    /// It replaced a per-week figure. A month is the unit the other plan is
    /// sold in, so the two cards can be compared without arithmetic.
    let displayPricePerMonth: String?
    /// Introductory offer, or nil when the product has none — or has one whose
    /// payment mode we have no honest copy for.
    let introductoryOffer: IntroOffer?
    /// Percentage saved against the monthly plan, when comparable.
    let savingsPercent: Int?

    /// Placeholder used only while StoreKit is still loading. Never shows a
    /// currency figure, so it cannot display a wrong price.
    static func loading(_ productID: String) -> PlanPricing {
        PlanPricing(productID: productID, displayPrice: "—",
                    displayPricePerMonth: nil, introductoryOffer: nil,
                    savingsPercent: nil)
    }
}

/// Protocol that all purchase service implementations conform to.
/// The app depends only on this protocol — swap implementations freely.
@MainActor
protocol PurchaseService: AnyObject {
    var isSubscribed: Bool { get }

    /// End date of an active free trial, when known — powers the optional
    /// "trial ends tomorrow" reminder. Nil when not in a trial.
    var trialEndDate: Date? { get }

    /// Localised pricing keyed by product ID. Empty until StoreKit responds.
    var pricing: [String: PlanPricing] { get }

    /// True once we actually have prices.
    ///
    /// It used to mean "a fetch finished, successfully or not", which made a
    /// failed load indistinguishable from a completed one: the redaction
    /// lifted onto price cards reading "—" and stayed there. Failure is now
    /// `pricingFailed`, and the two together give the paywall three states
    /// rather than two.
    var isPricingLoaded: Bool { get }

    /// A product fetch did not come back with every plan we sell. The paywall
    /// shows this rather than an inert CTA over em-dashes.
    ///
    /// A *partial* fetch counts. It used to look identical to a complete one,
    /// and when the missing product was the yearly plan — the default
    /// selection — the paywall sat on "Loading plans…" behind a disabled CTA
    /// with the retry gated off, because the retry keyed on this flag.
    var pricingFailed: Bool { get }

    /// Retry a failed product fetch — surfaced behind the paywall's error state.
    func reloadProducts() async

    /// Initiates a purchase for the given product ID.
    /// Throws if the purchase fails or is cancelled.
    ///
    /// `trigger` is the paywall the purchase was started from, for the
    /// purchase events only: the outcome and the failure reason are known
    /// here, and the surface is known only to the paywall.
    func purchase(productID: String, trigger: PaywallTrigger) async throws -> PurchaseOutcome

    /// Restores previously-completed purchases.
    func restorePurchases() async throws

    /// Re-reads `Transaction.currentEntitlements`.
    ///
    /// `Transaction.updates` delivers renewals and revocations while the app is
    /// resident, but a subscription that simply *expires* produces no update —
    /// so a session that stayed open across the expiry date kept showing Pro
    /// chrome. The server still enforces (402), so this was stale UI rather
    /// than a leak, but it is the paywall the user never saw.
    func refreshEntitlements() async

    /// Re-reads StoreKit and, if it still shows a subscription, sends it to
    /// the server and waits for the server's answer.
    ///
    /// The routine sync is detached and fire-and-forget — right for a
    /// purchase, which must not wait on it, and wrong for the one moment the
    /// answer matters: a subscriber whose request has just been refused 402.
    func resyncEntitlement() async -> EntitlementResync

    /// Every verified, unrefunded Pro payment this Apple Account made, oldest
    /// first, for "Since you went Pro" (`ProPayback`). Family-shared access is
    /// left out: someone else paid for it.
    func proPayments() async -> [ProPayment]
}

/// What re-sending the subscription to the server established.
enum EntitlementResync: Equatable {
    /// The server now records this subscriber as Pro.
    case confirmed
    /// StoreKit shows no active subscription either, so a 402 was right.
    case notSubscribed
    /// StoreKit shows a subscription and the server could not be brought to
    /// honour it. `reason` is a fixed analytics bucket, never an error string.
    case failed(reason: String)
    /// The server could not be asked: offline, timed out, rate-limited, or
    /// down. That says nothing about the subscription, so a screen that asked
    /// on its own initiative shows `error` rather than "we couldn't confirm
    /// your subscription". `reason` is the same bucket `failed` carries.
    case unreachable(reason: String, error: AppError)
}

extension PurchaseService {
    /// Default so implementations without trial tracking (e.g. mocks) are
    /// unaffected.
    var trialEndDate: Date? { nil }

    /// Defaults keep existing conformances source-compatible.
    var pricing: [String: PlanPricing] { [:] }
    var isPricingLoaded: Bool { true }
    var pricingFailed: Bool { false }
    func reloadProducts() async {}
    func refreshEntitlements() async {}
    func proPayments() async -> [ProPayment] { [] }

    /// Stubs have no server to tell, so a subscribed one cannot confirm.
    func resyncEntitlement() async -> EntitlementResync {
        isSubscribed ? .failed(reason: "unsupported") : .notSubscribed
    }

    /// Runs a request the server may refuse with 402, and does not take that
    /// refusal at face value from someone StoreKit calls a subscriber.
    ///
    /// Every 402 used to open the paywall without asking. The server's idea of
    /// the tier comes from a sync that is fire-and-forget and logs its
    /// failures where nobody reads them, so a failed attestation, a sync lost
    /// offline or a purchase-then-tap race put "Subscribe Yearly" in front of
    /// a paying user — where a tap could start a crossgrade — and the operator
    /// saw none of it.
    ///
    /// Now a subscriber's 402 re-sends the subscription and retries once.
    /// StoreKit no longer showing one means the paywall was right, and the
    /// original error goes through to it. Anything else — a sync that fails, or
    /// a server that still refuses after it — is `subscriptionUnconfirmed`,
    /// which the screens show as its own state with Restore and support rather
    /// than as a price, and which is counted.
    func confirmingSubscription<T>(_ request: () async throws -> T) async throws -> T {
        do {
            return try await request()
        } catch {
            guard isSubscribed, AppError.from(error).isPaywall else { throw error }
            switch await resyncEntitlement() {
            case .notSubscribed:
                throw error
            // Unreachable too: the 402 has just shown the network works, and
            // whatever stopped the re-send, the paywall is still wrong.
            case .failed(let reason), .unreachable(let reason, _):
                Analytics.shared.track(.entitlementSyncFailed(reason: reason))
                throw AppError.subscriptionUnconfirmed
            case .confirmed:
                do {
                    return try await request()
                } catch let retryError where AppError.from(retryError).isPaywall {
                    Analytics.shared.track(.entitlementSyncFailed(reason: "still_refused"))
                    throw AppError.subscriptionUnconfirmed
                }
            }
        }
    }
}

enum PurchaseError: LocalizedError {
    case cancelled
    case failed(String)
    case notConfigured

    var errorDescription: String? {
        switch self {
        case .cancelled:        return String(localized: "Purchase was cancelled.")
        case .failed(let msg):  return String(localized: "Purchase failed: \(msg)")
        case .notConfigured:    return String(localized: "In-app purchases are not configured yet.")
        }
    }
}
