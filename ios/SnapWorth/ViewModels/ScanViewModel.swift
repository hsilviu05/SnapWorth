import SwiftUI
import SwiftData
import PhotosUI

@MainActor
@Observable
final class ScanViewModel {
    // ── State ─────────────────────────────────────────────────────────
    var capturedImage: UIImage?
    var isAnalyzing: Bool = false
    /// How much of the photo has gone while it is still going (1.11), for
    /// the analysing overlay; nil before the first byte, once all have gone,
    /// and on a typed scan.
    var uploadFraction: Double?
    var scanResult: ScanResult?

    /// What the "Scan Failed" alert says, and whether it offers the App Store
    /// beside OK. One value, so the button cannot outlive its message: kept as
    /// a flag of its own, it survived a dismissed update alert and came back
    /// beside the next, unrelated error — a library photo that would not load.
    struct FailureAlert: Equatable {
        let message: String
        /// The server no longer serves this build (`AppError.updateRequired`).
        let offersUpdate: Bool
    }
    var failureAlert: FailureAlert?

    /// The alert's text. Setting it replaces the whole alert, and nil
    /// dismisses it, so a message set this way never carries the App Store
    /// button.
    var errorMessage: String? {
        get { failureAlert?.message }
        set { failureAlert = newValue.map { FailureAlert(message: $0, offersUpdate: false) } }
    }

    var errorOffersUpdate: Bool { failureAlert?.offersUpdate ?? false }

    /// The photo or description of a scan that failed on a transient error
    /// (`AppError.isTransient`), held while its alert is up so "Try again"
    /// can send it again instead of the user shooting the item twice.
    /// Released by `takeInputForRetry`, `dropRetry`, the next scan, or `reset`.
    @ObservationIgnored private var inputAwaitingRetry: ScanInput?
    /// Whether the alert offers "Try again". Set before `failureAlert`, so
    /// the alert is built with it.
    private(set) var canRetry = false

    var showPaywall: Bool = false
    var showImagePicker: Bool = false
    var selectedPhotoItem: PhotosPickerItem?

    /// True when the scan succeeded but writing it to SwiftData did not.
    ///
    /// The result is still presented — by the time persistence runs, the server
    /// has already charged a quota unit, so discarding a correct valuation
    /// because the local write failed costs the user something they paid for.
    /// The result sheet reflects this instead of claiming it was saved.
    var saveFailed: Bool = false

    /// Which trigger opened the paywall — read by the presenting sheet so
    /// `paywall_viewed` is attributed correctly (scan wall vs. upgrade tap).
    var paywallTrigger: PaywallTrigger = .scanLimit

    /// StoreKit shows a subscription and the server refused this scan even
    /// after it was re-sent. Shown instead of the paywall — see
    /// `PurchaseService.confirmingSubscription`.
    var showSubscriptionUnconfirmed = false

    /// The photo a scan-limit paywall interrupted, so a purchase can finish
    /// the scan the user started — see `takePhotoForResume`.
    ///
    /// Nothing kept it: the paywall opened, the capture was released, and a
    /// new subscriber's first Pro moment was an empty viewfinder and a second
    /// shot of the same item. Held downscaled to the upload size, which is all
    /// a scan uses, rather than as a full-resolution capture for as long as
    /// the paywall is up.
    @ObservationIgnored private var photoAwaitingPurchase: UIImage?

    // ── Rare find (the easter egg — see `RareFind`) ───────────────────
    /// Set while the easter egg's appraisal plays in place of the analysing
    /// overlay. Only ever set while `isAnalyzing`.
    var rareFindAppraisal: RareFindReveal?

    /// Set when a scan that matched has its result, and kept until the result
    /// sheet closes: the sheet opens on the reveal, and the full result behind
    /// it reads this to know the estimate has already been shown.
    var rareFindReveal: RareFindReveal?

    /// The user has moved on from the reveal to the full result.
    var rareFindRevealDone = false

    /// The detector racing the scan in flight. Held here rather than only
    /// inside `startScan` so `reset()` can call it off: a cleared screen
    /// otherwise left it open, and a match landing after the reset put the old
    /// scan's appraisal over whatever was scanned next.
    @ObservationIgnored private var rareFindWatch: RareFindWatch?

    // ── Free scan tracking ────────────────────────────────────────────
    // Backed by the shared `FreeScanCounter` (below) so the daily cap is enforced
    // consistently across the camera scan and Thrift Flip. Public API unchanged.
    var freeScansUsed: Int {
        get { FreeScanCounter.used }
        set { FreeScanCounter.used = newValue }
    }

    var hasFreeScanRemaining: Bool { FreeScanCounter.hasRemaining }

    /// Free scans left — the server's count when it has told us, else local.
    var freeScansRemaining: Int { FreeScanCounter.remaining }

    /// Consecutive days with at least one scan, today or yesterday included.
    var streak: Int { ScanStreak.current() }

    // ── Scan trigger ─────────────────────────────────────────────────
    /// The paid scan. `ScanAPIClient.shared` in the app; a test replaces it,
    /// as it does `ResultViewModel.scanner`.
    @ObservationIgnored var scanner: (UIImage) async throws -> ScanAPIResponse = {
        try await ScanAPIClient.shared.scan(image: $0)
    }

    /// "Type it instead": the same paid scan from a description.
    @ObservationIgnored var textScanner: (String) async throws -> ScanAPIResponse = {
        try await ScanAPIClient.shared.scan(description: $0)
    }

