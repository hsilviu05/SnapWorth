import Photos
import SwiftUI

@MainActor
@Observable
final class ResultViewModel {
    var didCopyListing: Bool = false
    var shareCard: UIImage?

    // ── Snap → Sell ────────────────────────────────────────────────────────────
    /// The region's usual marketplace (`Marketplace.regionDefault`), so a
    /// listing is drafted for where the user most likely sells.
    var selectedMarketplace: Marketplace = Marketplace.regionDefault()
    var generatedListing: GeneratedListing?
    var isGeneratingListing: Bool = false
    var listingError: String?
    var didCopyGenerated: Bool = false
    /// Text to hand the system share sheet, when a listing has been generated.
    var listingShareItems: [Any]?
    /// A subscriber's listing was refused 402 even after their subscription
    /// was re-sent — see `PurchaseService.confirmingSubscription`.
    var showSubscriptionUnconfirmed = false
    /// The listing request. `ListingAPIClient.shared` in the app; a test
    /// replaces it, as it does `scanner`.
    @ObservationIgnored var listingGenerator: (ListingInput, Marketplace) async throws -> GeneratedListing = {
        try await ListingAPIClient.shared.generate($0, marketplace: $1)
    }

    // ── Re-reads: the tag (#88) and the full breakdown (#87) ───────────────
    // Moved out of `ResultView` (#229) so the rules they keep are tested by
    // running them, not by reading the view's source.
    /// One paid re-read at a time; the buttons and every caller check it.
    var isRescanning = false
    var tagError: String?
    /// Success counterpart to `tagError` — see `rescanWithTag`.
    var tagSuccess: String?
    /// Why the full-breakdown re-read failed — see `rereadForFullDetail`.
    var fullDetailError: String?
    /// The paid scan both re-reads make: the stored item photo, and a tag
    /// photo for the tag re-read. `ScanAPIClient.shared` in the app; a test
    /// replaces it.
    @ObservationIgnored var scanner: (UIImage, UIImage?) async throws -> ScanAPIResponse = {
        try await ScanAPIClient.shared.scan(image: $0, tagImage: $1)
    }
    /// The tag re-read of a find that was scanned with a flaw close-up
    /// (1.9.2): the flaw goes again, so the re-read grades the same damage
    /// the first answer did. Marked a re-read for the server, which would
    /// otherwise infer it from the tag alone.
    @ObservationIgnored var extrasScanner: (UIImage, ScanExtraPhotos) async throws -> ScanAPIResponse = {
        try await ScanAPIClient.shared.scan(image: $0, extras: $1, reread: true)
    }

    /// The corrected re-read (1.11): the stored photo, the close-ups kept
    /// with the find, and what the user says the item is. A test replaces it.
    @ObservationIgnored var identityScanner: (UIImage, ScanExtraPhotos, String) async throws -> ScanAPIResponse = {
        try await ScanAPIClient.shared.scan(image: $0, extras: $1, identity: $2)
    }
    /// Why the corrected re-read failed — see `correctIdentity`.
    var identityError: String?
    /// Set when a corrected re-read has replaced the estimate.
    var identitySuccess: String?

    // ── Free fixes in the first week (1.13) ───────────────────────────────
    /// This result's free fix has gone, either used or refused by the
    /// server, so its cards are locked again. The ledger holds the same for
    /// the next time the sheet opens; this is what re-renders this one.
    var freeFixSpent = false
    /// A free fix came back 402: the server would not take it free and the
    /// day's scan was already spent. The sheet opens the scan-limit paywall.
    var freeFixReachedLimit = false

    // ── Listing photo cleanup (#91) ──────────────────────────────────────────
    // The cut-out is kept, not just the export: changing marketplace or
    // backdrop re-composes in a few milliseconds instead of re-running Vision.
    var photoBackdrop: ListingPhotoBackdrop = .white {
        didSet { recomposePhoto() }
    }
    var isCleaningPhoto = false
    /// Set when the photo could not be cleaned; the original is untouched.
    var photoCleanupNote: String?
    var didCopyPhoto = false
    var photoSaveMessage: String?
    @ObservationIgnored private var photoCutOut: ListingPhotoCleanup.CutOut?
    private(set) var cleanedPhoto: UIImage?

