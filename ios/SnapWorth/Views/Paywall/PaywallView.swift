import SwiftUI

struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var vm = PaywallViewModel()
    @State private var showPrivacy = false
    @State private var showTerms = false
    @State private var isReloadingPricing = false
    /// Referrals (#97): the entry is hidden unless the server has them on.
    @State private var referralsEnabled = false
    @State private var showRedeemInvite = false
    /// The trial's reminder can arrive, or iOS has yet to be asked. False
    /// until read, so the timeline never promises one it then takes back.
    @State private var canRemindOfTrialEnd = false
    /// "See everything in Pro": the Free vs Pro table over the paywall.
    @State private var showComparison = false
    /// "You're in", over the paywall once a purchase made here completes
    /// (`ProWelcomeView`). It only delays the dismiss: its button and a
    /// swipe both close the sheet, so whatever the presenter does on
    /// dismiss — a scan held at the scan limit resuming, Haul opening — runs
    /// exactly as when the purchase closed the sheet itself.
    @State private var showsWelcome = false
    /// The trial's end as the welcome states it; nil for a paid start.
    @State private var welcomeTrialEnd: Date?
    /// True only once iOS has said notifications are allowed and the warning
    /// is still ahead, so the welcome never promises a reminder that cannot
    /// arrive. Read after `allowTrialReminder`, which may ask.
    @State private var welcomePromisesReminder = false
    /// At the accessibility sizes the purchase bar scrolls with the page
    /// rather than sitting over it.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The service's pricing as this view last read it — what the body draws.
    ///
    /// The body used to read `purchaseService.pricing` and `.pricingFailed`
    /// directly, and an `any PurchaseService` held in a `let` registers no
    /// dependency on the service's `@Published` properties (the same reason
    /// `isPro` is threaded down as a value — see `SnapWorthApp`). A fetch
    /// that landed while the sheet was open was never drawn: a paywall opened
    /// during the launch fetch stayed on redacted cards, "Loading plans…" and
    /// a disabled CTA, and one opened after a failed fetch kept "Couldn't load
    /// plans" over prices a retry had loaded. Seeded at init so a sheet opened
    /// after the fetch draws its prices on the first frame, and re-read by
    /// `syncPricing()` after every reload.
    @State private var shownPricing: [String: PlanPricing]
    @State private var shownPricingFailed: Bool
    let purchaseService: any PurchaseService
    /// What surfaced this paywall — attributed to `paywall_viewed`,
    /// `paywall_dismissed` and the three purchase events.
    let trigger: PaywallTrigger
    /// What the header and the top of the list lead with, or nil for the
    /// offer as the headline over the list in its usual order.
    ///
    /// The trigger's own pitch (`PaywallCopy.pitch(for:)`) unless the caller
    /// passes one. A caller does when the trigger's pitch would promise what
    /// buying there does not deliver — see `ResultView.paywallPitch(for:)`.
    /// The trigger is still what the events report, so a paywall that leads
    /// with the offer is counted at the gate it opened from.
    let pitch: PaywallCopy.Pitch?

    init(purchaseService: any PurchaseService, trigger: PaywallTrigger = .upgradeButton) {
        self.init(purchaseService: purchaseService, trigger: trigger,
                  pitch: PaywallCopy.pitch(for: trigger))
    }

    init(purchaseService: any PurchaseService, trigger: PaywallTrigger,
         pitch: PaywallCopy.Pitch?) {
        self.purchaseService = purchaseService
        self.trigger = trigger
        self.pitch = pitch
        _shownPricing = State(initialValue: purchaseService.pricing)
        _shownPricingFailed = State(initialValue: purchaseService.pricingFailed)
    }

    var body: some View {
        // Derived once per render and handed to the parts below, which used to
        // be one long scroll and are now the scroll plus a sticky purchase bar.
        let isYearly = vm.selectedProductID == Config.yearlyProductID
        let yearly = pricing(Config.yearlyProductID)
        let monthly = pricing(Config.monthlyProductID)
        let selected = isYearly ? yearly : monthly
        // Only promise an offer when StoreKit says one exists —
        // and only call it free when StoreKit says it is.
        let offer = yearly.introductoryOffer

        ZStack(alignment: .topTrailing) {
            ScrollView {
                VStack(spacing: 0) {
                    // ── Header ─────────────────────────────────────────────
                    // No icon above it any more (1.12): the 44 pt sparkle and
                    // its 56 pt of padding pushed the plans and the button
                    // below the fold. The top padding only clears the ✕.
                    VStack(spacing: 12) {
                        Text(PaywallCopy.headline(pitch: pitch, isYearly: isYearly, offer: offer))
                            .font(.fraunces(32, weight: .bold, relativeTo: .largeTitle))
                            .foregroundStyle(Color.snapEspresso)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .snapAnimation(.easeInOut(duration: 0.2), value: isYearly)
                            .accessibilityAddTraits(.isHeader)

                        // The terms line (1.13): "1 week free, then
                        // $39.99/year" with the trial selected, the plan's
                        // price otherwise. Body size and espresso rather than
                        // a grey caption, because it states the amount that
                        // will be billed (guideline 3.1.2(c)).
                        Text(PaywallCopy.subheadline(pitch: pitch, isYearly: isYearly,
                                                     price: selected.displayPrice,
                                                     offer: offer))
                            .font(.snapBodyMedium)
                            .foregroundStyle(Color.snapEspresso)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .snapAnimation(.easeInOut(duration: 0.2), value: isYearly)

                        // The free alternative, said on the paywall that the
                        // spent allowance opened: when the scan is back, and
                        // the streak a return keeps going. Read at render, so
                        // it is never shown to someone with a scan left.
                        if PaywallCopy.showsFreeScanReturn(for: trigger,
                                                           remaining: FreeScanCounter.remaining) {
                            Text(PaywallCopy.freeScanReturn(resetsAt: FreeScanCounter.nextReset(),
                                                            streak: ScanStreak.current()))
                                .font(.snapCaption)
                                .foregroundStyle(Color.snapWarmGray)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.snapBorder.opacity(0.5))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 60)
                    .padding(.bottom, 24)
                    // One header stop: the offer and its price read together.
                    .accessibilityElement(children: .combine)
                    .accessibilitySortPriority(100)

                    // ── Plan cards ─────────────────────────────────────────
                    // Each a placeholder until StoreKit returns its plan, per
                    // card, not across both: a fetch that returns one plan and
                    // not the other should show the real price it has rather
                    // than hide it behind a placeholder, and must never show a
                    // placeholder that reads like a price it doesn't have.
                    //
                    // A placeholder also cannot be tapped (`PlanCard.isLoaded`).
                    // A tap on the grey card moved the selection to a product
                    // StoreKit never returned, which drives three derived
                    // values wrong at once: the CTA goes inert, `pricing(_:)`
                    // falls back to a "—" placeholder, and the subheadline
                    // reads "Loading plans…" forever with nothing loading.
                    // `reconcileSelection` runs only from `.task` and the
                    // retry, so it cannot undo it — the paywall could not be
                    // bought from at all, and the way out was guessing that
                    // tapping the other card back repairs the screen.
                    // One layout for both cards: each deciding alone put
                    // Yearly side by side and Monthly stacked at 393pt. The
                    // pair stacks when either card cannot sit side by side.
                    ViewThatFits(in: .horizontal) {
                        planCards(yearly: yearly, monthly: monthly, stacked: false)
                        planCards(yearly: yearly, monthly: monthly, stacked: true)
                    }
                    .padding(.horizontal, 20)

                    // ── The free trial, by date ────────────────────────────
                    // 18 of the 29 trials cancelled by December 2026 were
                    // cancelled on the day they started, which is what people
                    // do when they expect to be charged without warning.
                    if isYearly, let offer {
                        let steps = PaywallCopy.trialSteps(offer: offer,
                                                           price: yearly.displayPrice,
                                                           canRemind: canRemindOfTrialEnd)
                        if !steps.isEmpty {
                            TrialTimeline(steps: steps)
                                .padding(.horizontal, 20)
                                .padding(.top, 20)
                        }
                    }

                    // ── Benefits ───────────────────────────────────────────
                    // Every row below is a real gate — one of the places that
                    // actually presents this paywall (see `PaywallTrigger`).
                    // "Full scan history" used to head the list and is not
                    // gated at all: HistoryView's grid has no `isPro` check.
                    //
                    // Four rows, not ten (1.12): the one the user reached for
                    // and the next three. The rest are a tap away in the
                    // Free vs Pro table, which lists every one.
                    let shown = PaywallCopy.leadBenefits(pitch: pitch, goal: UserGoal.current())
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(shown, id: \.text) { benefit in
                            BenefitRow(icon: benefit.icon, text: benefit.text)
                        }
                        // Said wherever "Unlimited scans" is sold. The table
                        // carries it too, for when the row is not one of these.
                        if PaywallCopy.showsFairUse(shown) {
                            Text(PaywallCopy.fairUse)
                                .font(.snapCaption)
                                .foregroundStyle(Color.snapWarmGray)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(20)
                    .snapCard()
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("What's included")

                    Button("See everything in Pro") { showComparison = true }
                        .font(.snapLabel)
                        .foregroundStyle(Color.snapTerracottaText)
                        .snapHitTarget()
                        .padding(.top, 8)
                        .padding(.bottom, 16)

                    // At the accessibility sizes the bar would cover most of
                    // the screen, so it scrolls with the page instead — every
                    // word of it still readable, and still right under the
                    // plans it is about.
                    if dynamicTypeSize.isAccessibilitySize {
                        purchaseBar(isYearly: isYearly, offer: offer)
                    }
                }
            }
            .background(Color.snapBackground)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 0) {
                        Divider().overlay(Color.snapBorder)
                        purchaseBar(isYearly: isYearly, offer: offer)
                    }
                    .background(Color.snapBackground)
                }
            }

            // ── Close button ───────────────────────────────────────────────
            if vm.showCloseButton {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .snapSymbol(14, weight: .semibold)
                        .foregroundStyle(Color.snapWarmGray)
                        .padding(10)
                        .background(Color.snapBorder)
                        .clipShape(Circle())
                }
                .snapHitTarget()
                .padding(.top, 12)
                .padding(.trailing, 16)
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
                .accessibilityLabel("Close")
                .accessibilityHint("Dismisses this offer")
                // Escape route must be reachable first, not after the whole
                // marketing page.
                .accessibilitySortPriority(200)
            }
        }
        .snapAnimation(.spring(duration: 0.3), value: vm.showCloseButton)
        // Before the overlay, so only the paywall under it leaves VoiceOver's
        // order and the welcome is what it reads.
        .accessibilityHidden(showsWelcome)
        .overlay {
            if showsWelcome {
                ProWelcomeView(trialEnd: welcomeTrialEnd,
                               promisesReminder: welcomePromisesReminder) { dismiss() }
                    .transition(.opacity)
            }
        }
        .snapAnimation(.easeInOut(duration: 0.25), value: showsWelcome)
        .task {
            // Self-heal a failed initial product fetch: the paywall is the only
            // place pricing matters, so retry on presentation rather than
            // leaving the user with an inert "—".
            if !purchaseService.isPricingLoaded || purchaseService.pricing.isEmpty {
                await purchaseService.reloadProducts()
            }
            // Unconditionally: a fetch can also land between init and here.
            // The reload above joins the launch fetch if it is still in
            // flight, so this runs exactly when its prices arrive.
            syncPricing()
            // The default selection is yearly. If that is the plan StoreKit
            // didn't return, leaving it selected means a disabled CTA over
            // "Loading plans…" with a perfectly purchasable monthly card
            // sitting right there unselected.
            vm.reconcileSelection(with: shownPricing)
        }
        .onAppear {
            vm.didAppear(trigger: trigger)
            PaywallViewClient.report(trigger)
        }
        .onDisappear { vm.didDisappear(trigger: trigger) }
        .onChange(of: vm.isPurchaseComplete) { _, complete in
            guard complete else { return }
            // A restore closes at once, as it always has: that user already
            // knows what Pro does. A purchase stays on the welcome until it
            // is closed.
            guard vm.completedByPurchase else {
                dismiss()
                return
            }
            welcomeTrialEnd = purchaseService.trialEndDate
            showsWelcome = true
            Analytics.shared.track(.proWelcomeShown(isTrial: welcomeTrialEnd != nil))
        }
        .sheet(isPresented: $showPrivacy) {
            NavigationStack { PrivacyPolicyView() }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showTerms) {
            NavigationStack { TermsOfServiceView() }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showRedeemInvite) {
            RedeemInviteView()
        }
        // The full Free vs Pro table, over the paywall. Its button comes back
        // here rather than opening a second paywall (`Source.paywall`).
        .sheet(isPresented: $showComparison) {
            PlanComparisonView(purchaseService: purchaseService, source: .paywall)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .task { referralsEnabled = await ReferralAPIClient.shared.status().enabled }
        .task {
            let manager = NotificationManager.shared
            let status = await manager.authorizationStatus()
            canRemindOfTrialEnd = manager.isEnabled(.trial) && status != .denied
        }
    }

    // ── Purchase bar ───────────────────────────────────────────────────────
    //
    // Sticky at the bottom (1.12), so the button is on screen however far the
    // page is scrolled — it used to sit ~1,050 pt down, under ten benefits.
    // Guideline 3.1.2 wants the renewal terms next to the buy button, so they
    // come with it, unabridged. Restore and the invite code were two ghost
    // buttons nearly as heavy as the CTA; they are text links beside the
    // Terms and Privacy links now. The pending, pricing and error messages
    // live here too, because this is where the tap that causes them is.
    @ViewBuilder
    private func purchaseBar(isYearly: Bool, offer: IntroOffer?) -> some View {
        VStack(spacing: 10) {
            // ── Deferred purchase (Ask to Buy / SCA) ───────────────────────
            // Not red: nothing failed, and nothing is owed.
            if let pending = vm.pendingMessage {
                Text(pending)
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // ── Pricing unavailable ────────────────────────────────────────
            // The fetch didn't come back with every plan. Without this
            // the cards read "—" forever and the CTA sat there inert
            // with nothing said; the retry was reachable only by
            // dismissing and reopening the sheet. It no longer requires
            // a *total* failure: one plan missing is enough to strand a
            // user on it, because the missing one may be the selected
            // one.
            if shownPricingFailed {
                VStack(spacing: 8) {
                    Text(PaywallCopy.pricingProblem(
                        hasSomePricing: !shownPricing.isEmpty))
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    GhostButton(title: "Try again", isLoading: isReloadingPricing) {
                        Task {
                            isReloadingPricing = true
                            await purchaseService.reloadProducts()
                            syncPricing()
                            vm.reconcileSelection(with: shownPricing)
                            isReloadingPricing = false
                        }
                    }
                    .disabled(isReloadingPricing)
                }
            }

            // ── Error ──────────────────────────────────────────────────────
            if let error = vm.errorMessage {
                Text(error)
                    .font(.snapCaption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // 11 pt, from 10: the smallest the app sets anything, and still
            // the full text — not a summary of it.
            Text("Subscription automatically renews unless cancelled at least 24 hours before the end of the current period. Your Apple ID account will be charged for renewal within 24 hours prior to the end of the current period. Manage or cancel anytime in your Apple ID Account Settings. Any unused portion of a free trial will be forfeited upon purchase.")
                .font(.dmSans(11, relativeTo: .caption2))
                .foregroundStyle(Color.snapWarmGray)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            // ── CTA ────────────────────────────────────────────────────────
            PrimaryButton(
                // `ctaTitle` returns copy that is already translated, so this is a
                // key that will not be found — and `LocalizedStringKey` falls back to
                // showing the string it was built from, which is what we want.
                title: LocalizedStringKey(PaywallCopy.ctaTitle(isYearly: isYearly, offer: offer)),
                isLoading: vm.isPurchasing
            ) {
                Task {
                    await vm.purchase(service: purchaseService, trigger: trigger)
                    // A trial just started, and this screen said a reminder
                    // comes before the charge: ask iOS, if it still can be.
                    if vm.isPurchaseComplete, let trialEnd = purchaseService.trialEndDate {
                        let manager = NotificationManager.shared
                        await manager.allowTrialReminder(endDate: trialEnd)
                        let status = await manager.authorizationStatus()
                        welcomePromisesReminder = ProWelcomeCopy.promisesReminder(
                            trialRemindersOn: manager.isEnabled(.trial),
                            authorized: status == .authorized,
                            endDate: trialEnd, now: Date())
                    }
                }
            }
            // Never let a tap through before StoreKit has confirmed
            // the product exists — that path produced the "purchase
            // unavailable" errors App Review rejects for.
            .disabled(vm.isPurchasing || vm.isRestoring || !isPurchasable)

            footerLinks
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    /// Restore, the invite code, Terms and Privacy: one row where it fits,
    /// two where the language or the text size does not allow it.
    private var footerLinks: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                restoreLink
                if referralsEnabled { inviteLink }
                termsLink
                privacyLink
            }
            VStack(spacing: 0) {
                HStack(spacing: 16) {
                    restoreLink
                    if referralsEnabled { inviteLink }
                }
                HStack(spacing: 16) {
                    termsLink
                    privacyLink
                }
            }
            // Past two rows, one link a line, so none is cut.
            VStack(spacing: 0) {
                restoreLink
                if referralsEnabled { inviteLink }
                termsLink
                privacyLink
            }
        }
        .font(.dmSans(13, weight: .semibold, relativeTo: .footnote))
        .foregroundStyle(Color.snapWarmGray)
        .lineLimit(1)
    }

    /// "Restore purchases", as Settings says it. A spinner in its place while
    /// a restore runs; its outcome lands in the messages above the button.
    private var restoreLink: some View {
        Button {
            Task { await vm.restore(service: purchaseService) }
        } label: {
            ZStack {
                // Kept for its width, so the row does not jump while the
                // spinner shows.
                Text("Restore purchases")
                    .opacity(vm.isRestoring ? 0 : 1)
                if vm.isRestoring {
                    ProgressView()
                        .controlSize(.small)
                }
            }
        }
        .snapHitTarget()
        .disabled(vm.isPurchasing || vm.isRestoring)
    }

    private var inviteLink: some View {
        Button("Invite code") { showRedeemInvite = true }
            .snapHitTarget()
            .disabled(vm.isPurchasing || vm.isRestoring)
    }

    private var termsLink: some View {
        Button("Terms") { showTerms = true }
            .snapHitTarget()
            .accessibilityHint("Opens the terms of service")
    }

    private var privacyLink: some View {
        Button("Privacy") { showPrivacy = true }
            .snapHitTarget()
            .accessibilityHint("Opens the privacy policy")
    }
}

// MARK: - Pricing copy
//
// Every string below is derived from StoreKit's own `Product`, so it is already
// in the user's storefront currency and locale. Nothing here hardcodes an
// amount, a currency symbol, or a trial length: doing so previously showed
// non-US users a US-dollar figure while Apple charged them in local currency.

private extension PaywallView {
    var isPurchasable: Bool {
        shownPricing[vm.selectedProductID] != nil
    }

    func pricing(_ productID: String) -> PlanPricing {
        shownPricing[productID] ?? .loading(productID)
    }

    /// Whether StoreKit actually returned this plan — not whether the fetch
    /// finished. A partial fetch finishes.
    /// The two plan cards, laid out alike (see the call site).
    func planCards(yearly: PlanPricing, monthly: PlanPricing, stacked: Bool) -> some View {
        VStack(spacing: 12) {
            // The billed amount, with its period, is the card's
            // bold figure; the monthly equivalent is the grey
            // caption under the plan's name (3.1.2(c)).
            PlanCard(
                title: String(localized: "Yearly"),
                price: PaywallCopy.planPrice(yearly.displayPrice, isYearly: true),
                priceDetail: yearlyDetail(yearly),
                badge: PaywallCopy.yearlyBadge(offer: yearly.introductoryOffer,
                                               savingsPercent: yearly.savingsPercent),
                isSelected: vm.selectedProductID == Config.yearlyProductID,
                isLoaded: isLoaded(Config.yearlyProductID),
                spokenValue: PaywallCopy.yearlySpokenValue(
                    price: yearly.displayPrice,
                    perMonth: yearly.displayPricePerMonth,
                    offer: yearly.introductoryOffer),
                stacked: stacked
            ) {
                Haptics.selection()
                vm.selectedProductID = Config.yearlyProductID
            }

            PlanCard(
                title: String(localized: "Monthly"),
                price: PaywallCopy.planPrice(monthly.displayPrice, isYearly: false),
                priceDetail: PaywallCopy.monthlyDetail,
                badge: nil,
                isSelected: vm.selectedProductID == Config.monthlyProductID,
                isLoaded: isLoaded(Config.monthlyProductID),
                spokenValue: PaywallCopy.monthlySpokenValue(price: monthly.displayPrice),
                stacked: stacked
            ) {
                Haptics.selection()
                vm.selectedProductID = Config.monthlyProductID
            }
        }
    }

    func isLoaded(_ productID: String) -> Bool {
        shownPricing[productID] != nil
    }

    /// Copies the service's pricing into the state the body draws from.
    func syncPricing() {
        shownPricing = purchaseService.pricing
        shownPricingFailed = purchaseService.pricingFailed
    }

    func yearlyDetail(_ plan: PlanPricing) -> String {
        PaywallCopy.yearlyDetail(monthly: plan.displayPricePerMonth,
                                 offer: plan.introductoryOffer)
    }
}

// MARK: - Paywall copy

/// Pure copy helpers, lifted out of the view so they can be tested.
///
/// Two rules hold across everything below.
///
/// **The word "free" requires `IntroOffer.isFree`.** The offer used to arrive
/// as a `String?` and every caller read "non-nil" as "free trial", so a paid
/// introductory offer produced the headline "Try SnapWorth free for $9.99 for
/// 3 months" — free and priced in one sentence, and the half a reader believes
/// is "free". The configured product is a real 3-day free trial today, so this
/// was never on screen; it becomes so the moment the offer is changed in App
/// Store Connect, which is a change made without touching the app.
///
/// **A unit is pluralised exactly once.** The headline shipped reading "free
/// for 3 dayss" because the service pluralised a sentence and the view
/// pluralised the result. The service now emits a singular `unit` and a count,
/// and nothing round-trips through a string.
enum PaywallCopy {
    static func headline(isYearly: Bool, offer: IntroOffer?) -> String {
        guard isYearly, let offer, offer.isFree else {
            return String(localized: "Unlock\nSnapWorth Pro")
        }
        return String(localized: "Try SnapWorth\nfree for \(duration(offer))")
    }

    /// The offer spelled out, with what is charged once it ends — the line
    /// directly under the headline.
    ///
    /// A paid offer states its price here rather than in the headline: the
    /// headline is two lines of display type, and a price that needs a "then"
    /// clause to be true does not belong in it. A free trial is the terms
    /// line, "1 week free, then $39.99/year" (`trialTerms`).
    static func subheadline(isYearly: Bool, price: String, offer: IntroOffer?) -> String {
        guard price != "—" else { return String(localized: "Loading plans…") }
        let regular = isYearly ? String(localized: "\(price)/year")
                               : String(localized: "\(price)/month")
        guard isYearly, let offer else {
            return String(localized: "\(regular). Cancel anytime.")
        }
        switch offer.kind {
        case .freeTrial:
            return trialTerms(price: price, offer: offer, isYearly: isYearly) ?? String(localized: "\(regular). Cancel anytime.")
        case .payUpFront:
            return String(localized:
                "\(offer.displayPrice) for your first \(duration(offer)), then \(regular). Cancel anytime.")
        case .payAsYouGo:
            return String(localized:
                "\(offer.displayPrice) per \(perPeriod(offer)) for \(duration(offer)), then \(regular). Cancel anytime.")
        }
    }

    /// A free trial's terms in one line, at the top of the paywall: how long
    /// it is free, and what is billed after. "1 week free, then $39.99/year",
    /// "3 days free, then 44,99 €/year".
    ///
    /// The billed amount is in it because guideline 3.1.2(c) wants the amount
    /// that will be charged to be the clearest pricing on the screen, and
    /// before 1.13 the top of the paywall said the trial ("Try SnapWorth free
    /// for 1 week") and left the price to a caption, "Then $39.99/year". The
    /// headline is unchanged, a `Pitch` included; this is the line under it.
    ///
    /// The period comes from the offer through `duration`, so it is
    /// pluralised once, by the catalog, and reads right for any length
    /// App Store Connect is set to. Nil unless the offer is free and the
    /// price is known: a paid offer is spelled out by `subheadline` with its
    /// price, and "free" needs `IntroOffer.isFree` (see the type's comment).
    /// `introductoryOffer` is already nil for an account StoreKit says is not
    /// eligible, so that account never reaches here.
    static func trialTerms(price: String, offer: IntroOffer?,
                           isYearly: Bool = true) -> String? {
        guard let offer, offer.isFree, price != "—" else { return nil }
        // The selected plan's period: a trial on the monthly plan is billed
        // monthly, and "/year" beside its price would misstate the charge.
        let regular = isYearly ? String(localized: "\(price)/year")
                               : String(localized: "\(price)/month")
        return String(localized: "\(duration(offer)) free, then \(regular)",
                      comment: "Paywall, the line under the headline while the yearly plan's free trial is selected. First %@ is the trial's length, already inflected ('1 week', '3 days'); second is the yearly price with its period ('$39.99/year').")
    }

    /// A plan's billed amount with its period, as the card shows it in bold:
    /// "$39.99/year", "$4.99/month". The period is on the figure itself
    /// because the yearly card also shows a monthly equivalent, and "$39.99"
    /// beside "$3.34/month" leaves the reader to work out which one is billed.
    /// The placeholder stays "—", a figure nobody can mistake for a price.
    static func planPrice(_ price: String, isYearly: Bool) -> String {
        guard price != "—" else { return price }
        return isYearly ? String(localized: "\(price)/year")
                        : String(localized: "\(price)/month")
    }

    /// The monthly equivalent on the yearly card, "$3.34/month". Secondary,
    /// and drawn that way (caption size, warm grey) so it never outranks the
    /// billed amount — see `PlanCard`.
    static func perMonth(_ amount: String) -> String {
        String(localized: "\(amount)/month")
    }

    /// What VoiceOver says for a plan's price, in place of the "/" it would
    /// read as "slash": "$39.99 a year, about $3.34 a month", spoken as
    /// "39 dollars and 99 cents a year…". Built from the formatted strings,
    /// so the currency is StoreKit's. "About" because the monthly figure is
    /// rounded (up). Nil before StoreKit answers.
    static func spokenPrice(_ price: String, isYearly: Bool, perMonth: String?) -> String? {
        guard price != "—" else { return nil }
        guard isYearly else {
            return String(localized: "\(price) a month",
                          comment: "VoiceOver, the monthly plan's price on the paywall. %@ is the formatted price ('$4.99').")
        }
        guard let perMonth else {
            return String(localized: "\(price) a year",
                          comment: "VoiceOver, the yearly plan's price on the paywall when no monthly equivalent is known. %@ is the formatted price ('$39.99').")
        }
        return String(localized: "\(price) a year, about \(perMonth) a month",
                      comment: "VoiceOver, the yearly plan's price on the paywall. First %@ is the billed yearly price ('$39.99'); second is that price divided by 12, rounded up ('$3.34').")
    }

    /// The monthly card's detail line.
    static var monthlyDetail: String { String(localized: "Flexible, cancel anytime") }

    /// What VoiceOver reads for the monthly card after its title.
    static func monthlySpokenValue(price: String) -> String? {
        spokenPrice(price, isYearly: false, perMonth: nil)
            .map { String(localized: "\($0). \(monthlyDetail)") }
    }

    /// The yearly card's detail line: value framing, then the offer.
    static func planDetail(monthly: String?, offer: IntroOffer?) -> String {
        var parts: [String] = []
        if let monthly { parts.append(perMonth(monthly)) }
        if let offer { parts.append(offerPhrase(offer)) }
        return parts.isEmpty ? String(localized: "Best value") : parts.joined(separator: " · ")
    }

    /// The yearly card's badge: a free trial this account can take, else the
    /// saving, else "BEST VALUE".
    ///
    /// The trial goes here because the badge is the one part of the card read
    /// at a glance, and the only one that names the trial whichever plan is
    /// selected. With monthly preselected (`/lever plan`) the headline and the
    /// button stop mentioning it, and it was left as the tail of a caption.
    /// `introductoryOffer` is nil unless StoreKit said this account is
    /// eligible, so nobody is shown a trial they cannot start.
    static func yearlyBadge(offer: IntroOffer?, savingsPercent: Int?) -> String {
        if let offer, offer.isFree { return offerPhrase(offer).localizedUppercase }
        if let savingsPercent { return String(localized: "SAVE \(savingsPercent.formatted(.percent))") }
        return String(localized: "BEST VALUE")
    }

    /// The yearly card's detail line, without the trial when the badge
    /// already says it.
    static func yearlyDetail(monthly: String?, offer: IntroOffer?) -> String {
        planDetail(monthly: monthly, offer: offer?.isFree == true ? nil : offer)
    }

    /// What VoiceOver reads for the yearly card after its title: the spoken
    /// price, then a paid offer when there is one (the badge, which the card
    /// appends, carries a free trial). The detail line is not read as well:
    /// it is the monthly figure again, with a "/" in it.
    static func yearlySpokenValue(price: String, perMonth: String?, offer: IntroOffer?) -> String? {
        guard let spoken = spokenPrice(price, isYearly: true, perMonth: perMonth) else { return nil }
        guard let offer, !offer.isFree else { return spoken }
        return String(localized: "\(spoken). \(offerPhrase(offer))")
    }

    /// The offer in as few words as a card row allows.
    static func offerPhrase(_ offer: IntroOffer) -> String {
        switch offer.kind {
        case .freeTrial:
            // Attributive compound — "3-day free trial", never "3-days". One key per
            // unit, each with the count as its only argument, so a language that
            // inflects at 1 / 2–19 / 20 can say all three from the string table;
            // English is invariant and repeats itself, which is the point.
            switch singular(offer.unit) {
            case "day":   return String(localized: "\(offer.totalUnits)-day free trial")
            case "week":  return String(localized: "\(offer.totalUnits)-week free trial")
            case "month": return String(localized: "\(offer.totalUnits)-month free trial")
            case "year":  return String(localized: "\(offer.totalUnits)-year free trial")
            // StoreKit has no other unit (`introOffer(for:)` drops an unknown
            // one), but a caller-built offer could; it still reads in the
            // user's language rather than as English.
            default:      return String(localized: "\(duration(offer)) free trial")
            }
        case .payUpFront:
            return String(localized: "\(offer.displayPrice) for your first \(duration(offer))")
        case .payAsYouGo:
            return String(localized: "\(offer.displayPrice) per \(perPeriod(offer)) for \(duration(offer))")
        }
    }

    /// "Start Free Trial" is a claim about money, so it needs a free offer.
    static func ctaTitle(isYearly: Bool, offer: IntroOffer?) -> String {
        if isYearly, let offer, offer.isFree { return String(localized: "Start Free Trial") }
        return isYearly ? String(localized: "Subscribe Yearly")
                        : String(localized: "Subscribe Monthly")
    }

    /// Shown beside the retry when a product fetch came back short.
    ///
    /// A partial fetch is a different situation from an empty one: something is
    /// purchasable, so the copy must not imply the screen is dead.
    static func pricingProblem(hasSomePricing: Bool) -> String {
        hasSomePricing
            ? String(localized: "Couldn't load every plan. Try again, or continue with the one shown.")
            : String(localized: "Couldn't load plans. Check your connection and try again.")
    }

    /// The whole offer, e.g. "3 days" — one period times however many run.
    static func duration(_ offer: IntroOffer) -> String {
        phrase(count: offer.totalUnits, unit: offer.unit)
    }

    /// What a pay-as-you-go price is charged *per*: "month", or "2 weeks" if
    /// the period is longer than one unit. Never "per 1 month".
    static func perPeriod(_ offer: IntroOffer) -> String {
        offer.unitCount == 1 ? unitName(offer.unit)
                             : phrase(count: offer.unitCount, unit: offer.unit)
    }

    /// One period, with no number in front of it: "month", "lună".
    static func unitName(_ unit: String) -> String {
        switch singular(unit) {
        case "day":   return String(localized: "day", comment: "One subscription period")
        case "week":  return String(localized: "week", comment: "One subscription period")
        case "month": return String(localized: "month", comment: "One subscription period")
        case "year":  return String(localized: "year", comment: "One subscription period")
        default:      return unit
        }
    }

    /// StoreKit hands us a singular unit; this survives a caller that doesn't.
    static func singular(_ unit: String) -> String {
        unit.hasSuffix("s") ? String(unit.dropLast()) : unit
    }

    /// "3 days" / "1 day". The `hasSuffix` guard is the "3 dayss" bug's
    /// gravestone: `unit` is singular by construction in the service, and this
    /// makes it impossible for a caller to double up even if it isn't.
    static func phrase(count: Int, unit: String) -> String {
        switch singular(unit) {
        case "day":   return String(localized: "\(count) days")
        case "week":  return String(localized: "\(count) weeks")
        case "month": return String(localized: "\(count) months")
        case "year":  return String(localized: "\(count) years")
        default:
            // Not reachable from StoreKit (see `offerPhrase`). The unit is
            // whatever word the caller passed, so only the number can be
            // localised: formatted for the locale, through the catalog's
            // "%@ %@" so it is not an English literal.
            let needsPlural = count != 1 && !unit.hasSuffix("s")
            let noun = needsPlural ? unit + "s" : unit
            return String(localized: "\(count.formatted()) \(noun)")
        }
    }

    // ── The trial, by date ───────────────────────────────────────────

    /// One dated line of the free trial: what happens, and when.
    struct TrialStep: Equatable {
        let icon: String
        let title: String
        let detail: String
    }

    /// Today, the reminder, the charge. Empty for a paid offer, and for a
    /// trial too short to warn about a day ahead.
    ///
    /// The middle step is timed by the function that schedules the
    /// notification, so the paywall cannot name another moment, and that
    /// moment is always at least 24 hours before the end, which is the latest
    /// Apple lets a trial be cancelled without the charge. Where the reminder
    /// cannot arrive, the step still names the moment and promises nothing.
    ///
    /// Pure, for the tests.
    static func trialSteps(offer: IntroOffer, price: String, canRemind: Bool,
                           now: Date = Date(), calendar: Calendar = .current) -> [TrialStep] {
        guard offer.isFree, price != "—",
              let end = trialEnd(offer, from: now, calendar: calendar),
              let reminder = NotificationManager.trialReminderFireDate(endDate: end, now: now,
                                                                       calendar: calendar)
        else { return [] }
        var day = Date.FormatStyle(date: .omitted, time: .omitted).weekday(.abbreviated).month(.abbreviated).day()
        day.timeZone = calendar.timeZone
        var moment = day.hour().minute()
        moment.timeZone = calendar.timeZone
        return [
            TrialStep(icon: "lock.open.fill",
                      title: String(localized: "Today"),
                      detail: String(localized: "Everything in Pro unlocks. You pay nothing.")),
            TrialStep(icon: canRemind ? "bell.fill" : "calendar",
                      title: reminder.formatted(moment),
                      detail: canRemind
                        ? String(localized: "If you allow notifications, we remind you. Cancel by then and you still pay nothing.")
                        : String(localized: "Cancel by then and you still pay nothing.")),
            TrialStep(icon: "creditcard.fill",
                      title: end.formatted(day),
                      detail: String(localized: "Pro continues at \(price)/year, unless you've cancelled.")),
        ]
    }

    private static func trialEnd(_ offer: IntroOffer, from now: Date, calendar: Calendar) -> Date? {
        let component: Calendar.Component
        switch singular(offer.unit) {
        case "day":   return calendar.date(byAdding: .day, value: offer.totalUnits, to: now)
        case "week":  return calendar.date(byAdding: .day, value: offer.totalUnits * 7, to: now)
        case "month": component = .month
        case "year":  component = .year
        default:      return nil
        }
        return calendar.date(byAdding: component, value: offer.totalUnits, to: now)
    }

    /// One row of the paywall's "what's included" card.
    struct Benefit: Equatable {
        let icon: String
        let text: String
    }

    /// The real Pro gates, in the order a user meets them. Each one maps to a
    /// `PaywallTrigger` that presents this screen, so the list can be checked
    /// against the gates rather than drifting from them.
    static let benefits: [Benefit] = [
        Benefit(icon: "infinity", text: String(localized: "Unlimited scans")),
        // Not "a whole pile in one go": Pro scans are capped at 60 an hour,
        // and one address at 60 requests across scans and drafts, so a big
        // pile pauses partway. What Haul does promise is that the camera
        // never waits for a valuation, and that it keeps every photo.
        Benefit(icon: "square.stack.3d.up.fill",
                text: String(localized: "Haul mode — snap item after item while each is valued, with a running total")),
        Benefit(icon: "rectangle.split.3x1.fill",
                text: String(localized: "Rack scan — one photo of a rail, and the items most worth a closer look")),
        Benefit(icon: "chart.line.uptrend.xyaxis",
                text: String(localized: "Why it's worth that — four price points and what drives them")),
        Benefit(icon: "cart.fill", text: String(localized: "Snap → Sell marketplace listings")),
        Benefit(icon: "bubble.left.and.bubble.right.fill",
                text: String(localized: "Ask Tag — tips and answers on pricing and listing each find")),
        Benefit(icon: "tag.fill", text: String(localized: "Read the care tag for a sharper estimate")),
        // "Signs of a replica", never "authenticate": it is a read of photos,
        // not a certificate (`LegitVerdict`).
        Benefit(icon: "magnifyingglass",
                text: String(localized: "Legit check — guided close-ups, read for the usual signs of a replica")),
        // History, not the value: the portfolio total is on everyone's
        // History tab. Only its trend (`.portfolioTrend`) and `.trends` are Pro.
        Benefit(icon: "chart.pie.fill", text: String(localized: "Portfolio value history and thrift trends")),
        Benefit(icon: "square.and.arrow.up", text: String(localized: "Unlimited sold flips, and CSV export")),
    ]

    // ── Why it opened ────────────────────────────────────────────────

    /// What a paywall opened from a gate says first: the thing the user
    /// reached for, as the headline, and its row at the top of the list.
    ///
    /// The headline and the list used to be the same for every trigger, so
    /// someone who tapped "Add the tag" read the trial pitch with the care
    /// tag fifth in the list, below four things they had not asked about.
    ///
    /// The row is named by its icon: unique in the list, and stable where the
    /// text is not — it is translated, and reworded more often than redrawn.
    struct Pitch: Equatable {
        let headline: String
        let leadIcon: String
    }

    /// Exhaustive on purpose, so a new trigger cannot ship without someone
    /// deciding what its paywall leads with.
    ///
    /// None of these may say "free": the headline is shown whatever the offer
    /// is, and the word needs `IntroOffer.isFree` (see the type's comment).
    /// The offer moves to the line under it — see `subheadline(pitch:…)`.
    static func pitch(for trigger: PaywallTrigger) -> Pitch? {
        switch trigger {
        // Nobody reached for anything: the intro paywall after the first
        // result, and Settings' own "Upgrade". The offer stays the headline.
        // So does a store link to Pro: the product page or event that sent
        // the user here has already made the pitch.
        // The Free vs Pro table has just listed every row, so the offer
        // leads, as it does from Settings. The paywall after the first
        // result (1.12.1) is back for its trial timeline, so that leads too.
        case .onboarding, .settings, .storeLink, .comparePlans, .afterFirstResult:
            return nil
        // The first result's card has just named the find and its range;
        // the paywall it opens keeps talking about that find, and leads with
        // turning it into a listing, the card's first row.
        case .firstResult:
            return Pitch(headline: String(localized: "Get the most for this find"), leadIcon: "cart.fill")
        // `.upgradeButton` is the capsule the Scan tab shows only once the
        // allowance is spent, so it is the scan limit by another door.
        case .scanLimit, .upgradeButton:
            return Pitch(headline: String(localized: "Keep scanning today"), leadIcon: "infinity")
        // Not "in one go": a haul shares the hourly scan limit and can pause
        // partway (see the Haul row below). It keeps every photo and values
        // the rest when it may, so the whole haul does get scanned.
        case .haul:
            return Pitch(headline: String(localized: "Scan a whole haul"),
                         leadIcon: "square.stack.3d.up.fill")
        case .rackScan:
            return Pitch(headline: String(localized: "Find the best on the rack"),
                         leadIcon: "rectangle.split.3x1.fill")
        // Pro is what visual intelligence needs, and its lead row is the
        // nearest the list has: no limit on what gets valued.
        case .visualIntelligence:
            return Pitch(headline: String(localized: "Value anything you see"), leadIcon: "infinity")
        // True where buying shows the find's breakdown: a fresh result,
        // re-read once the purchase lands, or a full panel. Not on a free
        // user's thin find reopened from My Finds or My Flips, which nothing
        // re-reads; ResultView passes no pitch there
        // (`ResultView.paywallPitch(for:)`).
        case .valuationDetail:
            return Pitch(headline: String(localized: "See why this price"),
                         leadIcon: "chart.line.uptrend.xyaxis")
        case .snapSell:
            return Pitch(headline: String(localized: "Turn finds into listings"), leadIcon: "cart.fill")
        case .tagTips:
            return Pitch(headline: String(localized: "Sell smarter with Tag"),
                         leadIcon: "bubble.left.and.bubble.right.fill")
        case .addTag:
            return Pitch(headline: String(localized: "Read the care tag"), leadIcon: "tag.fill")
        // Both re-price from the breakdown's data, so its row leads.
        case .fixItem:
            return Pitch(headline: String(localized: "Re-value the right item"),
                         leadIcon: "chart.line.uptrend.xyaxis")
        case .flipOutcomes:
            return Pitch(headline: String(localized: "See every outcome"),
                         leadIcon: "chart.line.uptrend.xyaxis")
        // The tag is the half of it the list already has a row for.
        case .extraPhotos:
            return Pitch(headline: String(localized: "Add tag and flaw photos"), leadIcon: "tag.fill")
        // Era and rarity are part of the breakdown, so its row leads.
        case .rarityEra:
            return Pitch(headline: String(localized: "See rarity and era"),
                         leadIcon: "chart.line.uptrend.xyaxis")
        case .legitCheck:
            return Pitch(headline: String(localized: "Check it before you buy"),
                         leadIcon: "magnifyingglass")
        case .portfolioTrend:
            return Pitch(headline: String(localized: "See your value over time"),
                         leadIcon: "chart.pie.fill")
        case .trends:
            return Pitch(headline: String(localized: "See what's trending"), leadIcon: "chart.pie.fill")
        case .ledgerHistory:
            return Pitch(headline: String(localized: "See every flip"), leadIcon: "square.and.arrow.up")
        // A year of profit is the all-time ledger, so it leads with that row.
        case .wrapped:
            return Pitch(headline: String(localized: "Add your profit to your year"),
                         leadIcon: "square.and.arrow.up")
        case .ledgerExport:
            return Pitch(headline: String(localized: "Export your flips"), leadIcon: "square.and.arrow.up")
        }
    }

    static func headline(pitch: Pitch?, isYearly: Bool, offer: IntroOffer?) -> String {
        pitch?.headline ?? headline(isYearly: isYearly, offer: offer)
    }

    /// Under a pitch, the headline no longer names the free trial, so this
    /// line must: "Then $39.99/year" would follow nothing, and the trial would
    /// be stated only by the button. Since 1.13 that is true of every
    /// paywall — a free trial's line is the terms line, `trialTerms`, under
    /// any headline — so the pitch no longer changes what it says. Kept as
    /// the one entry point the view calls, so a pitch-specific line has
    /// somewhere to go again.
    static func subheadline(pitch: Pitch?, isYearly: Bool, price: String,
                            offer: IntroOffer?) -> String {
        subheadline(isYearly: isYearly, price: price, offer: offer)
    }

    /// The pitch's row first, the rest in their usual order.
    ///
    /// With no pitch (the intro paywall, Settings' Upgrade), the rows the
    /// user's onboarding answer points at lead instead (`UserGoal`). A pitch
    /// always wins: it is what they just reached for.
    static func benefits(pitch: Pitch?, goal: UserGoal? = nil) -> [Benefit] {
        if let icon = pitch?.leadIcon,
           let lead = benefits.first(where: { $0.icon == icon }) {
            return [lead] + benefits.filter { $0 != lead }
        }
        guard pitch == nil, let goal else { return benefits }
        let leads = goal.leadIcons.compactMap { icon in benefits.first { $0.icon == icon } }
        return leads + benefits.filter { !leads.contains($0) }
    }

    /// How many benefit rows the paywall itself shows (1.12). The rest are in
    /// the Free vs Pro table behind "See everything in Pro".
    static let shownBenefitCount = 4

    /// The rows the paywall shows: `benefits(pitch:goal:)`'s order, cut to
    /// `shownBenefitCount`, so what the user reached for is always first.
    static func leadBenefits(pitch: Pitch?, goal: UserGoal? = nil) -> [Benefit] {
        Array(benefits(pitch: pitch, goal: goal).prefix(shownBenefitCount))
    }

    /// The fair-use caption goes wherever "Unlimited scans" is sold.
    static func showsFairUse(_ shown: [Benefit]) -> Bool {
        shown.contains { $0.icon == "infinity" }
    }

    /// Whether the paywall says when the free scan is back.
    ///
    /// Only where the spent allowance opened it, and only while it is spent:
    /// the reset is the free alternative to buying, and on any other paywall,
    /// or with a scan left, it would answer a question nobody asked.
    static func showsFreeScanReturn(for trigger: PaywallTrigger, remaining: Int) -> Bool {
        remaining == 0 && (trigger == .scanLimit || trigger == .upgradeButton)
    }

    /// "🔥 5-day streak · Next free scan at 8:00 PM" — the streak from two
    /// days on, as the Scan tab shows it. Stated, not promised: buying does
    /// not extend a streak, and a scan tonight may fall on a day it already
    /// counts, so nothing here says what a purchase or a return would do to it.
    static func freeScanReturn(resetsAt: Date, streak: Int) -> String {
        let reset = String(localized: "Next free scan at \(FreeScanCounter.resetClockTime(resetsAt))")
        guard streak >= 2 else { return reset }
        return [String(localized: "🔥 \(streak)-day streak"), reset].joined(separator: " · ")
    }

    /// What "Unlimited scans" means, said where it is sold. The server caps
    /// each Pro device per hour (`ratelimit.PRO_SCAN_RATE_MAX_REQUESTS`) and
    /// a 429's wait is what is left of that hour, so "up to an hour" is the
    /// most it can be. No number: the cap is server configuration, and the
    /// per-address cap drafts share can stop scanning sooner.
    static let fairUse = String(localized: "Unlimited scans are subject to fair use: very heavy use can pause scanning for up to an hour.")
}

// MARK: - Subscription not recognised

extension View {
    /// What a subscriber sees when the server will not honour their
    /// subscription even after it was re-sent: not the paywall, whose
    /// "Subscribe Yearly" would sell them the plan they pay for and could
    /// start a crossgrade. See `PurchaseService.confirmingSubscription`.
    ///
    /// Restore runs `AppStore.sync()`, sends the subscription to the server
    /// and waits for its answer, then says what it found — see
    /// `SubscriptionRestore`. Support opens a mail carrying the device's
    /// support id, which is what lets the operator look it up.
    func subscriptionUnconfirmedAlert(isPresented: Binding<Bool>,
                                      purchaseService: any PurchaseService) -> some View {
        modifier(SubscriptionUnconfirmedAlert(isPresented: isPresented,
                                              purchaseService: purchaseService))
    }
}

private struct SubscriptionUnconfirmedAlert: ViewModifier {
    @Binding var isPresented: Bool
    let purchaseService: any PurchaseService
    /// What Restore found, shown once it is known.
    @State private var notice: SubscriptionRestore.Notice?

    func body(content: Content) -> some View {
        content
            .alert("We couldn't confirm your subscription", isPresented: $isPresented) {
                Button("Restore purchase") {
                    Task {
                        switch await SubscriptionRestore.run(purchaseService) {
                        case .cancelled:        break
                        case .stillUnconfirmed: isPresented = true
                        case .notice(let found): notice = found
                        }
                    }
                }
                Button("Contact support") {
                    // English on purpose, like the feedback form's: support sorts
                    // mail on the subject line.
                    if let url = SupportMail.composeURL(subject: "SnapWorth Subscription not recognised",
                                                        body: "\n\n\(SupportMail.diagnostics)") {
                        UIApplication.shared.open(url)
                    }
                }
                Button("OK", role: .cancel) {}
            } message: {
                Text(AppError.subscriptionUnconfirmed.errorDescription ?? "")
            }
            .alert(notice?.title ?? "",
                   isPresented: Binding(get: { notice != nil },
                                        set: { if !$0 { notice = nil } }),
                   presenting: notice) { _ in
                Button("OK", role: .cancel) {}
            } message: { found in
                Text(found.message)
            }
    }
}

/// What the unconfirmed-subscription alert's Restore established.
///
/// It was `Task { try? await restorePurchases() }`. The alert closed on the
/// tap, the server push behind a restore is detached, and `isSubscribed` was
/// already true — which is why the alert was up — so nothing on screen
/// changed whether the restore worked, failed or was never going to: the
/// "dead button" App Review cites under Guideline 2.1, on the one alert that
/// appears right after a sync has failed. Now the server's answer is awaited
/// and reported.
enum SubscriptionRestore {
    enum Outcome: Equatable {
        /// Apple's sign-in was dismissed: the user's decision, not a result.
        case cancelled
        /// The server still will not honour it: the same alert again, with
        /// its way to support.
        case stillUnconfirmed
        case notice(Notice)
    }

    struct Notice: Equatable {
        let title: String
        let message: String
    }

    @MainActor
    static func run(_ service: any PurchaseService) async -> Outcome {
        do {
            try await service.restorePurchases()
        } catch {
            let appError = AppError.from(error)
            guard appError != .purchaseCancelled else { return .cancelled }
            return .notice(Notice(title: String(localized: "Restore purchases"),
                                  message: appError.errorDescription ?? ""))
        }
        switch await service.resyncEntitlement() {
        case .confirmed:
            // The refused request is not re-run from here: the alert cannot
            // tell which of a screen's requests it was, and a tag re-read's
            // label photo is already gone.
            return .notice(Notice(
                title: String(localized: "Subscription confirmed"),
                message: String(localized: "SnapWorth recognizes your subscription now. Please try again.")))
        case .notSubscribed:
            // StoreKit no longer shows one either, so the next refusal goes
            // to the paywall, which is then the right answer.
            return .notice(Notice(title: String(localized: "Restore purchases"),
                                  message: String(localized: "No active subscription found on this Apple ID.")))
        case .unreachable(let reason, let error):
            Analytics.shared.track(.entitlementSyncFailed(reason: reason))
            return .notice(Notice(title: String(localized: "We couldn't confirm your subscription"),
                                  message: error.errorDescription ?? ""))
        case .failed(let reason):
            Analytics.shared.track(.entitlementSyncFailed(reason: reason))
            return .stillUnconfirmed
        }
    }
}

// MARK: - Benefit Row
private struct BenefitRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .snapSymbol(16, weight: .medium)
                .foregroundStyle(Color.snapSageText)
                .frame(minWidth: 24)

            Text(text)
                .font(.snapBodyMedium)
                .foregroundStyle(Color.snapEspresso)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()
        }
        // The icon is decorative — the text already names the benefit.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