    /// The same paid scan with close-ups beside the photo (1.9.2). Only
    /// reached when there is at least one, so a scan without them goes
    /// through `scanner` exactly as before.
    @ObservationIgnored var extrasScanner: (UIImage, ScanExtraPhotos) async throws -> ScanAPIResponse = {
        try await ScanAPIClient.shared.scan(image: $0, extras: $1, reread: false)
    }

    /// Feeds `uploadFraction` from URLSession's delegate queue. A fraction
    /// of 1 clears it: the photo has gone and the rest is the model.
    private var uploadReporter: @Sendable (Double) -> Void {
        { [weak self] fraction in
            Task { @MainActor in
                guard let self, self.isAnalyzing else { return }
                self.uploadFraction = fraction >= 1 ? nil : fraction
            }
        }
    }

    /// What the result on screen was made from. A typed item has no photo,
    /// so the result sheet offers neither photo re-read (`ResultView.hasPhoto`).
    private(set) var lastScanHadPhoto = true

    /// A typed description, priced like a photo: the same allowance, the
    /// same result sheet, saved to My Finds without a picture.
    ///
    /// The one difference in the flow is the paywall. A photo is held and
    /// scanned once a purchase lands (`takePhotoForResume`); a description
    /// is not, because the sheet it was typed in has closed by then and a
    /// scan the user cannot see being asked for should not start on its own.
    func startTextScan(description: String, purchaseService: any PurchaseService,
                       repository: ScanRepository) async {
        await run(.description(description), purchaseService: purchaseService,
                  repository: repository, afterPurchase: false)
    }

    /// The copy of the photo kept in My Finds, or nil for a typed item.
    nonisolated private static func storedCopy(of image: UIImage?) async -> Data? {
        guard let image else { return nil }
        return await ScanAPIClient.encodeForStorage(image)
    }

    private enum ScanInput {
        case photo(UIImage, ScanExtraPhotos)
        case description(String)

        var image: UIImage? {
            if case .photo(let image, _) = self { return image }
            return nil
        }

        var extras: ScanExtraPhotos {
            if case .photo(_, let extras) = self { return extras }
            return .none
        }
    }

    /// - Parameter afterPurchase: the scan a purchase has just unblocked.
    ///   The purchase tells the server in a detached task, so this one waits
    ///   for the server to have heard first — otherwise the new subscriber's
    ///   first scan could be read as a free one, off the free allowance and
    ///   without the Pro detail.
    /// - Parameter extras: the close-ups taken beside the photo. A Pro
    ///   feature, offered only to subscribers; the server ignores them for
    ///   anyone else.
    func startScan(image: UIImage, extras: ScanExtraPhotos = .none,
                   purchaseService: any PurchaseService, repository: ScanRepository,
                   afterPurchase: Bool = false) async {
        await run(.photo(image, extras), purchaseService: purchaseService, repository: repository,
                  afterPurchase: afterPurchase)
    }