    @ObservationIgnored private var resetTask: Task<Void, Never>?
    @ObservationIgnored private var shareCardDebounce: Task<Void, Never>?
    @ObservationIgnored private var copyGeneratedResetTask: Task<Void, Never>?
    @ObservationIgnored private var copyPhotoResetTask: Task<Void, Never>?

    deinit {
        resetTask?.cancel()
        shareCardDebounce?.cancel()
        copyGeneratedResetTask?.cancel()
        copyPhotoResetTask?.cancel()
    }

    // MARK: Re-reads

    /// Whether closing the paywall should re-read the find: bought from "Unlock
    /// why this price" on a fresh result, which is what they paid to see. A
    /// find reopened from My Finds or My Flips is never re-read after a
    /// purchase; its teaser said so, and its panel says why (`FullDetailOffer`).
    ///
    /// The locked Rarity and Era row (1.9.2) sells the same detail, and is
    /// shown only where this re-read can deliver it (`RarityEraRow.content`).
    nonisolated static func rereadsAfterPaywall(trigger: PaywallTrigger, offer: FullDetailOffer) -> Bool {
        (trigger == .valuationDetail || trigger == .rarityEra) && offer == .reread
    }

    /// Re-scan with both photos and replace the estimate in place.
    ///
    /// The item photo is the one already stored on the result, so the user
    /// photographs the label only. A failure leaves the original estimate
    /// exactly as it was and says so — the first answer was paid for and must
    /// not be lost to a second attempt. `onApplied` runs after the new answer
    /// is on `result`, for what only the sheet holds (`valuationDidChange`,
    /// the reveal).
    ///
    /// `freeFixRef` (1.13): the free user's first-week fix of this result.
    /// The server reads the label for it, spends no scan, and answers free
    /// (`ScanAPIResponse.freeFixApplied`), so the Pro checks below are not
    /// this path's. A refusal is what it always was for a free user: the
    /// label unread, the scan spent, and the estimate left as it was.
    func rescanWithTag(_ tagImage: UIImage, photo: UIImage?, result: ScanResult,
                       purchaseService: any PurchaseService,
                       freeFixRef: String? = nil,
                       onApplied: () -> Void) async {
        // The button checks this too, but the button is not the only caller:
        // the tag sheet is. Two re-scans in flight would each spend a scan,
        // the later answer would win, and the first to finish would clear
        // "Re-reading…" while the other was still running.
        guard !isRescanning else { return }
        guard let photo else {
            tagError = String(localized: "The original photo is no longer available for this find.")
            return
        }
        isRescanning = true
        defer { isRescanning = false }
        tagError = nil
        tagSuccess = nil
        // A paid model call, like any scan — see `BackgroundScanActivity`.
        let background = BackgroundScanActivity.begin("Tag re-read")
        defer { background.end() }
        // What `rereadForFullDetail` does, for the same reason. A server that
        // reads this device as free does not refuse the scan: it drops the
        // tag (it reads one for Pro only), answers from the item photo alone
        // off the free allowance, and strips the detail. "Add the tag" is
        // most often tapped straight from its paywall, when the purchase's
        // detached sync has usually not landed yet.
        if !Config.mockScans && freeFixRef == nil {
            switch await purchaseService.resyncEntitlement() {
            case .confirmed:
                break
            case .notSubscribed:
                tagError = String(localized: "That didn't work. Your estimate is unchanged.")
                return
            case .unreachable(let reason, let error):
                Analytics.shared.track(.entitlementSyncFailed(reason: reason))
                Haptics.failure()
                tagError = error.errorDescription
                    ?? String(localized: "That didn't work. Your estimate is unchanged.")
                return
            case .failed(let reason):
                Analytics.shared.track(.entitlementSyncFailed(reason: reason))
                showSubscriptionUnconfirmed = true
                return
            }
        }
        // A flaw close-up kept with the find, decoded from its stored copy
        // like the item photo.
        let storedFlaws = await storedFlaw(of: result)
        do {
            let response = try await FreeFixRequest.$fixOf.withValue(freeFixRef) {
                try await purchaseService.confirmingSubscription {
                    () async throws -> ScanAPIResponse in
                    if let storedFlaws {
                        return try await extrasScanner(photo, ScanExtraPhotos(tag: tagImage, flaws: storedFlaws))
                    }
                    return try await scanner(photo, tagImage)
                }
            }
            if freeFixRef != nil { spendFreeFix(of: result, response: response, kind: .tag) }
            // Served on the free tier all the same: the tag was never read,
            // so this is not the answer the user asked for, and it must not
            // replace the one they have under "Estimate updated". Only a free
            // answer carries the allowance left. A free fix's answer is free
            // and did read the tag, which the server says.
            guard response.freeFixApplied || (response.freeScansRemaining == nil
                  && ValuationDetail(response: response)?.lacksProDetail != true) else {
                Haptics.failure()
                Analytics.shared.track(.tagPhotoAdded(succeeded: false))
                tagError = String(localized: "That didn't work. Your estimate is unchanged.")
                return
            }
            result.applySharpened(response)
            // The label joins the find's photo strip, as one taken at scan
            // time would have.
            var stored = result.extraPhotos ?? StoredExtraPhotos()
            stored.tag = await ScanAPIClient.encodeForStorage(tagImage)
            result.extraPhotosData = stored.encoded()
            onApplied()
            Haptics.success()
            // A haptic is the whole of the feedback a sighted user gets, and
            // the estimate may not visibly move at all — so on success this
            // said nothing, and said nothing at all to VoiceOver. Both are
            // fixed here: a line that persists, and an announcement.
            tagSuccess = String(localized: "Re-read with the tag. Estimate updated.")
            UIAccessibility.post(notification: .announcement, argument: tagSuccess ?? "")
            Analytics.shared.track(.tagPhotoAdded(succeeded: true))
        } catch {
            Haptics.failure()
            Analytics.shared.track(.tagPhotoAdded(succeeded: false))
            if freeFixRef != nil, freeFixRefused(of: result, error: error) { return }
            // A subscriber the server would not recognise: the alert, with
            // Restore and support, rather than a line under a Pro card.
            if AppError.from(error) == .subscriptionUnconfirmed {
                showSubscriptionUnconfirmed = true
                return
            }
            tagError = AppError.from(error).errorDescription
                ?? String(localized: "That didn't work. Your estimate is unchanged.")
        }
    }

