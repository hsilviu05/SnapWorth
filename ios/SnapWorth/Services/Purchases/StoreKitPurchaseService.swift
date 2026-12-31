import CryptoKit
import Foundation
import os.log
import StoreKit

/// Native StoreKit 2 purchase service. Fetches products directly from the App
/// Store by product identifier — no third-party dashboard or offerings config.
@MainActor
final class StoreKitPurchaseService: PurchaseService, ObservableObject {
    @Published private(set) var isSubscribed: Bool
    /// End of the free period the user is in, if any: a free introductory
    /// trial, or — from iOS 17.2, where the transaction says so — a free week
    /// from an offer code, which is what a referral week is (#97). Nil during
    /// a paid offer. See `isFreePeriod`.
    @Published private(set) var trialEndDate: Date?
    /// Whether the free period above is set to renew into a paid one: the
    /// verified renewal info's `willAutoRenew`. Nil outside a free period,
    /// and when StoreKit gave no answer. Stored beside the end date too
    /// (`TrialActivation.noteAutoRenew`), which is what the Scan tab reads.
    @Published private(set) var trialWillAutoRenew: Bool?
    /// Localised pricing straight from StoreKit, keyed by product ID.
    @Published private(set) var pricing: [String: PlanPricing] = [:]
    @Published private(set) var isPricingLoaded = false
    @Published private(set) var pricingFailed = false

    private nonisolated static let cacheKey = "snapworth_is_subscribed"

    /// The last known entitlement, readable without the service.
    ///
    /// `WidgetDataStore.writeHaul` stamps this into the widget blob, and it
    /// runs from a repository write that holds no purchase service — the same
    /// way it reads `FreeScanCounter.remaining` and `ScanStreak.current()`.
    /// `nonisolated` because `UserDefaults` is thread-safe and the widget
    /// write is not always on the main actor.
    nonisolated static var cachedIsSubscribed: Bool {
        UserDefaults.standard.bool(forKey: cacheKey)
    }

    private let productIDs = [Config.monthlyProductID, Config.yearlyProductID]

    private var products: [Product] = []
    private var updatesTask: Task<Void, Never>?
    private var statusUpdatesTask: Task<Void, Never>?

    init() {
        // Restore last known status instantly so subscribed users never see
        // the free-tier UI while the async entitlement check is in flight.
        self.isSubscribed = UserDefaults.standard.bool(forKey: Self.cacheKey)

        // Listen for transactions that happen outside an explicit purchase call
        // (renewals, Ask-to-Buy approvals, purchases made on another device).
        updatesTask = listenForTransactions()
        statusUpdatesTask = listenForStatusChanges()

        Task {
            await loadProducts()
            await refreshSubscriptionStatus(serverSync: .ifStale)
        }
    }

    deinit {
        updatesTask?.cancel()
        statusUpdatesTask?.cancel()
    }

    // MARK: - PurchaseService

    func purchase(productID: String, trigger: PaywallTrigger) async throws -> PurchaseOutcome {
        let product = try await product(for: productID)

        let result: Product.PurchaseResult
        do {
            result = try await product.purchase()
        } catch {
            Analytics.shared.track(.purchaseFailed(productID: productID, reason: "storekit_error",
                                                   trigger: trigger))
            throw PurchaseError.failed(error.localizedDescription)
        }

        switch result {
        case .success(let verification):
            let transaction: Transaction
            do {
                transaction = try checkVerified(verification)
            } catch {
                Analytics.shared.track(.purchaseFailed(productID: productID, reason: "unverified",
                                                       trigger: trigger))
                throw error
            }
            // Analytics only, so not awaited: a slow network must not hold the
            // paywall open. It posts the signed result passed in, so `finish()`
            // overtaking it does not lose the purchase.
            Task { await RevenueCatObserver.record(result, trigger: trigger) }
            await transaction.finish()
            // The one sync that says which paywall sold it (#218).
            await refreshSubscriptionStatus(serverSync: .afterPurchase(trigger))
            // Fires on the confirmed StoreKit transaction — never on the tap.
            Analytics.shared.track(.purchaseCompleted(productID: transaction.productID,
                                                      isFirst: ScanTally.isFirstRun(),
                                                      trigger: trigger))
            return .completed
        case .userCancelled:
            Analytics.shared.track(.purchaseFailed(productID: productID, reason: "cancelled",
                                                   trigger: trigger))
            throw PurchaseError.cancelled
        case .pending:
            // Deferred (e.g. Ask to Buy / SCA). Not a failure — leave state as-is.
            // The transaction listener finalizes it once approved. Reported as
            // its own outcome so the paywall does not dismiss on it.
            return .pending
        @unknown default:
            Analytics.shared.track(.purchaseFailed(productID: productID, reason: "unknown",
                                                   trigger: trigger))
            throw PurchaseError.failed(String(localized: "This purchase could not be completed."))
        }
    }