// MARK: - Trial timeline

/// The free trial as three dated steps. See `PaywallCopy.trialSteps`.
private struct TrialTimeline: View {
    let steps: [PaywallCopy.TrialStep]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How your free trial works")
                .font(.dmSans(16, weight: .semibold))
                .foregroundStyle(Color.snapEspresso)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(steps, id: \.icon) { step in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: step.icon)
                        .snapSymbol(14, weight: .semibold)
                        .foregroundStyle(Color.snapTerracottaText)
                        .frame(width: 24)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: step.title)
                            .font(.snapBodyMedium)
                            .foregroundStyle(Color.snapEspresso)
                        Text(verbatim: step.detail)
                            .font(.snapCaption)
                            .foregroundStyle(Color.snapWarmGray)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .snapCard()
    }
}

// MARK: - Pro welcome

/// The "You're in" screen's copy, out of the view for the tests.
///
/// A trial is said with its end date and how to leave it before the charge,
/// which is what a trial cancelled on its first day is most likely afraid
/// of. The three ideas are features a new subscriber has no reason to find
/// on their own: none of them is on the screen a scan lands on.
enum ProWelcomeCopy {
    struct Idea: Equatable {
        let icon: String
        let title: String
        let detail: String
    }

    /// The line under the headline. Dated by the system's own format, in
    /// the user's locale and time zone; the time is there because the
    /// 24 hours are counted from it.
    static func summary(trialEnd: Date?, promisesReminder: Bool,
                        format: Date.FormatStyle = .init(date: .abbreviated, time: .shortened)) -> String {
        guard let trialEnd else {
            return String(localized: "Everything in Pro is unlocked. Here's where to start.")
        }
        var lines = [
            String(localized: "Your free trial ends \(trialEnd.formatted(format))."),
            // Apple's own rule, as the renewal terms on the paywall state it:
            // a cancellation inside the last 24 hours can still be charged.
            String(localized: "Cancel in Settings at least 24 hours before and you won't be charged."),
        ]
        if promisesReminder {
            lines.append(String(localized: "We'll send you a reminder before then."))
        }
        return lines.joined(separator: " ")
    }