    /// "Not this item?": re-reads the stored photo with what the user says
    /// the item is, and replaces the estimate with the answer.
    ///
    /// The tag re-read's rules, for the same reasons: one re-read at a time,
    /// Pro (the entitlement is re-synced first, since this is most often
    /// tapped straight from its paywall), and a free-tier answer — one the
    /// server stripped — is refused rather than shown as the corrected
    /// estimate. The close-ups kept with the find go again, so the re-read
    /// grades what the first one graded.
    ///
    /// The AI's first read is kept in `originalIdentity` before anything is
    /// replaced, once, so it survives a second correction.
    ///
    /// `freeFixRef` (1.13): the free user's first-week fix of this result,
    /// as for the tag. A refusal the server still answered was charged as
    /// a scan and is a real corrected read, so it is applied like any other.
    func correctIdentity(_ identity: String, photo: UIImage?, result: ScanResult,
                         purchaseService: any PurchaseService,
                         via: IdentityCorrectionSource = .typed,
                         freeFixRef: String? = nil,
                         onApplied: () -> Void) async {
        guard !isRescanning else { return }
        let typed = identity.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ScanAPIClient.isSendableDescription(typed) else { return }
        guard let photo else {
            identityError = String(localized: "The original photo is no longer available for this find.")
            return
        }
        isRescanning = true
        defer { isRescanning = false }
        identityError = nil
        identitySuccess = nil
        let background = BackgroundScanActivity.begin("Identity correction")
        defer { background.end() }
        if !Config.mockScans && freeFixRef == nil {
            switch await purchaseService.resyncEntitlement() {
            case .confirmed:
                break
            case .notSubscribed:
                identityError = String(localized: "That didn't work. Your estimate is unchanged.")
                return
            case .unreachable(let reason, let error):
                Analytics.shared.track(.entitlementSyncFailed(reason: reason))
                Haptics.failure()
                identityError = error.errorDescription
                    ?? String(localized: "That didn't work. Your estimate is unchanged.")
                return
            case .failed(let reason):
                Analytics.shared.track(.entitlementSyncFailed(reason: reason))
                showSubscriptionUnconfirmed = true
                return
            }
        }
        let extras = await result.extraPhotos?.images() ?? ScanExtraPhotos.none
        let before = ScanCategory(normalizing: result.category)
        let brandBefore = result.brand
        let likelyBefore = result.currentPriceRange.likely
        func track(_ succeeded: Bool, after: ScanCategory? = nil, brandChanged: Bool = false,
                   valueMove: String = "none") {
            Analytics.shared.track(.identityCorrected(
                succeeded: succeeded, before: before, after: after,
                brandChanged: brandChanged, valueMove: valueMove, via: via))
        }
        do {
            let response = try await FreeFixRequest.$fixOf.withValue(freeFixRef) {
                try await purchaseService.confirmingSubscription {
                    try await identityScanner(photo, extras, typed)
                }
            }
            if freeFixRef != nil {
                spendFreeFix(of: result, response: response,
                             kind: via == .alternative ? .alternative : .name)
            }
            guard freeFixRef != nil || (response.freeScansRemaining == nil
                  && ValuationDetail(response: response)?.lacksProDetail != true) else {
                Haptics.failure()
                track(false)
                identityError = String(localized: "That didn't work. Your estimate is unchanged.")
                return
            }
            if result.originalIdentity == nil {
                result.originalIdentity = SoldListingsSearch.unknownBrands.contains(
                    brandBefore.lowercased()) ? result.itemName : "\(brandBefore) · \(result.itemName)"
            }
            result.applySharpened(response)
            onApplied()
            Haptics.success()
            identitySuccess = String(localized: "Re-valued as you described it. Estimate updated.")
            UIAccessibility.post(notification: .announcement, argument: identitySuccess ?? "")
            let likelyAfter = result.currentPriceRange.likely
            track(true, after: ScanCategory(normalizing: response.category),
                  brandChanged: brandBefore.caseInsensitiveCompare(response.brand) != .orderedSame,
                  valueMove: likelyAfter > likelyBefore ? "up"
                      : likelyAfter < likelyBefore ? "down" : "same")
        } catch {
            Haptics.failure()
            track(false)
            if freeFixRef != nil, freeFixRefused(of: result, error: error) { return }
            if AppError.from(error) == .subscriptionUnconfirmed {
                showSubscriptionUnconfirmed = true
                return
            }
            identityError = AppError.from(error).errorDescription
                ?? String(localized: "That didn't work. Your estimate is unchanged.")
        }
    }