    private func run(_ input: ScanInput, purchaseService: any PurchaseService,
                     repository: ScanRepository, afterPurchase: Bool) async {
        guard !isAnalyzing else { return }
        dropRetry()
        let image = input.image
        guard purchaseService.isSubscribed || hasFreeScanRemaining else {
            Analytics.shared.track(.freeScanLimitHit)
            paywallTrigger = .scanLimit
            showPaywall = true
            if let image { await holdForPurchase(image) }
            return
        }
        lastScanHadPhoto = image != nil

        // Read once, before `ScanTally.record()` moves it, so every event this
        // scan emits agrees about whether it was the first.
        let isFirst = ScanTally.isFirstScan()
        Analytics.shared.track(.scanStarted(isFirst: isFirst))
        isAnalyzing = true
        errorMessage = nil
        saveFailed = false
        defer { isAnalyzing = false; uploadFraction = nil }
        // The request and the save, if the phone locks mid-scan.
        let background = BackgroundScanActivity.begin("Scan")
        defer { background.end() }
        // Encoded off the main actor — see ScanAPIClient.encodeForStorage —
        // and started now rather than after the response, so it runs while
        // the request is in flight instead of between the response and the
        // result sheet. On a failed scan it is simply not used.
        async let storedJPEG = Self.storedCopy(of: image)
        async let storedExtras = StoredExtraPhotos.storing(input.extras)
        if afterPurchase {
            // Its outcome is not needed here: a server that still refuses
            // answers 402, which `confirmingSubscription` below handles.
            _ = await purchaseService.resyncEntitlement()
        }

        // Raced against the request, never ahead of it — see `RareFindWatch`.
        // Declared after the `isAnalyzing` defer above so it runs first:
        // whatever the exit, the window is shut and the appraisal gone before
        // the overlay is.
        let watch = image.flatMap { watchForRareFind(in: $0) }
        rareFindWatch = watch
        defer {
            watch?.close()
            // Only while the screen is still this scan's. After `reset()` it
            // may belong to the next one, whose appraisal this must not clear.
            if rareFindWatch === watch {
                rareFindWatch = nil
                rareFindAppraisal = nil
            }
        }

        // A free user's photo scan in their first week asks the server for
        // its free fix (1.13). Nobody else's request changes.
        let asksForFreeFix = image != nil && input.extras.isEmpty
            && !purchaseService.isSubscribed && FreeFixWeek.isRunning()
        do {
            let response = try await purchaseService.confirmingSubscription {
                () async throws -> ScanAPIResponse in
                try await FreeFixRequest.$offer.withValue(asksForFreeFix) {
                    try await ScanUploadProgress.$report.withValue(uploadReporter) {
                        switch input {
                        case .photo(let image, let extras) where !extras.isEmpty:
                            return try await extrasScanner(image, extras)
                        case .photo(let image, _):      return try await scanner(image)
                        case .description(let text):    return try await textScanner(text)
                        }
                    }
                }
            }
            // The estimate is in, so the race is decided here: a match that has
            // not landed by now never will, as far as this scan is concerned.
            // Nil, too, when `reset()` abandoned the watch in the meantime.
            let rareFind = watch?.close()

            let jpegData = await storedJPEG
            let result = ScanResult(
                itemName: response.itemName,
                brand: response.brand,
                category: response.category,
                conditionNotes: response.conditionNotes,
                valueLow: response.estValueLowUsd,
                valueHigh: response.estValueHighUsd,
                confidence: response.confidence,
                soldListingsCount: response.soldListingsCount,
                listingTitle: response.listingTitle,
                listingDescription: response.listingDescription,
                imageData: jpegData,
                valuationDetailData: ValuationDetail(response: response)?.encoded()
            )
            let keptExtras = await storedExtras
            result.extraPhotosData = keptExtras?.encoded()
            if asksForFreeFix, let ref = response.fixRef {
                FreeFixLedger.record(ref: ref, for: result.id)
            }
            if !input.extras.isEmpty {
                Analytics.shared.track(.extraPhotosScanned(tag: input.extras.tag != nil,
                                                          flaws: input.extras.flaws != nil))
            }

            // Present first, persist second.
            //
            // The server charges a quota unit the moment the scan succeeds, so
            // by this point the user has already paid for this valuation. A
            // local SwiftData failure must not take it away from them — and it
            // must not skip the quota increment either, or the client would
            // believe it has a free scan the server has already spent.
            if !purchaseService.isSubscribed {
                freeScansUsed += 1
                // The server just told us what is actually left. Prefer it over
                // our own arithmetic, which is based on a compiled-in limit.
                FreeScanCounter.serverRemaining = response.freeScansRemaining
            }

            // A rare find plays its success when its card appears instead; two
            // for one result would be one too many.
            if rareFind == nil { Haptics.success() }
            scanResult = result
            Analytics.shared.track(
                .scanCompleted(success: true, category: ScanCategory(normalizing: response.category))
            )
            if let milestone = ScanTally.record() {
                Analytics.shared.track(.scanCountMilestone(count: milestone))
            }
            Self.noteScanForStreakAndReminder(isPro: purchaseService.isSubscribed)

            // Taken before the call, because the rollback inside `save` cannot
            // reach it. The sheet is about to display `result`; if the write
            // fails, `result` is no longer registered with any context and this
            // is what the sheet holds instead. See `ScanPersistenceError`.
            let backup = result.detachedCopy()
            do {
                try repository.save(result)
            } catch {
                // Non-blocking: the result stays on screen, and the sheet's
                // footer reports that it wasn't added to My Finds rather than
                // claiming a save that didn't happen.
                //
                // Deliberately no `scanFailed` event — the scan itself
                // succeeded and already emitted `scanCompleted(success: true)`.
                // Emitting a failure for the same scan would double-count it
                // and make the funnel wrong.
                saveFailed = true
                // The repository rolls the shared context back on failure, so
                // `result` is no longer registered anywhere. Swap in the copy
                // taken above: same values, no context, safe to read for as
                // long as the sheet is up. Without this the sheet would be
                // holding a model SwiftData has discarded.
                //
                // Only `.saveFailed` needs the swap. `.storeUnavailable` is
                // thrown *before* the insert, so the result was never
                // registered with a context and the sheet is already holding
                // the right object. The footer reads the same either way:
                // "Couldn't save to My Finds — this result won't be kept",
                // which is exactly true of a fallback launch.
                if let failure = error as? ScanPersistenceError,
                   case .saveFailed = failure {
                    scanResult = backup
                }
            }

            // Counted here; the rating request itself waits for the price to
            // be revealed on the result sheet — see `ReviewPrompt`.
            ReviewPrompt.recordSuccessfulScan()

            // A rare find holds its result here until the appraisal has played
            // out — here and not earlier, so the valuation is saved, counted
            // against the quota and tracked at the moment it arrived, exactly
            // as any other scan's is. Only what the user sees waits.
            if let rareFind, let watch {
                await revealRareFind(rareFind, from: watch)
            }

            // Only scans schedule the monthly recap — never app launch — so a
            // quiet month fires nothing. Fires once this month reaches 3 scans.
            let monthScans = repository.countScansThisMonth()
            Task { await NotificationManager.shared.scheduleMonthlyRecap(monthScanCount: monthScans) }

        } catch {
            // The request is back, if with an error, so the race is over here
            // too: the paywall path below awaits the photo's downscale, and a
            // match landing in that pause would put an appraisal under the
            // paywall. One that has already landed goes now for the same
            // reason, rather than in the defer after that pause — while the
            // screen is still this scan's, as there.
            watch?.close()
            if rareFindWatch === watch { rareFindAppraisal = nil }
            let appError = AppError.from(error, typed: image == nil)

            // A 402 is the paywall, not a failure. It reaches here whenever the
            // pre-flight gate above and the server disagree about which day it
            // is — a client that reset at local midnight against a server
            // counting UTC days, and since 1.13 a server that has just carried
            // a UTC day's use into the local day — so a user mid-window sees "Scan Failed / OK" at the exact
            // moment of highest purchase intent, with no way to subscribe.
            //
            // It also filed the event as `scan_failed{reason:no_result}`, which
            // is the wrong bucket in the one funnel the free-scan experiment is
            // read against: free_scan_limit_hit -> paywall_viewed ->
            // purchase_started. A quota refusal counted as a scan failure both
            // undercounts the limit hits and inflates the failures.
            if appError.isPaywall {
                // The server has refused: there is nothing left today,
                // whatever the local count believes. The success path a
                // hundred lines up already reconciles against
                // `response.freeScansRemaining` — "prefer it over our own
                // arithmetic, which is based on a compiled-in limit" — and
                // this path, the one where the two demonstrably disagree, did
                // not write anything at all. So the counter went on
                // advertising a scan the server had already refused: the top
                // bar said "1 left", the next tap uploaded the photo only to
                // arrive at the same paywall (the server refuses in
                // `reserve_quota`, before any model call), and
                // `hasFreeScanRemaining` let Thrift Flip through on the same
                // false premise. Thrift Flip's own 402 does the same.
                FreeScanCounter.serverRemaining = 0
                // The widget's "Scans left" too. Only a library change, a
                // launch or an entitlement change rewrote its blob, and a 402
                // saves nothing, so it went on offering the refused scan in
                // sage until one of those happened.
                repository.refreshWidget()
                Analytics.shared.track(.freeScanLimitHit)
                paywallTrigger = .scanLimit
                showPaywall = true
                if let image { await holdForPurchase(image) }
                return
            }

            Haptics.failure()
            Analytics.shared.track(.scanFailed(reason: ScanFailureReason(appError), isFirst: isFirst))
            // A subscriber the server would not recognise gets a state of its
            // own, with Restore and support — never the plan they pay for.
            if appError == .subscriptionUnconfirmed {
                showSubscriptionUnconfirmed = true
                return
            }
            if appError.isTransient {
                // Downscaled first, as `holdForPurchase` does: the capture
                // itself is released when this returns, and keeping a 12 MP
                // frame alive behind an alert is the leak that was fixed there.
                switch input {
                case .photo(let image, let extras):
                    let photo = await Task.detached(priority: .userInitiated) {
                        ScanAPIClient.downscale(image, maxEdge: ScanAPIClient.maxUploadEdge)
                    }.value
                    inputAwaitingRetry = .photo(photo, await extras.downscaled())
                case .description:
                    inputAwaitingRetry = input
                }
                canRetry = true
            }
            failureAlert = FailureAlert(appError)
        }
    }