    /// The restore in flight, so a second tap joins it instead of starting a
    /// second `AppStore.sync()`.
    ///
    /// `sync()` can take seconds and can put a system sign-in sheet on screen.
    /// Nothing in the app disabled the Settings row while it ran, so the
    /// natural response to a slow network — tap it again — ran two overlapping
    /// syncs and potentially two sign-in prompts, with whichever finished last
    /// overwriting the message. Now the second caller awaits the first and both
    /// report the same outcome.
    private var restoreTask: Task<Void, Error>?

    func restorePurchases() async throws {
        if let restoreTask { return try await restoreTask.value }
        let task = Task { @MainActor in try await self.performRestore() }
        restoreTask = task
        defer { restoreTask = nil }
        try await task.value
    }

    private func performRestore() async throws {
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            // Dismissing the App Store sign-in sheet is a decision, not a
            // failure, and it was being reported as one: the raw StoreKit
            // string went straight through `PurchaseError.failed` to
            // `AppError.purchaseFailed`, whose `errorDescription` returns the
            // message verbatim, and the paywall rendered it in red. The
            // purchase path has always distinguished the two (`.userCancelled`
            // → `PurchaseError.cancelled`, whose `AppError` maps to a nil
            // description so nothing is shown); restore simply never did.
            throw PurchaseError.cancelled
        } catch {
            throw PurchaseError.failed(error.localizedDescription)
        }
        await refreshSubscriptionStatus()
        Analytics.shared.track(.restoreCompleted)
        Task { await RevenueCatObserver.sync() }
    }

    // MARK: - Private

    /// Returns the cached `Product`, fetching on demand if the initial load
    /// hasn't finished (or previously failed) so a tap is never a dead end.
    private func product(for productID: String) async throws -> Product {
        if let cached = products.first(where: { $0.id == productID }) {
            return cached
        }
        await loadProducts()
        guard let product = products.first(where: { $0.id == productID }) else {
            throw PurchaseError.failed(String(localized: "This subscription is currently unavailable. Please try again."))
        }
        return product
    }

    func reloadProducts() async {
        await loadProducts()
    }

    /// The product fetch in flight, so overlapping callers share one result.
    ///
    /// `loadProducts` writes `pricingFailed` unconditionally on resume, and two
    /// callers overlap by construction: `init` starts one, and the paywall's
    /// `.task` starts another via `reloadProducts()` whenever pricing has not
    /// arrived — which is exactly the window in which the init fetch is still
    /// running. Last writer won, whichever result was better: a cold launch on
    /// flaky cellular could show correct, purchasable price cards with
    /// "Couldn't load every plan. Try again" above them, and the mirror case —
    /// a late success clearing a real failure while the cards still read "—" —
    /// is worse. Joining the fetch in flight removes the race rather than
    /// ordering it.
    private var loadTask: Task<Void, Never>?

    private func loadProducts() async {
        if let loadTask { return await loadTask.value }
        let task = Task { @MainActor in await self.performLoad() }
        loadTask = task
        defer { loadTask = nil }
        await task.value
    }

    private func performLoad() async {
        // `isPricingLoaded` used to be set unconditionally, so a failed fetch
        // looked exactly like a finished one: the redaction lifted, the price
        // cards read "—" forever, and the CTA sat there inert with nothing
        // said. The flag now means "we have prices", and `pricingFailed`
        // carries the other case so the paywall can offer a retry.
        defer { isPricingLoaded = !products.isEmpty }
        guard let fetched = try? await Product.products(for: productIDs),
              !fetched.isEmpty else {
            pricingFailed = true
            return
        }
        products = fetched
        // Eligibility, asked of StoreKit rather than assumed.
        //
        // `introductoryOffer` describes the offer *configured on the product*
        // in App Store Connect. It says nothing about the customer in front of
        // you, and Apple grants one introductory offer per subscription
        // *group*, once. So anyone who has already taken the 3-day trial —
        // then cancelled, or simply lapsed — was still being shown "Try
        // SnapWorth free for 3 days" and a button reading "Start Free Trial",
        // and Apple's sheet then charged them $39.99 today with no trial.
        //
        // Unknown counts as ineligible. Dropping an offer costs a line of
        // value framing; promising free and billing immediately is a pricing
        // claim made at the exact moment someone decides whether to pay.
        var eligibility: [String: Bool] = [:]
        for product in fetched {
            guard let subscription = product.subscription else {
                eligibility[product.id] = false
                continue
            }
            // Per group, so both plans get the same answer — asked per product
            // because that is where StoreKit hangs it, not because they differ.
            eligibility[product.id] = await subscription.isEligibleForIntroOffer
        }
        pricing = Self.buildPricing(from: fetched, eligibility: eligibility)
        // A *partial* fetch used to land here as an unqualified success. If the
        // missing product was the yearly plan — which the paywall selects by
        // default — the user got "Loading plans…", a disabled CTA, and no
        // retry, because the retry is gated on this flag. Anything short of
        // every plan is a failure now; whatever did arrive is still kept, so
        // the paywall can offer the plan it does have.
        pricingFailed = fetched.count < productIDs.count
    }

    // MARK: - Pricing

    /// Derives display strings from StoreKit rather than hardcoding them.
    ///
    /// `displayPrice` is already localised to the user's storefront currency and
    /// number format. Everything derived (per-month, savings) is computed from
    /// `product.price`, a `Decimal`, so there is no float drift in money math.
    /// `eligibility` maps product ID to whether *this customer* may take the
    /// product's introductory offer. A product missing from the map is treated
    /// as ineligible: the offer is only advertised when StoreKit has said yes.
    static func buildPricing(from products: [Product],
                             eligibility: [String: Bool]) -> [String: PlanPricing] {
        let monthly = products.first { $0.id == Config.monthlyProductID }
        var result: [String: PlanPricing] = [:]

        for product in products {
            let isYearly = product.id == Config.yearlyProductID
            result[product.id] = PlanPricing(
                productID: product.id,
                displayPrice: product.displayPrice,
                displayPricePerMonth: isYearly
                    ? monthlyEquivalent(ofYearly: product.price, format: product.priceFormatStyle)
                    : nil,
                introductoryOffer: introOffer(
                    for: product,
                    isEligible: isOfferEligible(product.id, in: eligibility)),
                savingsPercent: isYearly ? savings(yearly: product, monthly: monthly) : nil
            )
        }
        return result
    }

    /// Whether to advertise a product's introductory offer.
    ///
    /// Fails closed: a product StoreKit gave no answer for is ineligible.
    /// A lookup defaulting the other way would advertise a free trial on every
    /// path where the eligibility check did not run — which is exactly the
    /// state the app was in before it ran at all.
    /// `nonisolated` because it is a dictionary lookup — and because the whole
    /// point of pulling it out was so a test could assert the fail-closed
    /// direction without standing up the service.
    nonisolated static func isOfferEligible(_ productID: String,
                                            in eligibility: [String: Bool]) -> Bool {
        eligibility[productID] ?? false
    }

    /// The yearly price as "about this much a month", in the product's own
    /// currency and format: `price ÷ 12`, rounded **up** to the smallest
    /// amount that currency shows.
    ///
    /// Up, never to nearest, because this figure is a claim about cost made
    /// beside a buy button. $39.99 ÷ 12 is $3.3325: to nearest that reads
    /// "$3.33", and twelve of those are $39.96 — less than Apple charges. Up
    /// reads "$3.34", which overstates the year by 9¢ and never understates
    /// it, in any currency. The same direction `savingsPercent` takes for the
    /// same reason, from the other side: that rounds the saving down.
    ///
    /// The minor unit is the currency's, not two decimals: ¥5,800 a year is
    /// "¥484", not "¥483.34" or "¥483" (which understates). It starts from
    /// the digits ICU gives the currency code and then checks against the
    /// format style itself — formatted, parsed back, and compared with the
    /// exact quotient — because the style StoreKit hands over decides what is
    /// shown, and a style that shows fewer digits than ICU's (cash rounding)
    /// would round a 2-digit "up" back down to nearest when formatting. Each
    /// digit it cannot show is dropped and the rounding redone, down to whole
    /// units. A string that cannot be parsed back is trusted: the style is
    /// StoreKit's, and ICU's digits are then the best information there is.
    ///
    /// `nonisolated` and on a plain `Decimal` and format style, so the tests
    /// can run every currency without a StoreKit `Product`.
    nonisolated static func monthlyEquivalent(ofYearly price: Decimal,
                                              format: Decimal.FormatStyle.Currency) -> String {
        var exact = price / 12
        let minor = minorUnitDigits(currencyCode: format.currencyCode, locale: format.locale)
        var shown = format.format(exact)
        for digits in stride(from: minor, through: 0, by: -1) {
            var rounded = Decimal()
            NSDecimalRound(&rounded, &exact, digits, .up)
            shown = format.format(rounded)
            guard let back = try? format.parseStrategy.parse(shown) else { return shown }
            if back >= exact { return shown }
        }
        return shown
    }

    /// How many fraction digits a currency is shown with: 2 for USD and
    /// EUR, 0 for JPY and KRW, 3 for KWD. From ICU, through the formatter
    /// Foundation already ships, rather than a table kept here.
    nonisolated static func minorUnitDigits(currencyCode: String, locale: Locale) -> Int {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = locale
        // After the locale: setting the code is what resets the digits to
        // the currency's own.
        formatter.currencyCode = currencyCode
        return max(0, formatter.maximumFractionDigits)
    }

    /// The introductory offer this customer would actually get, as data.
    ///
    /// Returns nil when none is configured — so the paywall cannot advertise an
    /// offer App Store Connect does not grant — when the payment mode is one we
    /// have no copy for, and when the customer is not eligible. Dropping an
    /// offer costs a line of value framing; describing it wrongly is a pricing
    /// claim made at the moment a user decides whether to pay.
    ///
    /// The eligibility check is the third axis of the same mistake. First the
    /// paywall read "an offer exists" as "a free trial exists", which is wrong
    /// for the two paid payment modes. Now: "an offer exists" is not "this
    /// person gets it" either.
    static func introOffer(for product: Product, isEligible: Bool) -> IntroOffer? {
        guard isEligible else { return nil }
        guard let offer = product.subscription?.introductoryOffer else { return nil }

        let unit: String
        switch offer.period.unit {
        case .day:   unit = "day"
        case .week:  unit = "week"
        case .month: unit = "month"
        case .year:  unit = "year"
        @unknown default: return nil
        }

        let kind: IntroOffer.Kind
        switch offer.paymentMode {
        case .freeTrial:   kind = .freeTrial
        case .payUpFront:  kind = .payUpFront
        case .payAsYouGo:  kind = .payAsYouGo
        default: return nil
        }

        return IntroOffer(
            kind: kind,
            // A free trial has no price to show, and `displayPrice` on one is
            // the storefront's zero ("$0.00") — a figure this must never put
            // next to the word "free".
            displayPrice: kind == .freeTrial ? "" : offer.displayPrice,
            unitCount: offer.period.value,
            unit: unit,
            periodCount: offer.periodCount
        )
    }

    /// Percentage the yearly plan saves against 12× monthly.
    private static func savings(yearly: Product, monthly: Product?) -> Int? {
        guard let monthly else { return nil }
        return savingsPercent(yearly: yearly.price, monthly: monthly.price)
    }

    /// The whole percentage `yearly` saves against twelve `monthly`s, or nil
    /// when it saves nothing.
    ///
    /// Rounded before it becomes an `Int`. The quotient carries every digit
    /// `Decimal` can hold — 39.99 against 12 × 4.99 is 33.2164328657… — and
    /// `NSDecimalNumber.intValue` returns 0 for a value that long rather than
    /// truncating it. So this was nil in every storefront, the yearly card
    /// fell back to "BEST VALUE", and the saving the website quotes never
    /// appeared on the plan the paywall preselects. Rounded *down*, so the
    /// badge never claims a point the plan does not save.
    ///
    /// `nonisolated` and on plain `Decimal`s so a test can check the maths
    /// without a StoreKit `Product`.
    nonisolated static func savingsPercent(yearly: Decimal, monthly: Decimal) -> Int? {
        let twelveMonths = monthly * 12
        guard twelveMonths > 0, yearly < twelveMonths else { return nil }
        var ratio = (twelveMonths - yearly) / twelveMonths * 100
        var whole = Decimal()
        NSDecimalRound(&whole, &ratio, 0, .down)
        let percent = NSDecimalNumber(decimal: whole).intValue
        return percent > 0 ? percent : nil
    }

    /// `PurchaseService` conformance — see the protocol for why an expiry needs
    /// a poll rather than an update stream.
    func refreshEntitlements() async {
        // Every return to the foreground lands here. Re-reading StoreKit is
        // the point; re-sending an unchanged transaction the server already
        // holds is not — see `EntitlementSyncMemory`.
        await refreshSubscriptionStatus(serverSync: .ifStale)
    }

    /// `PurchaseService` conformance. Awaited end to end, unlike the routine
    /// sync — see the protocol, and `confirmingSubscription` for the caller.
    func resyncEntitlement() async -> EntitlementResync {
        // StoreKit first: the local state may itself be stale, and a lapse it
        // now reports means the 402 was right.
        guard let jws = await refreshSubscriptionStatus(serverSync: .never) else {
            return .notSubscribed
        }
        guard Config.useAttestation else { return .failed(reason: "attestation_off") }
        do {
            let tier = try await AttestationService.shared.submitEntitlement(signedTransaction: jws)
            // A 200 that says "free" is the server verifying the transaction
            // and finding it expired — StoreKit and the server disagreeing
            // about the date, as they do during an App Store billing grace
            // period the server does not honour.
            guard tier == "pro" else { return .failed(reason: "server_says_free") }
            EntitlementSyncMemory.record(jws)
            return .confirmed
        } catch {
            let reason = EntitlementSyncFailure.reason(for: error)
            if let unreachable = EntitlementSyncFailure.unreachable(error) {
                return .unreachable(reason: reason, error: unreachable)
            }
            return .failed(reason: reason)
        }
    }

    /// When a status refresh also pushes the active transaction to the server.
    ///
    /// Internal rather than private so a test can hold `paywallTrigger` to
    /// its one case.
    enum ServerSync: Equatable {
        /// A purchase just completed on a paywall, carrying that paywall's
        /// trigger. Sent like `.always`, and the only sync that tells the
        /// server which paywall sold the subscription, so it can count trial
        /// starts and direct purchases per trigger (#218). It rides this call
        /// rather than state kept on the service, so nothing is left behind
        /// for a later sync to pick up.
        case afterPurchase(PaywallTrigger)
        /// Restore and `Transaction.updates`: something changed, but not in
        /// front of a paywall — a restore buys nothing, and an update is a
        /// renewal, an Ask-to-Buy approval or a purchase on another device.
        case always
        /// Cold launch and every return to the foreground: only when the
        /// server has not had this transaction recently, which is decided
        /// once the token has settled — see `EntitlementSyncMemory`.
        case ifStale
        /// `resyncEntitlement`, which sends it itself and waits for the answer.
        case never

        /// The `paywall_trigger` this sync sends: set only after a purchase.
        var paywallTrigger: PaywallTrigger? {
            if case .afterPurchase(let trigger) = self { return trigger }
            return nil
        }
    }

    func proPayments() async -> [ProPayment] {
        var payments: [ProPayment] = []
        for await result in Transaction.all {
            guard let transaction = try? checkVerified(result),
                  productIDs.contains(transaction.productID),
                  transaction.revocationDate == nil,
                  transaction.ownershipType == .purchased,
                  let price = transaction.price,
                  let currency = transaction.currency?.identifier else { continue }
            payments.append(ProPayment(date: transaction.purchaseDate, amount: price,
                                       currency: currency))
        }
        return payments.sorted { $0.date < $1.date }
    }

    /// Re-reads `Transaction.currentEntitlements` and publishes the result.
    ///
    /// - Parameter serverSync: whether to also push the active transaction to
    ///   the server in the background — see `ServerSync`.
    /// - Returns: the active subscription's signed transaction, or nil.
    @discardableResult
    private func refreshSubscriptionStatus(serverSync: ServerSync = .always) async -> String? {
        var active = false
        var trialEnd: Date?
        var trialStart: Date?
        var trialTransaction: Transaction?
        var activeJWS: String?
        for await result in Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result) else { continue }
            if productIDs.contains(transaction.productID), transaction.revocationDate == nil {
                active = true
                // Apple's own signature over this transaction. The server
                // re-verifies it against Apple's root CA, so entitlement is
                // never taken on the client's word.
                activeJWS = result.jwsRepresentation
                // Before iOS 17.2 the `Transaction` does not carry the payment
                // mode, so the fallback asks the product for its introductory
                // offer's. If the product fetch failed that has no answer and
                // stays silent: the next status refresh retries, and a missed
                // courtesy reminder is cheaper than telling a paying
                // subscriber they are on a trial.
                var transactionOfferIsFree: Bool?
                if #available(iOS 17.2, *) {
                    transactionOfferIsFree = Self.offerIsFree(transaction.offer?.paymentMode)
                }
                let productIntroIsFree = products
                    .first { $0.id == transaction.productID }
                    .flatMap { $0.subscription?.introductoryOffer }
                    .map { $0.paymentMode == .freeTrial } ?? false
                if let exp = transaction.expirationDate,
                   Self.isFreePeriod(transactionOfferIsFree: transactionOfferIsFree,
                                     isIntroductory: transaction.offerType == .introductory,
                                     productIntroIsFree: productIntroIsFree) {
                    trialEnd = exp
                    // `currentEntitlements` yields the latest transaction for
                    // the subscription, and during the free period that is the
                    // one that started it — a renewal would be a new
                    // transaction, and the first renewal ends the trial.
                    trialStart = transaction.purchaseDate
                    trialTransaction = transaction
                }
            }
        }
        setSubscribed(active)
        trialEndDate = trialEnd
        TrialActivation.noteTrial(endDate: trialEnd, startDate: trialStart)
        // After `noteTrial`, which it is stored beside and cleared with.
        let willAutoRenew: Bool?
        if let trialTransaction {
            willAutoRenew = await Self.willAutoRenew(trialTransaction)
        } else {
            willAutoRenew = nil
        }
        trialWillAutoRenew = willAutoRenew
        if let event = TrialActivation.noteAutoRenew(willAutoRenew) {
            Analytics.shared.track(event)
        }

        // Push proof of purchase to the backend so it can lift the free-scan
        // quota. Purchase, restore and the transaction listener always send.
        // Cold launch and the foreground send only when `EntitlementSyncMemory`
        // says the server has not had this transaction recently — and only a
        // success is remembered, so an attempt that failed offline is still
        // retried by the next one. `resyncEntitlement` sends it itself.
        if let activeJWS, serverSync != .never {
            // Detached, not awaited: this sits inside the `purchase()` await
            // chain on the main actor, and attestation plus the POST can take
            // seconds (or block on a bad network). The local entitlement is
            // already active, and every later status refresh retries, so the
            // user must never wait on it to see their purchase complete.
            let onlyIfStale = serverSync == .ifStale
            let paywallTrigger = serverSync.paywallTrigger
            Task.detached { [weak self] in
                await self?.syncEntitlementToServer(activeJWS, onlyIfStale: onlyIfStale,
                                                    paywallTrigger: paywallTrigger)
            }
        }
        // Keep the courtesy "trial ends tomorrow" reminder in sync — schedules
        // when in a trial, cancels the moment the state changes.
        await NotificationManager.shared.syncTrialReminder(endDate: trialEnd)
        return activeJWS
    }

    /// Whether the period a subscription transaction covers is free, so the
    /// "trial ends tomorrow" reminder applies.
    ///
    /// It asked only `offerType == .introductory`, so a referral week — an
    /// Apple offer code, 7 days free and then the yearly price — never got the
    /// reminder, and both friend and referrer could be charged after a "free
    /// week" with nothing from the app. `offerType` alone was never enough
    /// either: a paid intro offer looks the same, and would be told "Your
    /// SnapWorth trial ends tomorrow" after paying.
    ///
    /// - Parameters:
    ///   - transactionOfferIsFree: `offerIsFree(transaction.offer?.paymentMode)`,
    ///     which covers introductory, promotional and offer-code periods alike;
    ///     nil before iOS 17.2, and nil when the transaction carries no payment
    ///     mode — no offer at all, or one without it.
    ///   - isIntroductory: `transaction.offerType == .introductory`, for the
    ///     fallback.
    ///   - productIntroIsFree: whether the product's introductory offer is a
    ///     free trial, for the fallback. An offer code's week is not detectable
    ///     there, so iOS 17.0 and 17.1 go without its reminder.
    ///
    /// `nonisolated` and on plain values so a test can check it without a
    /// StoreKit `Transaction`.
    nonisolated static func isFreePeriod(transactionOfferIsFree: Bool?,
                                         isIntroductory: Bool,
                                         productIntroIsFree: Bool) -> Bool {
        if let transactionOfferIsFree { return transactionOfferIsFree }
        return isIntroductory && productIntroIsFree
    }

    /// Whether the transaction's own offer is a free one, or nil when it does
    /// not say — which sends `isFreePeriod` to its fallback.
    ///
    /// `Transaction.Offer.paymentMode` is optional, and the first version
    /// compared the optional chain with `== .freeTrial`, which is a plain
    /// `false` when the mode is missing: the fallback never ran on iOS 17.2
    /// and later, and a free intro trial whose transaction came without a
    /// mode lost the reminder it had before. With no offer at all this is nil
    /// too, and the fallback still answers false: a plain renewal has no
    /// introductory offer.
    @available(iOS 17.2, *)
    nonisolated static func offerIsFree(_ paymentMode: Transaction.Offer.PaymentMode?) -> Bool? {
        paymentMode.map { $0 == .freeTrial }
    }

    /// The renewal setting of the subscription `transaction` is the latest
    /// transaction of, or nil when StoreKit has no verified answer.
    ///
    /// Of the 9 trials in the 30 days to 29 Dec 2026, 8 had auto-renew turned
    /// off, half of them within the first hour, and none converted — so the
    /// app has to know which state a trial is in to say anything true about
    /// it. A group's statuses can hold more than one subscription (a family-
    /// shared one beside the user's own), so the one used is the status whose
    /// transaction is this entitlement's, matched on `originalID`, which every
    /// renewal of a subscription keeps.
    private static func willAutoRenew(_ transaction: Transaction) async -> Bool? {
        guard let groupID = transaction.subscriptionGroupID,
              let statuses = try? await Product.SubscriptionInfo.status(for: groupID)
        else { return nil }
        for status in statuses {
            guard case .verified(let statusTransaction) = status.transaction,
                  statusTransaction.originalID == transaction.originalID,
                  case .verified(let renewalInfo) = status.renewalInfo
            else { continue }
            return renewalInfo.willAutoRenew
        }
        return nil
    }

    /// Turning auto-renew off or on in Apple's subscription settings changes
    /// the renewal info and nothing else: it makes no transaction, so
    /// `Transaction.updates` never hears of it. The status stream does. Each
    /// return to the foreground re-reads it as well (`refreshEntitlements`),
    /// which covers a change made while the app was not running.
    private func listenForStatusChanges() -> Task<Void, Never> {
        Task { [weak self] in
            for await _ in Product.SubscriptionInfo.Status.updates {
                guard let self else { continue }
                await self.refreshSubscriptionStatus(serverSync: .ifStale)
            }
        }
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { continue }
                guard let transaction = try? self.checkVerified(result) else { continue }
                await transaction.finish()
                await self.refreshSubscriptionStatus()
            }
        }
    }

    /// Best-effort upload of the signed transaction.
    ///
    /// Deliberately non-throwing: a network failure here must not make a
    /// successful purchase look failed to the user. The local entitlement is
    /// already active, and the next status refresh retries.
    ///
    /// Counted as well as logged. The system log was the only record, so a
    /// subscriber the server never heard about was invisible to the operator
    /// until they wrote in — if they did.
    ///
    /// - Parameter onlyIfStale: a routine refresh, which skips a transaction
    ///   the server has had recently — decided here, after the token, and
    ///   not when the refresh ran. See `EntitlementSyncMemory.needsSending`.
    /// - Parameter paywallTrigger: `ServerSync.paywallTrigger` — the paywall a
    ///   purchase was just made on, nil for every other sync.
    private func syncEntitlementToServer(_ jws: String, onlyIfStale: Bool = false,
                                         paywallTrigger: PaywallTrigger? = nil) async {
        guard Config.useAttestation else { return }
        do {
            if onlyIfStale {
                let due = try await EntitlementSyncMemory.needsSending(jws) {
                    _ = try await AttestationService.shared.accessToken()
                }
                guard due else { return }
            }
            let tier = try await AttestationService.shared.submitEntitlement(
                signedTransaction: jws, paywallTrigger: paywallTrigger)
            if tier == "pro" {
                EntitlementSyncMemory.record(jws)
            } else {
                Analytics.shared.track(.entitlementSyncFailed(reason: "server_says_free"))
            }
        } catch {
            Logger(subsystem: "eu.snapworth.app", category: "purchases")
                .error("entitlement sync failed: \(error.localizedDescription, privacy: .public)")
            Analytics.shared.track(.entitlementSyncFailed(
                reason: EntitlementSyncFailure.reason(for: error)))
        }
    }

    private nonisolated func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw PurchaseError.failed(String(localized: "Your purchase could not be verified."))
        case .verified(let safe):
            return safe
        }
    }

    private func setSubscribed(_ value: Bool) {
        let changed = value != isSubscribed
        // Persist before publishing: anything that reacts to `isSubscribed`
        // reads the cache through `cachedIsSubscribed`, so the store has to be
        // the newer of the two, never the older.
        UserDefaults.standard.set(value, forKey: Self.cacheKey)
        isSubscribed = value
        guard changed else { return }
        // `/trends` returns a different payload *shape* per tier, and the
        // client holds it for thirty minutes. The tier key on that cache
        // covers a user who reaches the card again, and this covers every
        // other transition — a restore, an expiry, a server-side revoke —
        // without waiting the TTL out.
        Task { await TrendsAPIClient.shared.invalidate() }
    }
}