    /// A free fix's answer is in: the fix is gone either way, and a refusal
    /// was charged as the day's scan.
    private func spendFreeFix(of result: ScanResult, response: ScanAPIResponse,
                              kind: FreeFixKind) {
        FreeFixLedger.markUsed(result.id)
        freeFixSpent = true
        if response.freeFixApplied {
            Analytics.shared.track(.freeFixUsed(kind: kind))
        } else {
            FreeScanCounter.used += 1
        }
        FreeScanCounter.serverRemaining = response.freeScansRemaining
    }

    /// A free fix refused with no answer. Out of scans (402) is the server
    /// saying the fix is not free and nothing is left to pay with: the fix
    /// is gone and the sheet shows the scan-limit paywall. True when this
    /// has handled the error.
    private func freeFixRefused(of result: ScanResult, error: Error) -> Bool {
        guard AppError.from(error).isPaywall else { return false }
        FreeFixLedger.markUsed(result.id)
        freeFixSpent = true
        freeFixReachedLimit = true
        return true
    }

    /// The flaw close-up kept with `result`, decoded; nil without one.
    private func storedFlaw(of result: ScanResult) async -> UIImage? {
        guard let extras = result.extraPhotos, extras.flaws != nil else { return nil }
        return await extras.images().flaws
    }