    /// What "Try again" sends: the held photo or description, released here.
    func takeInputForRetry() -> (photo: UIImage?, extras: ScanExtraPhotos, description: String?) {
        defer { dropRetry() }
        switch inputAwaitingRetry {
        case .photo(let image, let extras): return (image, extras, nil)
        case .description(let text):        return (nil, .none, text)
        case nil:                           return (nil, .none, nil)
        }
    }

    /// The alert closed without a retry.
    func dropRetry() {
        inputAwaitingRetry = nil
        canRetry = false
    }

    func loadSelectedPhoto() async {
        guard let item = selectedPhotoItem else { return }
        // Decoded off the main actor and at upload size, as the camera's are:
        // a 48 MP pick handed over as a lazy `UIImage(data:)` was decoded in
        // full on the main thread by the freeze-frame that draws it.
        if let data = try? await item.loadTransferable(type: Data.self),
           let image = await ScanAPIClient.decodedForScan(data) {
            capturedImage = image
        } else {
            errorMessage = String(localized: "Couldn't load the selected photo. Please try another.")
        }
        selectedPhotoItem = nil
    }

    /// Keeps the interrupted photo for `takePhotoForResume`. Downscaled off
    /// the main actor, after the paywall has been asked for, so the sheet is
    /// not held up by it.
    private func holdForPurchase(_ image: UIImage) async {
        let photo = await Task.detached(priority: .utility) {
            ScanAPIClient.downscale(image, maxEdge: ScanAPIClient.maxUploadEdge)
        }.value
        // Closed already: nothing is waiting for it, and a later paywall must
        // not resume a scan nobody asked for.
        guard showPaywall else { return }
        photoAwaitingPurchase = photo
    }

    /// The photo the scan-limit paywall interrupted, if the paywall has just
    /// closed on a subscriber; otherwise nil. Either way the photo is let go:
    /// a plain dismiss means the user chose not to buy, and the viewfinder is
    /// where they expect to be.
    func takePhotoForResume(purchaseService: any PurchaseService) -> UIImage? {
        defer { photoAwaitingPurchase = nil }
        guard purchaseService.isSubscribed else { return nil }
        return photoAwaitingPurchase
    }

    func reset() {
        // First, so nothing the detector finds from here on reaches the
        // screen, and a match it already found is forgotten: the scan in
        // flight then finishes exactly as one that never matched.
        rareFindWatch?.abandon()
        rareFindWatch = nil
        photoAwaitingPurchase = nil
        dropRetry()
        capturedImage = nil
        scanResult = nil
        errorMessage = nil
        saveFailed = false
        isAnalyzing = false
        rareFindAppraisal = nil
        rareFindReveal = nil
        rareFindRevealDone = false
    }

    // ── Rare find ─────────────────────────────────────────────────────

