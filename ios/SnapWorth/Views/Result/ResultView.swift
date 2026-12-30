import PhotosUI
import SwiftData
import SwiftUI

struct ResultView: View {
    let result: ScanResult
    let purchaseService: any PurchaseService
    var onDismiss: () -> Void
    /// Whether this result reached SwiftData. Defaults to true so call sites
    /// showing an already-persisted find (My Finds) are unaffected.
    var didSave: Bool = true
    /// Whether this is a valuation the user has just produced, rather than one
    /// they are re-opening from My Finds or the ledger.
    ///
    /// Defaults to false, following `didSave` above: this view serves all three
    /// call sites, and `scan_result_shown` is a funnel event. Left ungated it
    /// would fire every time somebody browsed their own library, and the
    /// first-run number it feeds would be worthless.
    ///
    /// Deliberately not `coverPrice`, which is true in exactly the same cases
    /// today. That one is a presentation choice — whether to play the guess
    /// moment — and the day someone decides a fresh scan should show its number
    /// straight away, the funnel would go quiet with nothing to say it had.
    /// One is what the screen does; this is what happened.
    ///
    /// It also decides whether this sheet may rewrite the valuation. Both
    /// re-reads, "Add the tag" and "Show the full breakdown", replace the
    /// estimate, the name and the listing draft, so both are offered on a
    /// fresh result only (`addTagRow`, `FullDetailOffer`). The tag re-read
    /// was gated on `coverPrice`, and would have gone from fresh results the
    /// day the cover did, for the same reason as the funnel.
    ///
    /// A rare find's full result is fresh too, and offers both. It does not
    /// send `scan_result_shown`, though: its reveal has already put this
    /// valuation on screen and reported it (see `RareFindRevealView.play()`),
    /// and a second event would count it twice — see `priceAlreadyShown`.
    var isFreshScan: Bool = false

    /// The result was made from a photo. False for "Type it instead": there
    /// is no photo to re-read, so neither re-read is offered.
    var hasPhoto: Bool = true


    @State private var vm = ResultViewModel()
    /// "Where did you hear about SnapWorth?" is up — see `HeardAboutQuestion`.
    @State private var asksHeardAbout = false
    @State private var photo: UIImage?
    /// The close-ups kept with the find (1.9.2), decoded for the strip.
    @State private var extraImages: [(kind: ExtraPhotoKind, image: UIImage)] = []
    /// A label photo came with the scan itself, rather than from this
    /// sheet's tag re-read — see `offersTagReread`.
    @State private var tagTakenWithScan: Bool
    @State private var paidPriceText: String
    @State private var soldPriceText: String
    @State private var feesText: String
    @State private var shippingText: String
    @FocusState private var focusedField: Field?
    @State private var showShareSheet = false
    @State private var showShareChoice = false
    @State private var showTagCamera = false
    @State private var showLegitCheck = false
    /// What the share sheet carries: the result card, or the guess story pair.
    @State private var shareItems: [Any] = []
    @State private var showPaywall = false
    /// Which locked surface opened the paywall.
    ///
    /// One sheet serves every entry point here, and it used to hard-code a
    /// single trigger — so an impression from any other surface was attributed
    /// to that one, and so was every purchase that followed it. `PaywallView`
    /// already fires `paywallViewed` from its own `onAppear`, so the tracking
    /// call that used to sit in each button was a *second* event for the same
    /// open: the funnel counted every paywall twice.
    @State private var paywallTrigger: PaywallTrigger = .snapSell
    @State private var showListingShare = false
    /// The sold flip's figures, in a sheet of their own (`SaleDetailsSheet`)
    /// rather than growing the Track card by 450pt.
    @State private var showSaleDetails = false
    /// "Improve the estimate" is open — see the `.onChange(of: priceCovered)`
    /// that sets it.
    @State private var improveExpanded = false
    /// Whether this is the first fresh result's Pro moment
    /// (`FirstResultOffer`), which the Pro card carries in 1.12. Decided as
    /// it opens, because the card marks the offer seen as it appears and
    /// the moment must not end under the user when it does.
    @State private var offersFirstResultCard: Bool

    /// Which money field has the keyboard. Internal: the ledger cards
    /// (`FlipLedgerSection.swift`) take a binding to the sheet's focus.
    enum Field { case paid, sold, fees, shipping, guess }

    // ── Guess before the estimate ─────────────────────────────────────────────
    @AppStorage(GuessFirst.key) private var guessFirst = GuessFirst.defaultOn
    @AppStorage(TagTip.preferenceKey) private var tagTipsOn = true
    @Environment(\.modelContext) private var modelContext
    /// Per result: a fresh sheet starts covered when the preference is on.
    @State private var priceRevealed = false
    /// The find was already a sale at a profit when this sheet opened.
    @State private var soldAtProfitOnOpen: Bool
    /// The sale's rating request has been made from this sheet.
    @State private var askedForSaleReview = false
    /// Pro when this sheet opened, so a subscription started from it can be
    /// told apart from one the user already had.
    @State private var wasProOnOpen: Bool?
    /// The rating request for a subscription started here has been made.
    @State private var askedForSubscribedReview = false
    @State private var quickGuessText = ""
    /// The range the guess was scored against, captured at the reveal — see
    /// `ResultValueCard.revealedRange`.
    @State private var revealedRange: (low: Double, high: Double)?

    private var isPro: Bool { purchaseService.isSubscribed }

    /// The free first-week fix of this result, while it is open (1.13): a
    /// free user, a scan made in their first week, the server's reference,
    /// and not yet spent. Nil is Pro gating exactly as before.
    /// `vm.freeFixSpent` is read so the cards lock again the moment the fix
    /// is gone; the ledger keeps that for the next opening.
    private var freeFixRef: String? {
        guard !vm.freeFixSpent, isFreshScan, hasPhoto else { return nil }
        let entry = FreeFixLedger.entry(for: result.id)
        guard FreeFixWeek.isOffered(isPro: isPro, installedAt: FreeFixWeek.installedAt(),
                                    scannedAt: result.timestamp, now: Date(),
                                    entry: entry) else { return nil }
        return entry?.ref
    }