    /// Re-reads the stored photo so a subscriber gets the panel a free scan
    /// was never sent — see `ValuationDetail.lacksProDetail`.
    ///
    /// A fresh result only, like the tag re-read. `FullDetailOffer` decides,
    /// and it is checked here as well as at the button and the paywall's
    /// dismissal, so no path re-prices a find reopened from My Finds or My
    /// Flips.
    ///
    /// The same machinery as the tag re-read, and like it this replaces the
    /// estimate: the ladder has to explain the number beside it, so taking the
    /// new detail and keeping the old range would show a breakdown of a price
    /// the app no longer states.
    func rereadForFullDetail(offer: FullDetailOffer, photo: UIImage?, result: ScanResult,
                             purchaseService: any PurchaseService,
                             onApplied: () -> Void) async {
        guard !isRescanning, offer == .reread else { return }
        guard let photo else {
            fullDetailError = String(localized: "The original photo is no longer available for this find.")
            return
        }
        isRescanning = true
        defer { isRescanning = false }
        fullDetailError = nil
        let background = BackgroundScanActivity.begin("Full breakdown")
        defer { background.end() }
        // A server that still reads this device as free does not refuse the
        // scan — it answers it, off the free allowance, stripped of exactly
        // what this is for. Right after a purchase it usually does: the
        // purchase tells the server in a detached task. So wait for the server
        // to agree first, and do not scan if it will not.
        if !Config.mockScans {
            switch await purchaseService.resyncEntitlement() {
            case .confirmed:
                break
            case .notSubscribed:
                return                  // the panel is back to the teaser
            case .unreachable(let reason, let error):
                // Offline, timed out, rate-limited or down. Unlike a 402's
                // resync, nothing here has shown the network works, and
                // telling someone on a train that Apple and SnapWorth disagree
                // about their subscription is not what happened.
                Analytics.shared.track(.entitlementSyncFailed(reason: reason))
                Haptics.failure()
                fullDetailError = error.errorDescription
                    ?? String(localized: "We couldn't load the full breakdown. Your estimate is unchanged.")
                return
            case .failed(let reason):
                Analytics.shared.track(.entitlementSyncFailed(reason: reason))
                showSubscriptionUnconfirmed = true
                return
            }
        }
        do {
            let response = try await purchaseService.confirmingSubscription {
                try await scanner(photo, nil)
            }
            // Still stripped: applying it would move the estimate and leave
            // the panel as thin as before.
            guard let detail = ValuationDetail(response: response), !detail.lacksProDetail else {
                Haptics.failure()
                fullDetailError = String(localized: "We couldn't load the full breakdown. Your estimate is unchanged.")
                return
            }
            result.applySharpened(response)
            onApplied()
            Haptics.success()
            UIAccessibility.post(notification: .announcement,
                                 argument: String(localized: "Full breakdown loaded."))
        } catch {
            Haptics.failure()
            if AppError.from(error) == .subscriptionUnconfirmed {
                showSubscriptionUnconfirmed = true
                return
            }
            fullDetailError = AppError.from(error).errorDescription
                ?? String(localized: "We couldn't load the full breakdown. Your estimate is unchanged.")
        }
    }

    // MARK: Listing photo cleanup

    var photoCanvas: ListingPhotoCanvas { ListingPhotoCanvas(marketplace: selectedMarketplace) }

    func cleanUpPhoto(_ photo: UIImage, masker: any ForegroundMasking = VisionForegroundMasker()) async {
        guard !isCleaningPhoto else { return }
        isCleaningPhoto = true
        defer { isCleaningPhoto = false }
        photoCleanupNote = nil
        photoSaveMessage = nil

        switch await ListingPhotoCleanup.cutOut(photo, masker: masker) {
        case .success(let cut):
            photoCutOut = cut
            recomposePhoto()
            Analytics.shared.track(.listingPhotoCleaned(marketplace: selectedMarketplace.rawValue))
        case .failure:
            // Never a half-cut item: keep the original and say so.
            photoCutOut = nil
            cleanedPhoto = nil
            photoCleanupNote = String(localized: "Couldn't find a clear item in this photo, so it's left as it was.")
        }
    }

    /// Re-place the kept cut-out for the current marketplace and backdrop.
    func recomposePhoto() {
        guard let photoCutOut else { return }
        cleanedPhoto = ListingPhotoCleanup.compose(photoCutOut, canvas: photoCanvas, backdrop: photoBackdrop)
        photoSaveMessage = nil
    }