    /// Starts the detector beside the scan request, or nothing when the easter
    /// egg is switched off — then no detection runs at all.
    private func watchForRareFind(in image: UIImage) -> RareFindWatch? {
        guard Config.rareFindEasterEggEnabled else { return nil }
        // Reduce Motion skips the appraisal outright: no sweep to sit through
        // and no wait. The analysing overlay stays up until the estimate is
        // back, and the card fades in with it.
        let hold: Duration = UIAccessibility.isReduceMotionEnabled ? .zero : RareFind.appraisalDuration
        // The box, not the image: see `RareFindPhoto`.
        let photo = RareFindPhoto(image)
        return RareFindWatch(
            hold: hold,
            detect: { await RareFind.detect(photo) },
            onMatch: { [weak self] match in
                // The window is only open while its scan is analysing — `reset()`
                // abandons it — so this holds; it is checked because an
                // appraisal over a screen that is not analysing would sit over
                // nothing, or over the next scan's photo.
                guard let self, self.isAnalyzing, match.playsAppraisal else { return }
                self.rareFindAppraisal = match.reveal
            })
    }

    /// Waits out the appraisal, then hands the result sheet its reveal.
    private func revealRareFind(_ match: RareFindMatch, from watch: RareFindWatch) async {
        let result = scanResult
        try? await Task.sleep(until: match.appraisalEnds, clock: .continuous)
        // The screen can be cleared while the appraisal plays — the widget's
        // scan button resets it — and then there is nothing to reveal over.
        // `reset()` drops the watch, which is what says so even if another
        // scan has already started.
        guard rareFindWatch === watch, isAnalyzing, let result, scanResult === result else { return }
        rareFindReveal = match.reveal
    }
}

extension ScanViewModel.FailureAlert {
    /// What a failed scan shows, or nil for an error with nothing to say.
    init?(_ error: AppError) {
        guard let message = error.errorDescription else { return nil }
        self.init(message: message, offersUpdate: error == .updateRequired)
    }
}

// ── Scan streak ───────────────────────────────────────────────────────────────

/// Consecutive calendar days with at least one successful scan, any tier.
///
/// Local only — UserDefaults, day-stamped like `FreeScanCounter` — and
/// deliberately forgiving: a streak counts today and yesterday as alive, so
/// opening the app at 09:00 shows yesterday's streak rather than a zero that
/// scares the user off before their scan. It breaks quietly; nothing in the
/// app says "you lost it".
///
/// For the free tier this is what turns "one scan a day" from a limit into a
/// habit; for Pro it is a small badge of honour. Analytics only ever sees a
/// bucket, never the exact count.
/// How many scans this install has ever completed, and therefore what counts
/// as the user's first.
///
/// Nothing in the app knew this. `ScanStreak` counts *days*, `ReviewPrompt`
/// counts per *version*, and `FreeScanCounter` counts *today* — so "has this
/// person ever got a valuation out of us" was unanswerable, which is exactly
/// the question a retention funnel is made of.
///
/// `isFirst` is read *before* `record()`, so every event in one scan carries
/// the same answer: a first scan that fails and a first scan that succeeds both
/// report `is_first=true`, and the second scan reports false even if the first
/// never produced a result.
enum ScanTally {
    static let countKey = "snapworth_scans_completed_total"

    /// The rungs `scanCountMilestone` fires on. Sparse on purpose: the question
    /// is how far a new user gets before they stop, and past a handful of scans
    /// that is a retention question, not a first-run one.
    static let milestones = [1, 3, 5]

    static func completedCount(defaults: UserDefaults = .standard) -> Int {
        defaults.integer(forKey: countKey)
    }

    /// True until the first scan has been recorded.
    static func isFirstScan(defaults: UserDefaults = .standard) -> Bool {
        completedCount(defaults: defaults) == 0
    }

    /// True through the user's first valuation: before it, and while it is
    /// still the only one.
    ///
    /// For events that can only fire *after* `record()`. The paywall a new
    /// user actually sees opens once their first result is in — the intro
    /// paywall when the result sheet closes, or the scan-limit one after the
    /// allowance is spent — and `isFirstScan()` is false by then, so
    /// `paywall_viewed{is_first}` was false for almost every first-run
    /// paywall and a Day-0 funnel lost its bottom half. `scan_result_shown`
    /// already read `<= 1` for the same reason.
    static func isFirstRun(defaults: UserDefaults = .standard) -> Bool {
        completedCount(defaults: defaults) <= 1
    }

    /// Record a scan that produced a result. Returns the milestone this scan
    /// just crossed, or nil.
    @discardableResult
    static func record(defaults: UserDefaults = .standard) -> Int? {
        let total = completedCount(defaults: defaults) + 1
        defaults.set(total, forKey: countKey)
        return milestones.contains(total) ? total : nil
    }
}

enum ScanStreak {
    static let countKey = "snapworth_streak_count"
    static let lastKey = "snapworth_streak_last"