    /// Only a *fresh* scan starts with its value covered. Reopening the same
    /// find from My Finds or My Flips shows the number straight away — the
    /// guess is a once-per-find moment, not a toll on every visit.
    private let coverPrice: Bool

    /// See `init`'s `priceAlreadyShown`.
    private let priceAlreadyShown: Bool

    /// - Parameter priceAlreadyShown: the user has seen this estimate before
    ///   this sheet opened — the rare-find reveal shows it first. The guess
    ///   cover then starts lifted, and `scan_result_shown`, which the screen
    ///   that showed it first has sent, is not sent again. Nothing else
    ///   `coverPrice` or `isFreshScan` decides changes: "Sharpen this
    ///   estimate", the tag re-read, the full breakdown and the rating request
    ///   are all still there.
    init(result: ScanResult,
         purchaseService: any PurchaseService,
         onDismiss: @escaping () -> Void,
         didSave: Bool = true,
         coverPrice: Bool = false,
         priceAlreadyShown: Bool = false,
         isFreshScan: Bool = false,
         hasPhoto: Bool = true) {
        self.result = result
        self.purchaseService = purchaseService
        self.onDismiss = onDismiss
        self.didSave = didSave
        self.coverPrice = coverPrice
        self.isFreshScan = isFreshScan
        self.hasPhoto = hasPhoto
        self.priceAlreadyShown = priceAlreadyShown
        _priceRevealed = State(initialValue: priceAlreadyShown)
        // A parent can rebuild this view after its find is gone; `body` then
        // only closes the sheet, and nothing here reads the deleted model.
        let gone = Self.findWasDeleted(result, didSave: didSave)
        _paidPriceText = State(initialValue: gone ? "" : Self.moneyField(result.paidPrice))
        _soldPriceText = State(initialValue: gone ? "" : Self.moneyField(result.soldPrice))
        _feesText      = State(initialValue: gone ? "" : Self.moneyField(result.feesEstimate))
        _shippingText  = State(initialValue: gone ? "" : Self.moneyField(result.shippingCost))
        _soldAtProfitOnOpen = State(initialValue: gone ? true : Self.isSaleAtProfit(result))
        // From the stored blob, not from the decoded strip: that waited on
        // the JPEG decode in `.task`, and "Sharpen this estimate" showed until
        // it finished on a scan that already had its label photo (I2). Read
        // only where the answer matters, so a reopened find never decodes it.
        _tagTakenWithScan = State(initialValue: !gone && isFreshScan && hasPhoto
                                  && result.extraPhotos?.tag != nil)
        _offersFirstResultCard = State(initialValue: FirstResultOffer.isOffered(
            isPro: purchaseService.isSubscribed, isFreshScan: isFreshScan,
            alreadySeen: UserDefaults.standard.bool(forKey: FirstResultOffer.seenKey)))
    }

    /// The find was deleted while this sheet still held it.
    ///
    /// SwiftData traps on reading a deleted model's photo: 1.5.3 (23) crashed
    /// in `ScanResult.imageData`'s getter, read by the `.task` below on a find
    /// that was no longer in the store (Organizer, 2026-10-20). A deleted and
    /// saved model has no context. A result that was never stored has none
    /// either and is safe to read — the failed-save and fallback-store sheets
    /// show one, with `didSave` false — so the context only counts for a
    /// result that was saved.
    static func findWasDeleted(_ result: ScanResult, didSave: Bool) -> Bool {
        result.isDeleted || (didSave && result.modelContext == nil)
    }

    private var findWasDeleted: Bool {
        Self.findWasDeleted(result, didSave: didSave)
    }

    /// Formats a stored amount for an editable field ("" when unset).
    private static func moneyField(_ value: Double?) -> String {
        guard let value else { return "" }
        let fmt = value.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f" : "%.2f"
        return String(format: fmt, value)
    }

    var body: some View {
        // Nothing on the sheet reads a deleted find: it closes instead.
        if findWasDeleted {
            Color.snapBackground
                .ignoresSafeArea()
                .onAppear(perform: onDismiss)
        } else {
            sheetContent
        }
    }

    // MARK: - The sheet, in layers
    //
    // One expression for the whole sheet — the scroll, its toolbar and two
    // dozen modifiers — sat at the edge of what the type checker would take
    // in time (the same trouble `ScanView` had with `resultSheet`). Each layer
    // below is its own property, so each is checked on its own.

    private var sheetContent: some View {
        withPresentations
    }

    /// The navigation stack: the page and its toolbar.
    private var navigation: some View {
        NavigationStack {
            page
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar { toolbarContent }
        }
    }