    func copyCleanedPhoto() {
        guard let cleanedPhoto else { return }
        UIPasteboard.general.image = cleanedPhoto
        withAnimation { didCopyPhoto = true }
        copyPhotoResetTask?.cancel()
        copyPhotoResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation { didCopyPhoto = false }
        }
    }

    /// Add-only access: SnapWorth never needs to read the library to save.
    func saveCleanedPhoto() async {
        guard let cleanedPhoto else { return }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            photoSaveMessage = String(localized: "SnapWorth can't add to your photos. Allow it in Settings → SnapWorth → Photos.")
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: cleanedPhoto)
            }
            photoSaveMessage = String(localized: "Saved to Photos")
        } catch {
            photoSaveMessage = String(localized: "Couldn't save the photo. Try again.")
        }
    }

    /// Render scale for every share card.
    ///
    /// Fixed at 2, not `max(displayScale, 2)`. The canvas is 540×960pt, so
    /// scale 2 is exactly the 1080×1920px these cards target — the size
    /// Instagram Stories, WhatsApp status and TikTok all want. On a 3× phone
    /// the old expression rendered 1620×2880 instead: an 18.7MB bitmap, on the
    /// main actor, for an image that is downsampled again by every one of those
    /// destinations. Nothing is gained and the hitch is real, so it is capped.
    static let shareCardScale: CGFloat = 2

    func prepareShareCard(result: ScanResult, photo: UIImage?) {
        let view = ShareCardView(result: result, photo: photo)
        let renderer = ImageRenderer(content: view)
        renderer.scale = Self.shareCardScale
        shareCard = renderer.uiImage
    }

    /// The two "Guess the price" cards — the question with the estimate
    /// covered, and the reveal. Rendered on demand when the game opens; the
    /// standard card above stays the one prepared eagerly for the toolbar.
    func renderGuessCards(result: ScanResult, photo: UIImage?) -> (guess: UIImage?, reveal: UIImage?) {
        func render(_ style: GuessCardStyle) -> UIImage? {
            let renderer = ImageRenderer(content: GuessShareCardView(result: result, photo: photo, style: style))
            renderer.scale = Self.shareCardScale
            return renderer.uiImage
        }
        return (render(.guess), render(.reveal))
    }

    func scheduleShareCardUpdate(result: ScanResult, photo: UIImage?) {
        shareCardDebounce?.cancel()
        shareCardDebounce = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            prepareShareCard(result: result, photo: photo)
        }
    }

    // ── Snap → Sell actions ─────────────────────────────────────────────────

    /// Switches the target marketplace. Clears any listing generated for the
    /// previous one so the user never sees eBay copy under a Vinted tab.
    func selectMarketplace(_ marketplace: Marketplace) {
        guard marketplace != selectedMarketplace else { return }
        selectedMarketplace = marketplace
        generatedListing = nil
        listingError = nil
        // Depop is 4:5 and the rest square; the kept cut-out re-places in ms.
        recomposePhoto()
    }

    /// Generates a marketplace listing for the current condition + marketplace.
    /// On failure sets `listingError` (the UI shows a retry) — never a blank listing.
    func generateListing(result: ScanResult, purchaseService: any PurchaseService) async {
        guard !isGeneratingListing else { return }
        isGeneratingListing = true
        listingError = nil
        defer { isGeneratingListing = false }

        // Snapshot the model here, on the MainActor, before anything crosses to
        // the actor. `ListingAPIClient` used to take the `ScanResult` itself
        // and read its SwiftData-backed properties on a cooperative-pool
        // thread while the main thread was free to mutate the same object —
        // see `ListingInput`.
        let input = ListingInput(result: result, condition: result.condition)
        // The request is identified by what it was written for: the
        // marketplace, and the whole of `input` — the item and the price it
        // quotes. Neither chip is disabled while this runs — only the
        // Generate button is — and neither is a re-read, and all of them
        // clear the listing on the way out, `selectMarketplace` here and
        // `valuationDidChange` in the view. So the user could tap Vinted, see
        // the eBay draft correctly disappear, and then watch it reinstate
        // itself when the in-flight response landed: eBay's voice under the
        // Vinted chip, at eBay's Ask and Floor, behind an "Open eBay" button.
        // The backend tailors both voice and price per marketplace, so this is
        // not a cosmetic mismatch.
        //
        // The condition alone used to stand for the valuation, which a re-read
        // (`rescanWithTag`, `rereadForFullDetail`) does not change: it
        // replaces the name and the range and keeps the condition. A listing
        // requested while one was running landed after it and was installed
        // with the old name and the old Ask and Floor, under the new estimate.
        let requested = selectedMarketplace

        do {
            // /listing is Pro-only, and a subscriber the server has not heard
            // about gets its 402 — which read, in red under the Pro badge,
            // "This is a Pro feature" to someone paying for Pro.
            let listing = try await purchaseService.confirmingSubscription {
                try await listingGenerator(input, requested)
            }
            // Stale: the user moved on and has already seen this cleared, so
            // drop it rather than put it back. The `defer` above still resets
            // `isGeneratingListing`, which brings the Generate button back for
            // the new selection — and a listing nobody is shown is not a
            // generated listing, so the event below is skipped with it.
            guard requested == selectedMarketplace,
                  input == ListingInput(result: result, condition: result.condition) else { return }
            generatedListing = listing
            // Fired on success, not on attempt. Previously this ran before the
            // network call, so every timeout and failure counted as a generated
            // listing — inflating the headline adoption metric for a brand-new
            // feature with exactly the cases where it didn't work.
            Analytics.shared.track(.listingGenerated(marketplace: requested.rawValue))
            // A listing the user has seen is the feature used: no trial tip
            // about it, and the trial's first listing counted.
            TrialTip.markOpened(.listing)
            TrialActivation.reportUse(.listing)
        } catch {
            // Same test on the failure path: a retry banner for a request the
            // user has already navigated away from is noise, and it would sit
            // under a chip whose own draft is perfectly fine.
            guard requested == selectedMarketplace,
                  input == ListingInput(result: result, condition: result.condition) else { return }
            generatedListing = nil
            if AppError.from(error) == .subscriptionUnconfirmed {
                // Its own alert, with Restore and support; the Generate
                // button stays for a retry.
                showSubscriptionUnconfirmed = true
                return
            }
            listingError = AppError.from(error).errorDescription
        }
    }

    func copyGeneratedListing() {
        guard let listing = generatedListing else { return }
        UIPasteboard.general.string = listing.shareText
        Analytics.shared.track(.listingCopied(marketplace: listing.marketplace.rawValue))
        withAnimation { didCopyGenerated = true }

        copyGeneratedResetTask?.cancel()
        copyGeneratedResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation { didCopyGenerated = false }
        }
    }

    func shareGeneratedListing() {
        guard let listing = generatedListing else { return }
        listingShareItems = [listing.shareText]
    }

    /// Opens the marketplace so the user can paste the copied listing. Prefers a
    /// real app URL scheme (foregrounds the installed app), else the public
    /// "create listing" web page. Never auto-posts — see `Marketplace.webSellURL`.
    func openMarketplace(_ marketplace: Marketplace) {
        Analytics.shared.track(.marketplaceOpened(marketplace: marketplace.rawValue))
        marketplace.openSellPage()
    }

    /// What "Copy listing draft" puts on the clipboard.
    ///
    /// The condition line is the grade the user picked, once they have picked
    /// one. The scan's notes describe what the photo seemed to show, so a
    /// seller who corrected "Used" to "New" was still pasting the model's
    /// scuffs into a public listing.
    static func listingDraftText(for result: ScanResult) -> String {
        let condition = result.conditionRaw == nil
            ? result.conditionNotes
            : result.condition.listingPhrase
        return """
        \(result.listingTitle)

        \(result.listingDescription)

        Asking: \(result.formattedRange)
        Condition: \(condition)
        """
    }

    func copyListing(result: ScanResult) {
        UIPasteboard.general.string = Self.listingDraftText(for: result)
        Analytics.shared.track(.listingCopied(marketplace: "draft"))

        withAnimation { didCopyListing = true }

        resetTask?.cancel()
        resetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation { didCopyListing = false }
        }
    }
}

extension Marketplace {
    /// Opens the marketplace so the user can paste a copied listing. Prefers a
    /// real app URL scheme (foregrounds the installed app), else the public
    /// "create listing" web page. Never auto-posts — see `webSellURL`.
    ///
    /// Here rather than on `ResultViewModel` because the haul summary (#93)
    /// opens the same page for a batch of drafts, with no result to hang it on.
    @MainActor
    func openSellPage() {
        if let scheme = appURLScheme, UIApplication.shared.canOpenURL(scheme) {
            UIApplication.shared.open(scheme)
        } else {
            UIApplication.shared.open(webSellURL)
        }
    }
}