    /// Record a scan that just succeeded. Returns the streak after it.
    @discardableResult
    static func record(now: Date = Date(), defaults: UserDefaults = .standard,
                       calendar: Calendar = .current) -> Int {
        let count = defaults.integer(forKey: countKey)
        if let last = defaults.object(forKey: lastKey) as? Date {
            if calendar.isDate(last, inSameDayAs: now) {
                // The same streak day, but the latest instant. The free-scan
                // reminder reads this as *when* the last scan was, to find the
                // allowance's reset after it, and the first scan of a local day
                // can sit in an earlier server day than the last one (UTC days,
                // or a zone the server has not moved off). Every streak test is
                // by local day, so moving it within the day changes none.
                defaults.set(now, forKey: lastKey)
                return max(count, 1)
            }
            if isYesterday(last, relativeTo: now, calendar: calendar) {
                defaults.set(count + 1, forKey: countKey)
                defaults.set(now, forKey: lastKey)
                return count + 1
            }
        }
        defaults.set(1, forKey: countKey)
        defaults.set(now, forKey: lastKey)
        return 1
    }

    /// The live streak: the stored count if the last scan was today or
    /// yesterday, else 0.
    static func current(now: Date = Date(), defaults: UserDefaults = .standard,
                        calendar: Calendar = .current) -> Int {
        guard let last = defaults.object(forKey: lastKey) as? Date else { return 0 }
        if calendar.isDate(last, inSameDayAs: now) || isYesterday(last, relativeTo: now, calendar: calendar) {
            return defaults.integer(forKey: countKey)
        }
        return 0
    }

    /// When the last scan happened, for the widget blob and the free-scan
    /// reminder.
    ///
    /// The widget cannot call `current()` — this store is in
    /// `UserDefaults.standard`, not the App Group — so it needs the date to
    /// apply the same today-or-yesterday test itself.
    static var lastScan: Date? {
        UserDefaults.standard.object(forKey: lastKey) as? Date
    }

    /// Coarse buckets for analytics — never the exact count.
    static func bucket(_ streak: Int) -> String {
        switch streak {
        case ..<2: return "1"
        case 2...3: return "2-3"
        case 4...6: return "4-6"
        default:    return "7+"
        }
    }

    private static func isYesterday(_ date: Date, relativeTo now: Date, calendar: Calendar) -> Bool {
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: now) else { return false }
        return calendar.isDate(date, inSameDayAs: yesterday)
    }
}

// ── Finishing a scan the phone locked on ──────────────────────────────────────

/// Asks iOS for time to finish a scan when the app leaves the foreground
/// mid-request.
///
/// Nothing did, and every scan runs on the default session: lock the phone
/// during "Analyzing…" and the process is suspended with the upload or the
/// response in flight. The server charges a scan unless it sees the client
/// disconnect first, so a free user could come back to "No internet
/// connection" after the day's only scan had been spent — and a retry is a
/// 402. A background task keeps the request and the save running for the
/// few seconds they need; it does nothing at all while the app stays in
/// front.
///
/// Begun before the request, ended in a `defer`, and ended by the expiration
/// handler if iOS runs out of patience first. `end()` is idempotent, so the
/// two cannot both end it.
@MainActor
final class BackgroundScanActivity {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    /// How many are open: begun, and not yet ended by their caller or by
    /// iOS. UIKit keeps its own list out of reach, so this is what a test
    /// reads to see a scan hold one for the length of its request.
    private(set) static var openCount = 0

    private init() {}

    static func begin(_ name: String) -> BackgroundScanActivity {
        let activity = BackgroundScanActivity()
        activity.identifier = UIApplication.shared.beginBackgroundTask(withName: name) {
            activity.end()
        }
        if activity.isActive { openCount += 1 }
        return activity
    }

    var isActive: Bool { identifier != .invalid }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
        Self.openCount -= 1
    }
}

extension ScanViewModel {
    /// Shared by the camera scan and Thrift Flip: advance the streak, report
    /// its bucket, and move the free-scan reminder past the allowance's reset —
    /// the allowance is spent until then, so an earlier nudge would be a lie.
    static func noteScanForStreakAndReminder(isPro: Bool) {
        let streak = ScanStreak.record()
        Analytics.shared.track(.scanStreak(bucket: ScanStreak.bucket(streak)))
        Task {
            await NotificationManager.shared.syncFreeScanReminder(
                isPro: isPro, lastScan: ScanStreak.lastScan, streak: streak)
        }
    }
}

/// Free fixes in a free user's first week (1.13): "Not this item?", "Could
/// also be" and the label photo, once per result, without using a scan.
///
/// The week runs from the install date `PlanComparison.recordInstall` writes
/// on a fresh install (1.9.2 on). An install without one is older than any
/// first week, and gets none. The server keeps its own week, from when it
/// first saw this install, and its own record of which scans can be fixed;
/// a result is shown as free only when the server handed it a reference
/// (`ScanAPIResponse.fixRef`), so the two cannot disagree in the user's
/// favour, only in the server's.
enum FreeFixWeek {
    static let length: TimeInterval = 7 * 24 * 60 * 60

    static func installedAt(defaults: UserDefaults = .standard) -> Date? {
        defaults.object(forKey: PlanComparison.installDateKey) as? Date
    }

    /// Whether `now` is inside the first week.
    static func isRunning(installedAt: Date?, now: Date = Date()) -> Bool {
        guard let installedAt else { return false }
        return now >= installedAt && now < installedAt.addingTimeInterval(length)
    }

    static func isRunning(now: Date = Date(), defaults: UserDefaults = .standard) -> Bool {
        isRunning(installedAt: installedAt(defaults: defaults), now: now)
    }