    /// The page: the hero photo, then the cards.
    private var page: some View {
        // Read outside the `ignoresSafeArea` below, which zeroes the insets
        // for everything inside it.
        GeometryReader { outer in
            let sideInsets = outer.safeAreaInsets
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 0) {
                        // The full width, side insets included. iPhone Duo's
                        // displays (iOS 27.1) keep the clock and camera in a
                        // column down the right edge, and the system moves
                        // this page's Share and Done buttons into it; with the
                        // photo stopping at that inset, the buttons sat on a
                        // bare beige strip beside a photo cut off short. Now
                        // the photo runs under them, as it runs under the
                        // buttons at the top of every other iPhone.
                        ResultHeroPhoto(result: result, photo: photo, width: geo.size.width,
                                        height: min(360, geo.size.height * 0.5),
                                        extras: extraImages)

                        // The cards stay clear of that column: full width,
                        // the buttons sat on the value card's corner.
                        cards
                            .padding(.horizontal, 20)
                            .padding(.leading, sideInsets.leading)
                            .padding(.trailing, sideInsets.trailing)
                    }
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
            .background(Color.snapBackground)
            .ignoresSafeArea(edges: [.top, .horizontal])
        }
    }

    /// The cards, in the 1.12 order: the value, the next step, the estimate's
    /// corrections, then Pro (one offer for a free user, the tools for a
    /// subscriber).
    ///
    /// Padding, not `offset`, pulls the first card up over the photo. Offset
    /// moves pixels and not the layout frame, so the stack went on reserving
    /// the original slot and every gap below had to be hand-corrected for it
    /// (the old Condition card carried a -8 or a 12 depending on the cover).
    /// A negative top padding takes the 28pt out of the layout itself, and
    /// the stack's own spacing is then the same 12pt between every card.
    private var cards: some View {
        VStack(spacing: 12) {
            if !didSave {
                saveFailedBanner
            }

            ResultValueCard(result: result, covered: priceCovered,
                            revealed: $priceRevealed, guessText: $quickGuessText,
                            revealedRange: $revealedRange, focus: $focusedField,
                            rarityEra: rarityEraContent,
                            onUnlockRarityEra: { openPaywall(.rarityEra) },
                            hasPhoto: hasPhoto,
                            nextStep: NotSureNextStep.choose(hasPhoto: hasPhoto,
                                                             offersTagReread: offersTagReread,
                                                             isPro: isPro,
                                                             freeFix: freeFixRef != nil),
                            isRereading: vm.isRescanning,
                            onAddLabelPhoto: {
                                // As "Sharpen this estimate" does for a subscriber.
                                vm.tagError = nil
                                showTagCamera = true
                            })

            nextStepCard

            improveCard

            // The ladder would give the covered number away, and so would a
            // tip ("at least double what you paid"); the Pro offer waits with
            // them, so the guess moment has nothing selling beside it.
            if !priceCovered {
                proSection
            }

            if asksHeardAbout {
                HeardAboutCard(onSkip: {
                    withAnimation(.easeInOut(duration: 0.25)) { asksHeardAbout = false }
                })
            }

            footer
                .padding(.top, 8)
                .padding(.bottom, 40)
        }
        .padding(.top, -28)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            shareButton
        }
        ToolbarItem(placement: .navigationBarTrailing) {
            Button(action: onDismiss) {
                circleButton(icon: "xmark")
            }
            .accessibilityLabel("Done")
            .accessibilityHint("Closes this result and returns to the camera")
        }
        // Keyboard toolbar must live in the SAME .toolbar block as the
        // nav items — a second, separate .toolbar can be dropped by
        // SwiftUI, leaving the decimal pad with no way to dismiss.
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { focusedField = nil }
                .font(.dmSans(15, weight: .semibold))
                .foregroundStyle(Color.snapTerracottaText)
        }
    }

    private var shareButton: some View {
        Button {
            guard vm.shareCard != nil else { return }
            Analytics.shared.track(.shareCardOpened)
            showShareChoice = true
        } label: {
            circleButton(icon: "square.and.arrow.up")
        }
        .disabled(vm.shareCard == nil)
        .accessibilityLabel("Share")
        .accessibilityHint(vm.shareCard == nil
            ? String(localized: "Share card is still being prepared")
            : String(localized: "Share this find as a card, or as a guess-the-price story"))
        .confirmationDialog("Share", isPresented: $showShareChoice, titleVisibility: .hidden) {
            Button("Result card") {
                if let card = vm.shareCard {
                    shareItems = ShareCardLink.items([card], kind: .result)
                    showShareSheet = true
                }
            }
            Button("Guess-the-price story (question, then reveal)") {
                let cards = vm.renderGuessCards(result: result, photo: photo)
                shareItems = ShareCardLink.items([cards.guess, cards.reveal].compactMap { $0 },
                                                 kind: .guess)
                guard !shareItems.isEmpty else { return }
                Analytics.shared.track(.guessCardShared(style: "pair"))
                showShareSheet = true
            }
        }
    }

    /// The sheet's lifetime: what it reports, loads and asks as it opens,
    /// reveals and closes.
    private var withLifecycle: some View {
        navigation
        .onAppear {
            if wasProOnOpen == nil { wasProOnOpen = isPro }
        }
        // Shared sale outcomes (#224): once, as the sheet closes. Off, `sync`
        // sends nothing, except the delete of a record whose sale was
        // un-marked.
        .onDisappear {
            // A deleted find's shared sale is withdrawn by the delete itself
            // (`ScanRepository.delete`).
            guard !findWasDeleted else { return }
            let result = result
            Task { await SaleSharing.shared.sync(result) }
        }
        .task(id: result.id) {
            // Keyed on `result.id`, so this is once per valuation shown rather
            // than once per redraw. `scan_completed` fires when the response
            // lands; persistence, image encoding and sheet presentation all sit
            // between that and the user actually seeing a number.
            //
            // `isFirstRun()` rather than `isFirstScan()`: the tally has
            // already been recorded by the time this view appears, so the first
            // valuation reads 1, not 0. Correct under either ordering.
            //
            // Not after a rare-find reveal, which sent it when it put this
            // valuation on screen (`priceAlreadyShown`).
            if reportsScanResultShown {
                Analytics.shared.track(.scanResultShown(isFirst: ScanTally.isFirstRun()))
            }
            guard !findWasDeleted else { return }
            if let data = result.imageData {
                photo = await Task.detached(priority: .userInitiated) {
                    UIImage(data: data)
                }.value
            }
            // The decode awaited: the find may have gone meanwhile.
            guard !findWasDeleted else { return }
            vm.prepareShareCard(result: result, photo: photo)
            // `tagTakenWithScan` is not set from this any more: it waited on
            // the JPEG decode, and "Sharpen this estimate" showed until then
            // on a scan that already had its label photo. See `init`.
            await loadExtraPhotos()
        }
        // "Improve the estimate" is open while the price is covered, where
        // the condition is the one thing to do besides guessing, and folds
        // away at the reveal, when the number and the next step matter more.
        .onChange(of: priceCovered, initial: true) { _, covered in
            improveExpanded = covered
        }
        // The attribution question, on one of the first four results once
        // the number is showing. Not beside the first result's Pro offer,
        // for the reason the review prompt below is not: one ask per screen.
        // And not where the rating request is due: a rating moves the store
        // page and search rank, this question only informs, so the rating
        // goes first and the question takes a later result (1.12.1).
        // Only ever raised here; the card's skip takes it down.
        .onChange(of: priceCovered, initial: true) { _, covered in
            guard !asksHeardAbout, isFreshScan, !covered,
                  !(offersFirstResultCard && !isPro),
                  HeardAboutQuestion.isDue() else { return }
            guard !(Self.asksForReview(isFreshScan: isFreshScan, priceCovered: covered,
                                       confidence: result.confidence,
                                       isCovered: isCoveredByAnotherScreen)
                    && ReviewPrompt.wouldRequest()) else { return }
            asksHeardAbout = true
        }
        // The rating request waits for the number. Keyed on the cover, so it
        // runs when a fresh sheet opens uncovered (guess-first off) and again
        // at the reveal; a sheet dismissed inside the pause cancels it rather
        // than prompting over the camera.
        //
        // Checked again after the pause: the paywall, a share sheet or the tag
        // camera opened inside it covers the result without cancelling this
        // task, and the system prompt would land on top of that screen.
        .task(id: priceCovered) {
            // Not on the result that offers Pro: one ask per screen, and
            // Apple's prompt landed on top of the card.
            guard !(offersFirstResultCard && !isPro) else { return }
            guard Self.asksForReview(isFreshScan: isFreshScan, priceCovered: priceCovered,
                                     confidence: result.confidence,
                                     isCovered: isCoveredByAnotherScreen) else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, !isCoveredByAnotherScreen else { return }
            // "Where did you hear…" stays down on a result where this is due
            // (see above), so it no longer holds the request back.
            ReviewPrompt.requestIfDue(.estimate)
        }
        // Pro started from this result (1.12.1): once the paywall has closed
        // and the result is what is on screen again, the new subscriber has
        // just chosen to pay for what they see. The free first result never
        // asks (its Pro card), so for someone who subscribes from it this is
        // the first moment that can.
        .task(id: asksForSubscribedReview) {
            guard asksForSubscribedReview else { return }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, asksForSubscribedReview else { return }
            askedForSubscribedReview = true
            ReviewPrompt.requestIfDue(.subscribed)
        }
        // A flip saved as sold at a profit (#413): the profit row is the
        // payoff on screen. Asked once the typing is over, so the prompt never
        // lands on a half-typed sold price, and only for a sale that became
        // profitable in this sheet, not every time an old one is reopened.
        // The sale's own sheet counts as covering the result
        // (`isCoveredByAnotherScreen`), so this waits for it to close.
        .task(id: asksForSaleReview) {
            guard asksForSaleReview else { return }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, asksForSaleReview else { return }
            askedForSaleReview = true
            ReviewPrompt.requestIfDue(.soldAtProfit)
        }
    }

    /// The ledger fields, parsed into the find as they are typed.
    ///
    /// `Double(newValue)` here discarded every comma-decimal amount — see
    /// `MoneyInput`. Clearing the field still clears the stored value; a
    /// half-typed or unparseable one now leaves the last good value alone
    /// instead of writing nil on the way through.
    ///
    /// `SaleCurrency.pin` first, before the amount lands: the currency the
    /// field was showing becomes this flip's, so a later change of region
    /// cannot relabel it (and an amount with no currency reads as dollars).
    private var withLedgerSync: some View {
        withLifecycle
        .onChange(of: paidPriceText) { _, newValue in
            SaleCurrency.pin(result)
            if newValue.isEmpty { result.paidPrice = nil }
            else if let parsed = MoneyInput.parse(newValue) { result.paidPrice = parsed }
            vm.scheduleShareCardUpdate(result: result, photo: photo)
            ledgerDidChange()
        }
        .onChange(of: soldPriceText) { _, newValue in
            SaleCurrency.pin(result)
            if newValue.isEmpty { result.soldPrice = nil }
            else if let parsed = MoneyInput.parse(newValue) { result.soldPrice = parsed }
            ledgerDidChange()
        }
        .onChange(of: feesText) { _, newValue in
            SaleCurrency.pin(result)
            if newValue.isEmpty { result.feesEstimate = nil }
            else if let parsed = MoneyInput.parse(newValue) { result.feesEstimate = parsed }
            ledgerDidChange()
        }
        .onChange(of: shippingText) { _, newValue in
            SaleCurrency.pin(result)
            if newValue.isEmpty { result.shippingCost = nil }
            else if let parsed = MoneyInput.parse(newValue) { result.shippingCost = parsed }
            ledgerDidChange()
        }
        // The Currency menu, and `SaleCurrency.pin`. The cached share card
        // prints the paid price in this currency and shows a find multiple
        // only for dollars, and the widget's month profit is per currency;
        // both kept the old currency until something else re-rendered them.
        .onChange(of: result.saleCurrency) { _, _ in
            vm.scheduleShareCardUpdate(result: result, photo: photo)
            ledgerDidChange()
        }
        // A free fix the server would not take, with no scan left to pay
        // for it: the scan-limit paywall, as a scan with none left gets.
        .onChange(of: vm.freeFixReachedLimit) { _, reached in
            guard reached else { return }
            vm.freeFixReachedLimit = false
            openPaywall(.scanLimit)
        }
    }

    /// Everything this sheet presents over the result.
    private var withPresentations: some View {
        withLedgerSync
        .fullScreenCover(isPresented: $showTagCamera) {
            TagCameraSheet { image in
                showTagCamera = false
                if let image { rescan(withTag: image) }
            }
        }
        .fullScreenCover(isPresented: $showLegitCheck) {
            LegitCheckFlow(result: result, onRead: { read in
                // Kept on the find as soon as it arrives, so closing the
                // sheet at once does not lose it. The share card does not
                // read it (`ScanResult.legitCheckData`), so nothing there
                // needs re-rendering.
                result.legitCheckData = read.encoded()
                try? modelContext.save()
            }, onClose: { showLegitCheck = false })
        }
        .sheet(isPresented: $showShareSheet) {
            if !shareItems.isEmpty {
                ActivityShareSheet(items: shareItems) { activityType in
                    Analytics.shared.track(.shareCardShared(activityType: activityType))
                }
            }
        }
        .sheet(isPresented: $showListingShare) {
            if let items = vm.listingShareItems {
                ActivityShareSheet(items: items) { _ in
                    if let marketplace = vm.generatedListing?.marketplace {
                        Analytics.shared.track(.listingShared(marketplace: marketplace.rawValue))
                    }
                }
            }
        }
        .sheet(isPresented: $showPaywall, onDismiss: paywallDidClose) {
            PaywallView(purchaseService: purchaseService, trigger: paywallTrigger,
                        pitch: paywallPitch(for: paywallTrigger))
        }
        .subscriptionUnconfirmedAlert(isPresented: $vm.showSubscriptionUnconfirmed,
                                      purchaseService: purchaseService)
    }

    /// Bought from "Why this price" (now a row of the Pro card) on a fresh
    /// result: that is what they paid to see, and this find was saved
    /// without it. A find reopened from My Finds or My Flips is not re-read
    /// after a purchase either; its panel says why (`FullDetailOffer`).
    ///
    /// The first result's Pro card opens the paywall as `.firstResult`, for
    /// its own row in the counters, and lists "Why this price" for this find
    /// among what Pro does with it; a purchase from it is re-read on the same
    /// terms, or the first thing it promised would not be on the sheet.
    private func paywallDidClose() {
        let fromFirstResultCard = paywallTrigger == .firstResult && proOfferShowsBreakdown
        if ResultViewModel.rereadsAfterPaywall(trigger: paywallTrigger, offer: fullDetailOffer)
            || (fromFirstResultCard && fullDetailOffer == .reread) {
            rereadForFullDetail()
        }
    }

    // MARK: - Save failed (U3)

    /// Under the photo rather than in the footer: a find that will not be
    /// kept is the one thing about this result the user must not scroll past.
    /// The footer keeps "Saved to My Finds" for the usual case.
    private var saveFailedBanner: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.snapTerracottaText)
                .accessibilityHidden(true)
            Text("Couldn't save to My Finds — this result won't be kept")
                .font(.dmSans(14, weight: .semibold))
                .foregroundStyle(Color.snapEspresso)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.snapTerracotta.opacity(0.5), lineWidth: 1)
        )
        .shadow(color: Color.snapCardShadow.opacity(0.12), radius: 16, x: 0, y: 6)
        .accessibilityElement(children: .combine)
        // Above the estimate for VoiceOver too, which reads the value first.
        .accessibilitySortPriority(101)
    }

    // MARK: - Next step

    /// The free next step — the listing draft, and copying it — and the
    /// ledger: what it is now (scanned, owned, listed, sold) and what was paid.
    /// A subscriber's marketplace tools fold under the draft.
    ///
    /// The draft waits for the reveal: "Copy listing" puts `Asking: $45–$90`
    /// on the clipboard, and a generated Snap → Sell listing shows Ask and
    /// Floor, both derived from the same range. Leaving them up while the
    /// value card still reads "$ ? ? ?" ends the guess before Reveal is ever
    /// tapped.
    private var nextStepCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            if showsListingStep {
                ListingStepSection(result: result, vm: vm, isPro: isPro,
                                   purchaseService: purchaseService, photo: photo,
                                   onShareListing: { showListingShare = true })
                Divider()
            }
            FlipTrackSection(result: result, paidPriceText: $paidPriceText,
                             soldPriceText: $soldPriceText, feesText: $feesText,
                             shippingText: $shippingText, focus: $focusedField,
                             showsSaleDetails: $showSaleDetails,
                             onLedgerChange: ledgerDidChange)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .snapCard()
    }

    private var showsListingStep: Bool {
        guard !priceCovered else { return false }
        let hasDraft = !result.listingTitle.isEmpty || !result.listingDescription.isEmpty
        return hasDraft || isPro
    }

    // MARK: - Improve the estimate

    /// Everything that corrects the estimate, in one card: the condition (one
    /// heading, where there were two cards called "Condition"), what a photo
    /// can't show, the AI's own notes, the tag photo and the wrong-item fix.
    /// Open while the price is covered, folded after the reveal
    /// (`improveExpanded`).
    private var improveCard: some View {
        DisclosureGroup(isExpanded: $improveExpanded) {
            improveContent
                .padding(.top, 16)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text("Improve the estimate")
                    .font(.fraunces(20, weight: .bold, relativeTo: .title3))
                    .foregroundStyle(Color.snapEspresso)
                Text("Condition, flaws, a tag photo, or the wrong item")
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .tint(Color.snapTerracottaText)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .snapCard()
    }

    private var improveContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Condition")
                .snapSectionHeader()
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 8) {
                ForEach(Condition.allCases) { condition in
                    conditionChip(condition)
                }
            }
            // Read as one control ("Condition, Like New") rather than four
            // unrelated buttons.
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Condition")
            .accessibilityValue(result.condition.label)

            conditionIssues

            // The AI's notes on the condition. They had a card of their own,
            // also headed "Condition", further down the sheet.
            if !result.conditionNotes.isEmpty {
                Text(result.conditionNotes)
                    .font(.snapBody)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Both re-reads replace the estimate, so they wait for it to be
            // seen, as they did as cards of their own.
            if !priceCovered && (offersTagReread || offersIdentityFix) {
                Divider()
                if freeFixRef != nil { FreeFixNote() }
                addTagRow
                fixItemRow
            }
        }
    }

    // MARK: - Pro

    /// A free user's one Pro offer, or a subscriber's tools.
    @ViewBuilder
    private var proSection: some View {
        if isPro {
            whyThisPriceCard
            proToolsCard
        } else {
            proOfferCard
            // A lapsed subscriber's legit read is theirs to keep reading.
            if result.legitRead != nil {
                proToolsCard
            }
        }
    }

    /// "Do more with this find" (1.12): one card in place of seven teasers,
    /// each of which had its own PRO badge and its own paywall button.
    ///
    /// On the first fresh result it is also what `FirstResultOfferCard` was:
    /// it marks the offer seen as it appears, opens the paywall as
    /// `.firstResult`, and keeps the heard-about question and the rating
    /// request off this screen (`offersFirstResultCard`).
    private var proOfferCard: some View {
        ProOfferCard(rows: ProOfferCard.rows(for: result, showsBreakdown: proOfferShowsBreakdown,
                                             showsAskTag: tagTipsOn),
                     trialDuration: proTrialDuration,
                     trigger: proOfferTrigger,
                     askTag: tagTipsOn && AskTagLink.isOffered(isPro: false, result: result)
                        ? result : nil,
                     onPaywall: openPaywall)
            .onAppear {
                if offersFirstResultCard {
                    UserDefaults.standard.set(true, forKey: FirstResultOffer.seenKey)
                }
            }
    }

    /// Whether the Pro card lists "Why this price". Not on a free user's thin
    /// find reopened from My Finds or My Flips: nothing re-reads it, so
    /// buying would not show this find's breakdown (`FullDetailOffer`).
    private var proOfferShowsBreakdown: Bool {
        result.valuationDetail != nil && fullDetailOffer != .teaserNewScansOnly
    }

    /// Which surface the Pro card's button reports. The first result keeps
    /// its own row in the counters; otherwise the breakdown, which is the
    /// card's first row and what a purchase re-reads the find for, or the
    /// listings where there is no breakdown to sell.
    private var proOfferTrigger: PaywallTrigger {
        if offersFirstResultCard { return .firstResult }
        return result.valuationDetail != nil ? .valuationDetail : .snapSell
    }

    /// The trial's length when StoreKit says this account can take it, for
    /// "Try Pro free for 3 days". `introductoryOffer` is nil unless the
    /// account is eligible, and "free" needs `isFree` (`PaywallCopy`).
    private var proTrialDuration: String? {
        guard let offer = purchaseService.pricing[Config.yearlyProductID]?.introductoryOffer,
              offer.isFree else { return nil }
        return PaywallCopy.duration(offer)
    }

    /// A subscriber's tools, compact: the legit check and Tag's tips.
    @ViewBuilder
    private var proToolsCard: some View {
        let showsLegit = LegitCheckCard.isOffered(for: result)
        let showsTips = isPro && tagTipsOn
        if showsLegit || showsTips {
            VStack(alignment: .leading, spacing: 16) {
                if showsLegit {
                    LegitCheckSection(result: result, isPro: isPro,
                                      onStart: { showLegitCheck = true },
                                      onPaywall: openPaywall)
                }
                if showsLegit && showsTips {
                    Divider()
                }
                if showsTips {
                    TagTipsSection(result: result, onPaywall: openPaywall)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .snapCard()
        }
    }

    // MARK: - Condition

    /// "What a photo can't show" (1.11): stains and smells, damage, missing
    /// pieces. Each tick lowers the condition a grade from the AI's read
    /// (`ScanResult.setConditionIssue`), and the estimate moves with it.
    private var conditionIssues: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("What a photo can't show")
                .font(.dmSans(13, weight: .semibold))
                .foregroundStyle(Color.snapEspresso)
                .padding(.top, 4)
            ForEach(ConditionIssue.allCases) { issue in
                conditionIssueRow(issue)
            }
        }
    }

    private func conditionIssueRow(_ issue: ConditionIssue) -> some View {
        let ticked = result.conditionIssues.contains(issue)
        return Button {
            Haptics.selection()
            result.setConditionIssue(issue, present: !ticked)
            valuationDidChange()
            Analytics.shared.track(.conditionIssueMarked(issue: issue, present: !ticked))
            UIAccessibility.post(
                notification: .announcement,
                argument: priceCovered
                    ? result.condition.label
                    : String(localized: "\(result.condition.label). Estimate \(result.formattedRange)")
            )
        } label: {
            HStack(spacing: 10) {
                Image(systemName: ticked ? "checkmark.square.fill" : "square")
                    .snapSymbol(18)
                    .foregroundStyle(ticked ? Color.snapTerracottaText : Color.snapWarmGray)
                    .accessibilityHidden(true)
                Text(issue.label)
                    .font(.snapBody)
                    .foregroundStyle(Color.snapEspresso)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .snapHitTarget()
        .accessibilityLabel(issue.label)
        .accessibilityHint("Lowers the condition a step and re-prices the estimate")
        .accessibilityAddTraits(ticked ? [.isButton, .isSelected] : .isButton)
    }

    private func conditionChip(_ condition: Condition) -> some View {
        let selected = result.condition == condition
        return Button {
            Haptics.selection()
            // A hand-picked grade replaces the boxes. Left ticked, unticking
            // one later re-derived the grade from the AI's read and silently
            // dropped this choice.
            result.conditionIssues = []
            result.condition = condition
            valuationDidChange()
            // Selection re-prices the estimate; announce the new value so a
            // VoiceOver user learns the outcome without hunting for it.
            UIAccessibility.post(
                notification: .announcement,
                argument: priceCovered
                    ? condition.label
                    : String(localized: "\(condition.label). Estimate \(result.formattedRange)")
            )
        } label: {
            Text(condition.label)
                .font(.dmSans(13, weight: .semibold))
                .foregroundStyle(selected ? Color.snapOnAccent : Color.snapWarmGray)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(selected ? Color.snapTerracottaFill : Color.clear)
                .clipShape(Capsule())
                // Selection is carried by a border weight as well as fill
                // colour, so it survives Differentiate Without Color.
                .overlay(Capsule().strokeBorder(
                    selected ? Color.snapTerracotta : Color.snapBorder,
                    lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .snapHitTarget()
        .accessibilityLabel(condition.label)
        .accessibilityHint("Re-prices the estimate for this condition")
        // `.isSelected` is what makes VoiceOver say "selected" — colour alone
        // conveys nothing to it.
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private func circleButton(icon: String) -> some View {
        if #available(iOS 26, *) {
            // iOS 26 already sets every toolbar item on Liquid Glass. A
            // material circle inside it drew a bubble within a bubble.
            Image(systemName: icon)
                .snapSymbol(14, weight: .semibold)
                .foregroundStyle(.primary)
        } else {
            legacyCircleButton(icon: icon)
        }
    }

    private func legacyCircleButton(icon: String) -> some View {
        Image(systemName: icon)
            .snapSymbol(14, weight: .semibold)
            .foregroundStyle(Color.snapEspresso)
            // 36pt was below Apple's 44pt minimum touch target (HIG). The
            // visible circle stays 36 so the toolbar look is unchanged; the
            // tappable area is expanded around it.
            .frame(width: 36, height: 36)
            .background(.ultraThinMaterial)
            .clipShape(Circle())
            .snapHitTarget()
    }

    // MARK: - Guess cover

    /// Whether the value is still under its cover.
    private var priceCovered: Bool { coverPrice && guessFirst && !priceRevealed }

    // MARK: - Add the tag (#88)

    /// "Sharpen this estimate" (`AddTagCard`), a row of "Improve the estimate".
    ///
    /// Offered on a fresh result only (`isFreshScan` marks one): re-pricing a
    /// find from My Finds weeks later would rewrite a number the user has
    /// already acted on. The full-breakdown re-read keeps the same rule
    /// (`FullDetailOffer`). This was gated on `coverPrice`, which is true in
    /// the same cases today but says whether to play the guess moment, not
    /// whether the valuation is new — see `isFreshScan`.
    @ViewBuilder
    private var addTagRow: some View {
        if offersTagReread {
            AddTagCard(vm: vm, isPro: isPro, freeFix: freeFixRef != nil,
                       onAddTag: { showTagCamera = true },
                       onPaywall: openPaywall)
        }
    }

    // MARK: - Not this item? (1.11)

    /// On the same terms as the tag re-read: a fresh result with its photo.
    /// A find reopened weeks later is not re-priced from here.
    var offersIdentityFix: Bool { isFreshScan && hasPhoto }

    @ViewBuilder
    private var fixItemRow: some View {
        if offersIdentityFix {
            FixItemCard(vm: vm, isPro: isPro, freeFix: freeFixRef != nil,
                        alternatives: result.valuationDetail?.alternativeIdentities ?? [],
                        onCorrect: { correctIdentity($0) },
                        onChooseAlternative: { correctIdentity($0, via: .alternative) },
                        onPaywall: openPaywall)
        }
    }

    /// The corrected re-read; the work and its rules are
    /// `ResultViewModel.correctIdentity`.
    private func correctIdentity(_ identity: String, via: IdentityCorrectionSource = .typed) {
        Task {
            await vm.correctIdentity(identity, photo: photo, result: result,
                                     purchaseService: purchaseService, via: via,
                                     freeFixRef: freeFixRef) {
                valuationDidChange()
                priceRevealed = true
            }
        }
    }

    private func openPaywall(_ trigger: PaywallTrigger) {
        paywallTrigger = trigger
        showPaywall = true
    }

    /// Everything that has to follow a change to this item's valuation.
    ///
    /// There are exactly three ways a saved item's value moves without a row
    /// being inserted or deleted: the condition chips, the tag re-read, and
    /// the full-breakdown re-read (`rereadForFullDetail`). The chip did four of
    /// these things and the tag re-read did one, so a re-read that
    /// tripled an estimate left behind a Home Screen widget and a thrift-run
    /// Live Activity still totalling the old number, a cached share card that
    /// would post the old number, and a generated listing priced for it. The
    /// comment on the chip asserted a condition change was "the only way that
    /// moves" — the re-read was the second, and shipped later.
    ///
    /// One function rather than a second copy of the list: the next path that
    /// moves a value will have the same four obligations, and the way this went
    /// wrong was a list that had to be remembered. The model-layer half — the
    /// value history, the widgets, the Live Activity — is
    /// `ScanRepository.valuationDidChange`, so a path outside this screen
    /// makes the same call; what is left here is what only this screen holds.
    private func valuationDidChange() {
        ScanRepository(context: modelContext).valuationDidChange(result)
        // The share card is an eagerly rendered bitmap, so it holds the old
        // item name and the old range until something re-renders it.
        vm.scheduleShareCardUpdate(result: result, photo: photo)
        // A listing is written for one condition and one estimate. Keeping it
        // would show marketplace copy quoting a price the app no longer states
        // — the same reason `selectMarketplace` clears it.
        vm.generatedListing = nil
        vm.listingError = nil
    }

    /// Everything that has to follow a change to this item's ledger figures.
    ///
    /// `WidgetDataStore.writeHaul` computes the Pro widget's month-to-date line
    /// from status, sold date and realized profit — sold price less paid price
    /// less fees — and this sheet is the app's only ledger editor. Only
    /// `valuationDidChange` was resyncing, so a user who marked a find sold and
    /// typed what it went for was left with "This month: $0 from 0 flips" on
    /// the Home Screen until they happened to scan or delete something, which
    /// is the next thing that touches the widget.
    ///
    /// Every ledger edit calls it: the status chips, the three amounts, the
    /// sold date (the other half of the month filter) and the currency (the
    /// month profit is printed per currency). The last two were missed, and
    /// left the widget on the old month or the old currency.
    ///
    /// Deliberately *not* `valuationDidChange`: the estimate itself has not
    /// moved, so there is no new portfolio point to record — and throwing away
    /// a generated listing because the user typed a purchase price would
    /// destroy work they are in the middle of using.
    private func ledgerDidChange() {
        ScanRepository(context: modelContext).refreshWidget()
    }

    /// The tag re-read; the work and its rules are
    /// `ResultViewModel.rescanWithTag` (#229).
    private func rescan(withTag tagImage: UIImage) {
        Task {
            await vm.rescanWithTag(tagImage, photo: photo, result: result,
                                   purchaseService: purchaseService,
                                   freeFixRef: freeFixRef) {
                valuationDidChange()
                priceRevealed = true          // the user has seen the first number already
            }
            // The label joins the strip once the re-read has kept it.
            await loadExtraPhotos()
        }
    }

    /// Decodes the find's close-ups for the strip, off the main actor. Read
    /// here, once, rather than from `body`: the blob holds JPEGs.
    private func loadExtraPhotos() async {
        guard !findWasDeleted, let stored = result.extraPhotos else {
            extraImages = []
            return
        }
        let decoded = await stored.decodedForDisplay()
        guard !findWasDeleted else { return }
        extraImages = decoded
    }

    /// The Rarity and Era row under the estimate (1.9.2).
    var rarityEraContent: RarityEraRow.Content? {
        RarityEraRow.content(isPro: isPro, isFreshScan: isFreshScan, hasPhoto: hasPhoto,
                             detail: result.valuationDetail)
    }

    // MARK: - Why this price (#87)

    /// "Why this price" (`WhyThisPriceCard`), a subscriber's, when the scan
    /// came with a panel. A free user meets it as the first row of the Pro
    /// card (`proOfferCard`) instead of a blurred teaser of its own.
    @ViewBuilder
    private var whyThisPriceCard: some View {
        if let detail = result.valuationDetail {
            WhyThisPriceCard(result: result, detail: detail,
                             offer: fullDetailOffer, vm: vm,
                             onReread: rereadForFullDetail)
        }
    }

    /// What "Why this price" says about a thin panel, to a subscriber under it
    /// and to a free user in the teaser — see `FullDetailOffer`. Internal
    /// rather than private so a test can build this sheet the way each call
    /// site does and read the answer.
    var fullDetailOffer: FullDetailOffer {
        // A typed item reads as one reopened: its breakdown cannot be re-read
        // from a photo it never had.
        FullDetailOffer(isPro: isPro, isFreshScan: isFreshScan && hasPhoto,
                        detail: result.valuationDetail)
    }

    /// Whether this sheet reports `scan_result_shown`: a fresh scan, whose
    /// price nothing has reported already (a rare find's reveal shows it and
    /// reports it first). Browsing My Finds or My Flips is not a scan.
    var reportsScanResultShown: Bool { isFreshScan && !priceAlreadyShown }

    /// The tag re-read is offered on a fresh result only, on the same signal
    /// as the full-breakdown re-read (`FullDetailOffer`), so the two cannot
    /// come apart the day either changes.
    ///
    /// Not when a label photo came with the scan (1.9.2): the re-read would
    /// ask for what the estimate already read. One added here by the re-read
    /// keeps the card, which carries the re-read's outcome.
    var offersTagReread: Bool { isFreshScan && hasPhoto && !tagTakenWithScan }

    /// Whether to ask for a rating once this result is on screen: a fresh
    /// scan, after the price has been uncovered (never while a guess is
    /// still hiding it), and not on an estimate too weak to be pleased by.
    /// `isCovered`: something is presented over the result (see
    /// `isCoveredByAnotherScreen`), so the result is not what the user sees.
    static func asksForReview(isFreshScan: Bool, priceCovered: Bool, confidence: String,
                              isCovered: Bool = false) -> Bool {
        isFreshScan && !priceCovered && !isCovered
            && ReviewPrompt.isWorthAskingAbout(confidence: confidence)
    }

    /// Sold, with a profit above zero. A sale with no paid price has no
    /// profit to be pleased by, and is not one.
    static func isSaleAtProfit(_ result: ScanResult) -> Bool {
        guard let profit = result.realizedProfit else { return false }
        return profit > 0
    }

    /// Whether to ask for a rating for a sale (#413): it became a sale at a
    /// profit while this sheet was open, nothing is being typed, nothing
    /// covers the result, and it has not already asked. Pure, for the tests.
    static func asksForSaleReview(soldAtProfitOnOpen: Bool, isSaleAtProfit: Bool,
                                  isEditing: Bool, isCovered: Bool, alreadyAsked: Bool) -> Bool {
        !soldAtProfitOnOpen && isSaleAtProfit && !isEditing && !isCovered && !alreadyAsked
    }

    private var asksForSaleReview: Bool {
        !findWasDeleted && Self.asksForSaleReview(
            soldAtProfitOnOpen: soldAtProfitOnOpen, isSaleAtProfit: Self.isSaleAtProfit(result),
            isEditing: focusedField != nil, isCovered: isCoveredByAnotherScreen,
            alreadyAsked: askedForSaleReview)
    }

    /// Subscribed from this sheet, and nothing covers the result any more.
    private var asksForSubscribedReview: Bool {
        isPro && wasProOnOpen == false && !askedForSubscribedReview && !isCoveredByAnotherScreen
    }

    /// Every screen, sheet or dialog this view presents over the result.
    var isCoveredByAnotherScreen: Bool {
        showPaywall || showShareSheet || showListingShare || showShareChoice
            || showTagCamera || showLegitCheck || showSaleDetails
            || vm.showSubscriptionUnconfirmed
    }

    /// What the paywall opened from this result leads with.
    ///
    /// The trigger's pitch, except "See why this price" on a thin find
    /// reopened from My Finds or My Flips. Nothing re-reads that find, so
    /// buying brings "Scanned before Pro" and not its breakdown, and its
    /// teaser has just said so: "Upgrade to Pro", and "This find keeps the
    /// summary it was saved with" (`WhyThisPriceCard`). A headline that
    /// takes that back one tap later, on the screen that takes the money, is
    /// the claim the teaser was reworded to stop making. Its paywall leads
    /// with the offer instead, over the usual list, whose breakdown row
    /// describes what Pro does on any new scan.
    ///
    /// `.scannedBeforePro` too, because it is what the same find becomes once
    /// the purchase lands: the sheet is rebuilt while the paywall is still on
    /// screen, and the headline must not change to the promise on the way out.
    /// Only the copy changes; the trigger stays `.valuationDetail`, so the
    /// events still report the gate. Internal, like `fullDetailOffer`, so a
    /// test can build the sheet the way My Finds does and read the answer.
    func paywallPitch(for trigger: PaywallTrigger) -> PaywallCopy.Pitch? {
        guard trigger == .valuationDetail else { return PaywallCopy.pitch(for: trigger) }
        switch fullDetailOffer {
        case .none, .reread:
            return PaywallCopy.pitch(for: trigger)
        case .teaserNewScansOnly, .scannedBeforePro:
            return nil
        }
    }

    /// The full-breakdown re-read; the work and its rules are
    /// `ResultViewModel.rereadForFullDetail` (#229).
    private func rereadForFullDetail() {
        Task {
            await vm.rereadForFullDetail(offer: fullDetailOffer, photo: photo, result: result,
                                         purchaseService: purchaseService) {
                valuationDidChange()
                priceRevealed = true
            }
        }
    }

    // MARK: - Footer

    /// "Saved to My Finds" on the usual result. A failed save is said at the
    /// top of the sheet instead (`saveFailedBanner`).
    private var footer: some View {
        VStack(spacing: 12) {
            if didSave {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.snapSageText)
                    Text("Saved to My Finds")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }

            Text("SnapWorth")
                .font(.fraunces(13, weight: .bold))
                .foregroundStyle(Color.snapWarmGray)
                .kerning(0.5)
        }
    }
}