/// The fixed buckets `entitlement_sync_failed` reports, so the event carries
/// no error text — only which of a handful of things went wrong.
enum EntitlementSyncFailure {
    static func reason(for error: Error) -> String {
        // Before `AppError.from`, which reads a rejection as `sessionExpired`:
        // on this route it is the server refusing the *transaction*.
        if let attestation = error as? AttestationError, case .serverRejected = attestation {
            return "rejected"
        }
        switch AppError.from(error) {
        case .network:                                  return "network"
        case .timeout:                                  return "timeout"
        case .rateLimit:                                return "rate_limited"
        case .sessionExpired, .deviceUnsupported:       return "attestation"
        case .verificationUnavailable, .serverUnavailable: return "unavailable"
        default:                                        return "unknown"
        }
    }

    /// What to tell the user when `error` means the server could not be
    /// asked — the network, timeout, rate-limit and unavailable buckets —
    /// or nil when it answered with something that puts the subscription
    /// itself in question. Kept as an `AppError` so a 429 keeps its wait.
    static func unreachable(_ error: Error) -> AppError? {
        let appError = AppError.from(error)
        switch appError {
        case .network, .timeout, .rateLimit, .verificationUnavailable, .serverUnavailable:
            return appError
        default:
            return nil
        }
    }
}