    /// Whether a result's fixes are shown free: a free user, a scan made in
    /// the week, the week still running, a reference from the server, and
    /// the one fix not yet spent. Anything else is Pro as before.
    static func isOffered(isPro: Bool, installedAt: Date?, scannedAt: Date, now: Date,
                          entry: FreeFixLedger.Entry?) -> Bool {
        guard !isPro, let entry, !entry.used else { return false }
        return isRunning(installedAt: installedAt, now: scannedAt)
            && isRunning(installedAt: installedAt, now: now)
    }
}

/// Each result's free-fix reference and whether it is spent, by result id.
/// UserDefaults rather than the find's model: it is a week's worth of short
/// ids, and a SwiftData attribute would be a migration for that.
enum FreeFixLedger {
    static let key = "snapworth_free_fixes"

    struct Entry: Codable, Equatable {
        var ref: String
        var recordedAt: Date
        var used = false
    }

    private static func load(_ defaults: UserDefaults) -> [String: Entry] {
        guard let data = defaults.data(forKey: key),
              let entries = try? JSONDecoder().decode([String: Entry].self, from: data)
        else { return [:] }
        return entries
    }

    private static func save(_ entries: [String: Entry], _ defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(entries), forKey: key)
    }

    static func entry(for id: UUID, defaults: UserDefaults = .standard) -> Entry? {
        load(defaults)[id.uuidString]
    }

    /// Kept a little past the week, after which the server has forgotten
    /// the reference too.
    static func record(ref: String, for id: UUID, now: Date = Date(),
                       defaults: UserDefaults = .standard) {
        var entries = load(defaults).filter {
            now.timeIntervalSince($0.value.recordedAt) < FreeFixWeek.length + 24 * 60 * 60
        }
        entries[id.uuidString] = Entry(ref: ref, recordedAt: now)
        save(entries, defaults)
    }

    static func markUsed(_ id: UUID, defaults: UserDefaults = .standard) {
        var entries = load(defaults)
        guard entries[id.uuidString] != nil else { return }
        entries[id.uuidString]?.used = true
        save(entries, defaults)
    }
}

// ── Shared daily free-scan counter ────────────────────────────────────────────

/// The daily free-scan allowance, backed by UserDefaults and stamped with the
/// instant it was written — so it resets on the server's day, which since 1.13
/// is normally the phone's own calendar day (see `clock`). Shared by the
/// camera scan and Thrift Flip so a free user can't bypass the cap through
/// either entry point.
///
/// The count here is a fallback. The server is authoritative (see
/// `serverRemaining`), and `Config.freeScansAllowed` only has to match
/// `FREE_SCANS_PER_DAY` closely enough to be right before the first scan.
///
/// Legacy installs have a count but no date stamp → they read 0 and are
/// immediately unstuck, which is the intended behavior.
enum FreeScanCounter {
    private static let usedKey = "snapworth_free_scans_used"
    private static let dateKey = "snapworth_free_scans_date"
    private static let serverRemainingKey = "snapworth_free_scans_server_remaining"

    private static let zoneKey = "snapworth_free_scans_zone"

    /// The zone the server last said it counts this install's days in
    /// (`X-Quota-Time-Zone`), `QuotaClock.legacyServer` for a backend that
    /// answered without one, or nil before either.
    ///
    /// Until 1.13 this type matched UTC days unconditionally, because that is
    /// what `quota.py` counted: `Calendar.current` had let Romanians scan
    /// between local midnight and 03:00 into a 402, and matching UTC removed
    /// the disagreement at the price of a 4-7 pm reset across the US. 1.13
    /// asks the server to count the phone's day instead (`X-Time-Zone`), and
    /// this is how the app knows whether it has: the server is still the
    /// one deciding which day it is, and the app follows what it said.
    static var countedZone: String? {
        get { UserDefaults.standard.string(forKey: zoneKey) }
        set {
            guard let newValue else {
                UserDefaults.standard.removeObject(forKey: zoneKey)
                return
            }
            UserDefaults.standard.set(newValue, forKey: zoneKey)
        }
    }

    /// The day the allowance is counted on, as the app knows it now. See
    /// `QuotaClock` for why it can answer later than either zone alone.
    static var clock: QuotaClock { QuotaClock(stored: countedZone) }

    /// When the count was last written, by `used` or `serverRemaining`.
    static var stampedAt: Date? {
        UserDefaults.standard.object(forKey: dateKey) as? Date
    }

    private static func isCurrent(_ stamped: Date) -> Bool {
        clock.isCurrent(stamped, at: Date())
    }

    /// What a quota response says about the day, recorded from every one:
    /// a scan's 200 or 402, and a free mint.
    ///
    /// `X-Quota-Time-Zone` is sent only to a request that named its zone, so
    /// its absence from a free answer means a backend that ignores the zone
    /// and counts UTC. Not from a Pro answer, which says nothing about days.
    static func noteQuotaResponse(_ response: HTTPURLResponse, isFreeAnswer: Bool) {
        let zone = response.value(forHTTPHeaderField: "X-Quota-Time-Zone")?
            .trimmingCharacters(in: .whitespaces)
        if let zone, !zone.isEmpty {
            countedZone = zone
        } else if isFreeAnswer {
            countedZone = QuotaClock.legacyServer
        }
        if let resetsAt = ScanAPIError.quotaResetsAt(from: response) {
            serverResetsAt = resetsAt
        }
    }

    static var used: Int {
        get {
            let defaults = UserDefaults.standard
            guard let stamped = defaults.object(forKey: dateKey) as? Date,
                  isCurrent(stamped) else {
                return 0
            }
            return defaults.integer(forKey: usedKey)
        }
        set {
            let defaults = UserDefaults.standard
            defaults.set(newValue, forKey: usedKey)
            defaults.set(Date(), forKey: dateKey)
        }
    }