    /// Whether the welcome may say a reminder is coming: the trial toggle
    /// is on, iOS has allowed notifications outright (a provisional grant
    /// delivers silently, so it promises nothing), and the warning's moment
    /// is still ahead — the same test `syncTrialReminder` schedules by.
    static func promisesReminder(trialRemindersOn: Bool, authorized: Bool,
                                 endDate: Date, now: Date) -> Bool {
        trialRemindersOn && authorized
            && NotificationManager.trialReminderFireDate(endDate: endDate, now: now) != nil
    }

    /// Informational, in the order the trial tip names them (`TrialTip`),
    /// with Ask Tag in Rack's place: it is on the same result the listing is.
    static var ideas: [Idea] {
        [
            Idea(icon: "cart.fill",
                 title: String(localized: "Snap → Sell"),
                 detail: String(localized: "On any find, tap Tailor for a marketplace for a listing written for where you sell.")),
            Idea(icon: "bubble.left.and.bubble.right.fill",
                 title: String(localized: "Ask Tag"),
                 detail: String(localized: "Ask about any find: what to ask for it, how to photograph it, where it would sell best.")),
            Idea(icon: "square.stack.3d.up.fill",
                 title: String(localized: "Haul"),
                 detail: String(localized: "Under the viewfinder: snap item after item and watch the total add up.")),
        ]
    }
}