/// Which transaction this device last got the server to honour, and when.
///
/// Every return to the foreground re-read StoreKit — right, because an expiry
/// produces no update — and re-sent the signed transaction with it, so each
/// visit to the app cost the server a certificate-chain verification of a
/// transaction it already held, out of an IP bucket it shares with /scan. Now
/// a routine refresh sends only what the server has not had from this device
/// within `interval`: a renewal is a new transaction, so it goes at once.
///
/// Safe to skip because the server keeps a Pro entitlement for 24 hours and
/// the proof behind it far longer. Purchase, restore and `Transaction.updates`
/// always send. Forgotten when a fresh attestation makes this device a new
/// subject the server has never been told about — after /auth/refresh is
/// answered 401, or on a new iPhone restored from iCloud, which carries these
/// defaults but not the key — and a skip is decided only once the token has
/// settled, so a re-attestation still in flight is seen (`needsSending`).
///
/// A wrong skip leaves a subscriber the server reads as free, and not much
/// forces a send. A 402 does (`confirmingSubscription`, and Haul's
/// confirmation, `HaulSession.Dependencies.refreshEntitlements`), as does
/// "Show the full breakdown"; but while the free allowance lasts nothing is refused,
/// so those scans come back stripped of the Pro detail and counted against
/// it until a refresh finds the memory stale.
enum EntitlementSyncMemory {
    static let interval: TimeInterval = 12 * 60 * 60