    /// What the server last said was left, day-stamped like `used`.
    ///
    /// The server is authoritative — `ScanQuota` exists because the local count
    /// was advisory and reset on reinstall. Reading it back means the limit can
    /// change server-side without the app showing a number the backend will not
    /// honour, and a reinstall whose allowance was withheld reports 0 rather
    /// than a full allowance.
    ///
    /// `nil` means "never heard from the server today": Pro, an unreachable
    /// quota store, or no scan yet. Callers fall back to the local count.
    static var serverRemaining: Int? {
        get {
            let defaults = UserDefaults.standard
            guard let stamped = defaults.object(forKey: dateKey) as? Date,
                  isCurrent(stamped),
                  defaults.object(forKey: serverRemainingKey) != nil else {
                return nil
            }
            return defaults.integer(forKey: serverRemainingKey)
        }
        set {
            let defaults = UserDefaults.standard
            guard let newValue else {
                defaults.removeObject(forKey: serverRemainingKey)
                return
            }
            defaults.set(max(0, newValue), forKey: serverRemainingKey)
            defaults.set(Date(), forKey: dateKey)
        }
    }

    /// Free scans left: the server's figure when we have one, else the local
    /// estimate against the compiled-in allowance.
    static var remaining: Int {
        serverRemaining ?? max(0, Config.freeScansAllowed - used)
    }

    static var hasRemaining: Bool { remaining > 0 }

    static func increment() { used += 1 }

    // ── When it comes back ───────────────────────────────────────────

    private static let serverResetKey = "snapworth_free_scans_resets_at"

    /// `X-Quota-Resets-At` from the last quota answer: every 402, recorded by
    /// `ScanAPIError.from`, and since 1.13 every free scan and mint as well
    /// (`noteQuotaResponse`). The server sends it on every refusal and nothing
    /// read it, so the spent state could say "Upgrade to Pro" and nothing
    /// about when the free scan returns.
    ///
    /// Before 1.13 it was rarely set: the client stops at zero on the
    /// server's own count, so the request that would be refused is seldom
    /// sent. `nextReset` works without it.
    static var serverResetsAt: Date? {
        get {
            (UserDefaults.standard.object(forKey: serverResetKey) as? Double)
                .map(Date.init(timeIntervalSince1970:))
        }
        set {
            guard let newValue else {
                UserDefaults.standard.removeObject(forKey: serverResetKey)
                return
            }
            UserDefaults.standard.set(newValue.timeIntervalSince1970, forKey: serverResetKey)
        }
    }

    /// When the next free scan comes back: when the count written at
    /// `stamped` stops being today's (`QuotaClock.expiry`), or the server's
    /// word if that is later and still ahead.
    ///
    /// The later of the two, not the server's in preference: the gate on the
    /// Scan tab is `hasRemaining`, which lifts at the clock's expiry, so a
    /// screen naming an earlier time would promise a scan the button still
    /// refuses. When both agree — the zone confirmed and the phone in it —
    /// they are the same midnight.
    ///
    /// The server's figure is rounded to the minute. `quota.py` builds it as
    /// `int(now) + int(seconds to midnight)`, two truncations that land a
    /// second early (the contract fixture reads 23:59:59 UTC), and the screen
    /// shows minutes: unrounded, New York would read "11:59 PM". A figure more
    /// than 50 hours out is not a reset the server can send — a clock that has
    /// jumped, most likely — and is ignored. Fifty, not a day: after a zone
    /// move the server names the first local midnight its carry does not hold
    /// (`_zoned_resets_at`), which is at most the end of the old zone's day
    /// (24h, 25 with DST) and then the next new-zone midnight (25 more).
    /// Capped at 25h, a westward move's later reset was dropped and the
    /// screen promised a scan the server still refused. So is a stamp whose day has
    /// already ended: the count then is not today's, and the next reset is
    /// the one after now.
    ///
    /// Pure apart from its defaults, for the tests.
    static func nextReset(after now: Date = Date(),
                          stamped: Date? = stampedAt,
                          serverSaid: Date? = serverResetsAt,
                          clock: QuotaClock = FreeScanCounter.clock) -> Date {
        var reset = clock.expiry(of: stamped ?? now)
        if reset <= now { reset = clock.expiry(of: now) }
        guard let serverSaid else { return reset }
        let rounded = Date(timeIntervalSince1970:
            (serverSaid.timeIntervalSince1970 / 60).rounded() * 60)
        guard rounded > now, rounded.timeIntervalSince(now) <= 50 * 3600 else { return reset }
        return max(reset, rounded)
    }

    /// The reset as a time of day on the phone's clock — a UTC midnight is
    /// "7:00 PM" in New York and "2:00 AM" in Bucharest, and since 1.13 it is
    /// usually "12:00 AM".
    ///
    /// A time with no date is enough: the reset is nearly always within a
    /// day, so "2:00 AM" means the next one. Takes its zone and locale for
    /// the tests.
    /// The widget's "Scans left" prints the same time, so the formatting
    /// lives in the model both targets compile.
    static func resetClockTime(_ reset: Date, timeZone: TimeZone = .current,
                               locale: Locale = .current) -> String {
        WidgetHaulData.clockTime(reset, timeZone: timeZone, locale: locale)
    }
}