/// What a purchase on the paywall lands on, inside the same sheet. One
/// button, which closes the sheet the way a swipe does.
private struct ProWelcomeView: View {
    let trialEnd: Date?
    let promisesReminder: Bool
    let onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("You're in")
                        .font(.fraunces(32, weight: .bold, relativeTo: .largeTitle))
                        .foregroundStyle(Color.snapEspresso)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: ProWelcomeCopy.summary(trialEnd: trialEnd,
                                                          promisesReminder: promisesReminder))
                        .font(.snapBody)
                        .foregroundStyle(Color.snapWarmGray)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 16) {
                    Text("Three things to try")
                        .font(.dmSans(16, weight: .semibold))
                        .foregroundStyle(Color.snapEspresso)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(ProWelcomeCopy.ideas, id: \.icon) { idea in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: idea.icon)
                                .snapSymbol(16, weight: .medium)
                                .foregroundStyle(Color.snapSageText)
                                .frame(minWidth: 24)
                                .padding(.top, 2)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: idea.title)
                                    .font(.snapBodyMedium)
                                    .foregroundStyle(Color.snapEspresso)
                                Text(verbatim: idea.detail)
                                    .font(.snapCaption)
                                    .foregroundStyle(Color.snapWarmGray)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .snapCard()
            }
            .padding(.horizontal, 20)
            .padding(.top, 48)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryButton(title: "Continue", action: onContinue)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .background(Color.snapBackground)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.snapBackground)
    }
}