    private static let fingerprintKey = "entitlementSync.fingerprint"
    private static let dateKey = "entitlementSync.date"

    /// A digest, not the transaction: nothing here needs to read it back.
    private static func fingerprint(_ jws: String) -> String {
        SHA256.hash(data: Data(jws.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func isFresh(_ jws: String, now: Date = Date(),
                        defaults: UserDefaults = .standard) -> Bool {
        guard defaults.string(forKey: fingerprintKey) == fingerprint(jws),
              let last = defaults.object(forKey: dateKey) as? Date else { return false }
        let age = now.timeIntervalSince(last)
        return age >= 0 && age < interval
    }

    static func record(_ jws: String, now: Date = Date(), defaults: UserDefaults = .standard) {
        defaults.set(fingerprint(jws), forKey: fingerprintKey)
        defaults.set(now, forKey: dateKey)
    }

    static func forget(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: fingerprintKey)
        defaults.removeObject(forKey: dateKey)
    }

    /// Whether a routine refresh should send `jws`, read only after
    /// `settleToken` — the device's token, minted if need be — has run.
    ///
    /// It was read when the refresh started. At cold launch that is before
    /// `AttestationService.prewarm` has finished, and a re-attestation calls
    /// `forget()` only at its very end, so a device whose /auth/refresh was
    /// answered 401 within twelve hours of its last sync skipped the send and
    /// its new subject stayed free. Waiting on the token joins the mint in
    /// flight rather than starting another.
    ///
    /// A mint that fails made no new subject, so the memory still holds: a
    /// fresh transaction is skipped quietly, and a stale one throws the
    /// mint's error, which is what its send would have met.
    static func needsSending(_ jws: String, now: Date = Date(),
                             defaults: UserDefaults = .standard,
                             afterSettling settleToken: () async throws -> Void) async throws -> Bool {
        var mintError: Error?
        do { try await settleToken() } catch { mintError = error }
        if isFresh(jws, now: now, defaults: defaults) { return false }
        if let mintError { throw mintError }
        return true
    }
}
