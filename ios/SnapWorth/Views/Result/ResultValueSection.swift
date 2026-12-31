import SwiftUI

// The top of the result sheet, out of `ResultView` (#229, stage 5): the hero
// photo and the value card, with the guess cover and its reveal. The sheet
// keeps the reveal state, because the cover also hides the cards below this
// one, holds back the rating request, and is lifted by both re-reads; it
// keeps the guess field's text and focus too, like the ledger fields. These
// views take bindings to all of it and read nothing else of the sheet's.

/// The scan's photo, with the item name, brand and grade over it.
struct ResultHeroPhoto: View {
    let result: ScanResult
    /// Nil until the sheet has decoded `result.imageData`; shows a placeholder.
    let photo: UIImage?
    let width: CGFloat
    /// 360 pt, or half the sheet where that is less. Both of iPhone Duo's
    /// displays are under 680 pt tall, and a 360 pt photo took more than half
    /// of either before the price card came into view.
    var height: CGFloat = 360
    /// The close-ups taken with the photo (1.9.2), decoded. Empty for most
    /// finds, which then show no strip.
    var extras: [(kind: ExtraPhotoKind, image: UIImage)] = []

    /// The strip's choice; nil is the front photo.
    @State private var selected: ExtraPhotoKind?

    private var shownPhoto: UIImage? {
        guard let selected else { return photo }
        return extras.first { $0.kind == selected }?.image ?? photo
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let img = shownPhoto {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: width, height: height)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(Color.snapBorder)
                        .frame(width: width, height: height)
                        .overlay(
                            Image(systemName: "photo")
                                .snapSymbol(48)
                                .foregroundStyle(Color.snapWarmGray)
                        )
                }
            }
            .accessibilityHidden(true)

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.4),
                    .init(color: Color.black.opacity(0.65), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: width, height: height)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                if !extras.isEmpty {
                    ResultPhotoStrip(front: photo, extras: extras, selected: $selected)
                        .padding(.bottom, 4)
                        // After the name, which is what the sheet opens on.
                        .accessibilitySortPriority(1)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(result.itemName)
                        .font(.fraunces(24, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.3), radius: 4, x: 0, y: 2)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: max(0, width - 40), alignment: .leading)

                    HStack(spacing: 8) {
                        if !result.brand.isEmpty && result.brand != "Unknown" {
                            photoChip(result.brand)
                        }
                        // The grade itself, as the Condition chips below word it.
                        // This used to be cut out of `conditionNotes` — split on
                        // dashes and full stops, first 22 characters — which fit
                        // v1's "Good — light pilling" notes. v2 writes prose, so
                        // the chip read "Well", "Pre" or "Moderate fading throug",
                        // in English in every language, and could contradict the
                        // grade the user had picked. The notes stay whole in the
                        // Condition card further down.
                        photoChip(result.condition.label)
                    }
                }
                // The photo is decoration; the item name and its chips are
                // the content. Combining them gives one clear stop instead of
                // three orphaned fragments. The strip above, when there is
                // one, is its own row of buttons.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(heroAccessibilityLabel)
                .accessibilityAddTraits(.isHeader)
                .accessibilitySortPriority(2)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 44)
            .frame(width: width, alignment: .leading)
        }
        .frame(width: width, height: height)
        .ignoresSafeArea(edges: .top)
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(90)
    }

    /// What the hero's chips say, spoken — so the grade, as on the chip. The
    /// full notes are read in the Condition card below.
    private var heroAccessibilityLabel: String {
        var parts = [result.itemName]
        if !result.brand.isEmpty, result.brand != "Unknown" {
            parts.append(String(localized: "Brand \(result.brand)"))
        }
        parts.append(String(localized: "Condition \(result.condition.label)"))
        return parts.joined(separator: ". ")
    }

    private func photoChip(_ label: String) -> some View {
        Text(label)
            .font(.snapLabel)
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.2))
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
    }
}

/// The estimate: under its cover with an optional guess, or revealed with the
/// guess's verdict, the confidence and where the number came from.
struct ResultValueCard: View {
    let result: ScanResult
    /// Whether the value is still under its cover — the sheet's
    /// `priceCovered`, which also decides what else it shows.
    let covered: Bool
    /// The sheet's `priceRevealed`. Reveal sets it; so do both re-reads.
    @Binding var revealed: Bool
    @Binding var guessText: String
    /// The range the guess was scored against, captured at the reveal.
    ///
    /// The estimate goes on moving afterwards — the condition chips re-price
    /// it, the tag re-read replaces it outright — but the guess was entered
    /// once, against the number as it stood then, and the field it was typed
    /// into goes away with the cover. Scoring the live range meant a condition
    /// correction silently re-graded a verdict the user had already been given
    /// and could no longer answer: "spot on" could become "$12 under the low
    /// end" because they told the app the jacket was more worn than it looked.
    @Binding var revealedRange: (low: Double, high: Double)?
    let focus: FocusState<ResultView.Field?>.Binding
    /// The Rarity and Era row under the estimate, or nil for none — see
    /// `RarityEraRow.content`. Shown once the price is, like the ladder.
    var rarityEra: RarityEraRow.Content? = nil
    /// The locked row's tap.
    var onUnlockRarityEra: () -> Void = {}
    /// The result was made from a photo (`ResultView.hasPhoto`): what
    /// "Not sure" says about why.
    var hasPhoto: Bool = true
    /// What "Not sure" suggests — the sheet's `NotSureNextStep.choose`,
    /// which holds the Pro gate.
    var nextStep: NotSureNextStep = .clearerPhoto
    /// A re-read is running; the label-photo button waits for it.
    var isRereading: Bool = false
    /// Opens the tag camera, as "Sharpen this estimate" does. Only called
    /// when `nextStep` is `.addLabelPhoto`.
    var onAddLabelPhoto: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @State private var rates: ExchangeRateTable?

    var body: some View {
        if covered {
            coveredValueCard
        } else {
            revealedValueCard
        }
    }

    /// In the card since 1.12, under the confidence. It sat under the card
    /// because the card was one VoiceOver element with its children ignored,
    /// which would hide a link inside it; that element is now the summary
    /// block alone (`revealedSummary`), and the link is its own stop.
    @ViewBuilder
    private var soldListingsLink: some View {
        if let url = SoldListingsSearch.url(itemName: result.itemName, brand: result.brand) {
            Button {
                Analytics.shared.track(.soldListingsOpened)
                openURL(url)
            } label: {
                Label("Check sold prices on eBay", systemImage: "arrow.up.right.square")
                    .font(.snapLabel)
                    .foregroundStyle(Color.snapTerracottaText)
            }
            .buttonStyle(.plain)
            .snapHitTarget()
            .accessibilityHint("Opens eBay's sold listings for items like this one")
        }
    }

    /// The result's confidence as a phrase, for the two places that speak it.
    private var confidencePhrase: String { snapConfidencePhrase(result.confidence) }

    /// One likely price, or "Not sure" (1.13) — see `ResultHeadline`.
    private var headline: ResultHeadline {
        ResultHeadline.decide(low: result.displayValueLow, high: result.displayValueHigh,
                              modelLikely: result.modelLikelyValue,
                              confidence: result.confidence)
    }

    /// The value as VoiceOver says it, in place of the bare range: the
    /// headline and the range when there is one number, and "Not sure" with
    /// the range — and no number of its own — when there is not.
    private var spokenValue: String {
        let range = result.formattedRange
        switch headline {
        case .likely(let price):
            let shown = LikelyPriceView.formatted(price)
            return String(localized: "\(shown), usually \(range)",
                          comment: "VoiceOver, result card: the likely price, then its range. Read before the confidence, e.g. \"$45, usually $40–$60. High confidence AI estimate.\"")
        case .notSure:
            return String(localized: "Not sure, \(range)",
                          comment: "VoiceOver, result card: no single price is shown, only the range. Read before the confidence.")
        case .unavailable:
            return range
        }
    }

    /// The "Not sure" reason, spoken after the confidence; empty otherwise.
    private var spokenReason: String {
        headline == .notSure ? " " + NotSureNextStep.reason(hasPhoto: hasPhoto) : ""
    }

    private var quickGuess: Double? { GuessScoring.parse(guessText) }

    private var quickVerdict: String? {
        guard revealed, let quickGuess else { return nil }
        // Scored against the range as it stood at the reveal — see
        // `revealedRange`. The fallback covers the reveal itself, where the
        // frozen range and the live one are the same number anyway.
        let scored = revealedRange
            ?? (low: result.displayValueLow, high: result.displayValueHigh)
        return GuessScoring.verdict(guess: quickGuess, low: scored.low,
                                    high: scored.high)
    }

    /// The moment before the number. The range is under a solid cover with an
    /// optional guess; one tap on Reveal springs it in with a haptic.
    private var coveredValueCard: some View {
        VStack(spacing: 14) {
            Text("What do you think it could resell for?")
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)

            ZStack {
                ValueRangeView(low: result.displayValueLow, high: result.displayValueHigh)
                    .blur(radius: 18)
                    .opacity(0.25)
                    .accessibilityHidden(true)
                Text("$ ? ? ?")
                    .font(.fraunces(34, weight: .bold, relativeTo: .largeTitle))
                    .foregroundStyle(Color.snapWarmGray)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 6) {
                Text("$")
                    .font(.dmSans(17, weight: .medium))
                    .foregroundStyle(Color.snapWarmGray)
                    .accessibilityHidden(true)
                TextField("Your guess (optional)", text: $guessText)
                    .keyboardType(.decimalPad)
                    .font(.dmSans(17, weight: .medium))
                    .foregroundStyle(Color.snapEspresso)
                    .focused(focus, equals: .guess)
                    .accessibilityLabel("Your guess in dollars, optional")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.snapBackground)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            PrimaryButton(title: "Reveal the estimate") { revealPrice() }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color.snapCardShadow.opacity(0.12), radius: 24, x: 0, y: 8)
        .accessibilitySortPriority(100)
    }

    /// The estimate, and under it the Rarity and Era line and the eBay link:
    /// one card where there were a card, a link and two mini-cards.
    private var revealedValueCard: some View {
        VStack(spacing: 12) {
            revealedSummary

            if headline == .notSure {
                notSureNextStep
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let rarityEra {
                RarityEraRow(content: rarityEra, onUnlock: onUnlockRarityEra)
            }
            soldListingsLink
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color.snapCardShadow.opacity(0.12), radius: 24, x: 0, y: 8)
        .accessibilityElement(children: .contain)
        // Read first when the sheet opens — it is why the user is here.
        .accessibilitySortPriority(100)
    }

    private var revealedSummary: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text("Estimated Resale Value")
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)

                headlineValue

                // The same estimate in the phone's currency, said to be a
                // conversion of US prices (`ConvertedPrice`).
                if let converted = ConvertedPrice.range(low: result.displayValueLow,
                                                        high: result.displayValueHigh,
                                                        table: rates) {
                    Text(String(localized: "\(converted) · converted from US prices"))
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                        .multilineTextAlignment(.center)
                }
            }
            .task { rates = await ExchangeRatesClient.shared.table() }

            if headline == .notSure {
                Text(NotSureNextStep.reason(hasPhoto: hasPhoto))
                    .font(.snapBody)
                    .foregroundStyle(Color.snapEspresso)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let quickVerdict {
                Text(quickVerdict)
                    .font(.dmSans(15, weight: .semibold))
                    .foregroundStyle(Color.snapEspresso)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }

            Divider()

            HStack(spacing: 10) {
                ConfidenceBadge(confidence: result.confidence)

                // "AI estimate" unless real sales backed the number (#40).
                Text(result.valuationSource.caption)
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .lineLimit(1)

                Spacer()
            }
        }
        .frame(maxWidth: .infinity)
        // The headline result: one VoiceOver stop that states the value, its
        // confidence, and that it's an estimate — rather than four fragments.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Estimated resale value")
        .accessibilityValue(
            result.valuationSource.spokenSummary(
                range: spokenValue, confidence: confidencePhrase)
            + spokenReason
            + (quickVerdict.map { " \($0)" } ?? "")
        )
        // Read first when the sheet opens — it is why the user is here.
        .accessibilitySortPriority(100)
        .accessibilityAddTraits(.isSummaryElement)
    }

    /// The number itself (1.13). One likely price in the hero face with the
    /// range a line below it; or "Not sure" in the hero's place with the
    /// range under it at a smaller size, so no figure is the headline. The
    /// range is the same one `ValueRangeView` drew here before.
    @ViewBuilder
    private var headlineValue: some View {
        switch headline {
        case .likely(let price):
            LikelyPriceView(price: price, countsUp: true)
            Text(String(localized: "Usually \(result.formattedRange)",
                        comment: "Result card, under the likely price: the estimate's range, e.g. \"Usually $40–$60\"."))
                .font(.snapBodyMedium)
                .foregroundStyle(Color.snapWarmGray)
                .multilineTextAlignment(.center)
                .contentTransition(.numericText())
        case .notSure:
            Label {
                Text("Not sure", comment: "Result card headline in place of a price, when the estimate is too uncertain for one number.")
            } icon: {
                Image(systemName: "questionmark.circle")
                    .snapSymbol(26, weight: .semibold)
            }
            .labelStyle(.titleAndIcon)
            .font(.fraunces(34, weight: .bold, relativeTo: .largeTitle))
            .foregroundStyle(Color.snapEspresso)
            .minimumScaleFactor(0.7)
            .lineLimit(1)
            Text(verbatim: result.formattedRange)
                .font(.snapTitle)
                .foregroundStyle(Color.snapSageText)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        case .unavailable:
            ValueRangeView(low: result.displayValueLow, high: result.displayValueHigh,
                           countsUp: true)
        }
    }

    /// The one thing that would narrow a "Not sure" down. Its own VoiceOver
    /// stop after the summary, which has already said why.
    @ViewBuilder
    private var notSureNextStep: some View {
        switch nextStep {
        case .addLabelPhoto:
            Button {
                guard !isRereading else { return }
                onAddLabelPhoto()
            } label: {
                Label {
                    Text("Add a photo of the label", comment: "Result card button under \"Not sure\": opens the camera for the item's tag or label, which re-reads the estimate (Pro).")
                } icon: {
                    Image(systemName: "tag")
                        .snapSymbol(14, weight: .semibold)
                }
                .font(.dmSans(15, weight: .semibold))
                .foregroundStyle(Color.snapTerracottaText)
            }
            .buttonStyle(.plain)
            .disabled(isRereading)
            .snapHitTarget()
            .accessibilityHint("Photograph the care tag, size label or sole stamp and we'll re-read the item with both photos.")
        case .clearerPhoto, .takePhoto:
            Label {
                Text(nextStep == .takePhoto
                     ? String(localized: "A photo of the item would narrow it down.",
                              comment: "Result card under \"Not sure\", for an item typed in: the next step.")
                     : String(localized: "Try a clearer photo of the whole item, in good light.",
                              comment: "Result card under \"Not sure\": the next step, for a user who cannot add a label photo."))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "camera.viewfinder")
                    .snapSymbol(14, weight: .semibold)
                    .foregroundStyle(Color.snapTerracottaText)
            }
            .font(.snapBody)
            .foregroundStyle(Color.snapEspresso)
            .accessibilityElement(children: .combine)
        }
    }

    // `@MainActor` explicitly: this mutates view state, runs an animation and
    // posts an accessibility announcement, and the SDK's isolation on
    // `UIAccessibility.post` has moved between Xcode versions. The only caller
    // is the reveal button's action, formed in `body`, so it is already on the
    // main actor — the annotation just says so where the compiler can check it.
    @MainActor
    private func revealPrice() {
        guard !revealed else { return }
        focus.wrappedValue = nil
        // Freeze what the verdict is scored against before the range is free
        // to move again — see `revealedRange`.
        revealedRange = (low: result.displayValueLow, high: result.displayValueHigh)
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2)
                                   : .spring(response: 0.45, dampingFraction: 0.62)) {
            revealed = true
        }
        Haptics.success()
        // The number the whole flow exists for, spoken.
        //
        // The button the user just activated lives inside the card that
        // disappears, so VoiceOver focus is destroyed and nothing is
        // announced. `.isSummaryElement` and `.accessibilitySortPriority`
        // above affect ordering and screen summaries, not announcements — the
        // card reads correctly if you navigate to it, and a VoiceOver user is
        // given no reason to think there is anything to navigate to.
        //
        // `GuessFirst.defaultOn` is true, so this is the default path on every
        // fresh scan: a VoiceOver user meets it on their first result. Every
        // other state change on this sheet already announces — the condition
        // chip, the status chip, and the tag re-read, that last one added
        // because "a haptic is the whole of the feedback... and said nothing
        // at all to VoiceOver". The same wording as the card's own
        // `accessibilityValue`, so the announcement and the element agree.
        UIAccessibility.post(
            notification: .announcement,
            argument: result.valuationSource.revealAnnouncement(
                range: spokenValue, confidence: confidencePhrase)
                + spokenReason
                + (quickVerdict.map { " \($0)" } ?? "")
        )
        Analytics.shared.track(.guessRevealed(withGuess: quickGuess != nil))
    }
}

// MARK: - Rarity and era (1.9.2)

/// Rarity and era, under the estimate: the two things a reseller asks after
/// "what is it worth". Both are the model's read, from the Pro detail every
/// Pro scan already carries — rarity from `supply`, era as the model wrote
/// it — so the row says so.
///
/// A free scan is sent neither (`_strip_pro_detail`), so a free user sees
/// the row locked, and only where buying would fill it: a fresh result with
/// a photo, which is re-read after the purchase like "Why this price"
/// (`ResultViewModel.rereadsAfterPaywall`). Anywhere else it is not shown,
/// rather than selling something this find will never get.
struct RarityEraRow: View {
    enum Content: Equatable {
        case shown(rarity: String?, era: String?)
        case locked
    }

    let content: Content
    let onUnlock: () -> Void

    /// What the row shows, or nil for no row.
    static func content(isPro: Bool, isFreshScan: Bool, hasPhoto: Bool,
                        detail: ValuationDetail?) -> Content? {
        if isPro {
            let rarity = detail?.rarityLabel
            let era = detail?.shownEra
            return rarity == nil && era == nil ? nil : .shown(rarity: rarity, era: era)
        }
        // Without a detail blob (a server older than #87) there is nothing
        // for the purchase's re-read to find thin, so nothing would fill it.
        return isFreshScan && hasPhoto && detail != nil ? .locked : nil
    }

    /// One line inside the value card since 1.12, where it was two
    /// mini-cards under it: "Uncommon · 1990s" for a subscriber, and for a
    /// free user the row's name, a PRO badge, and the paywall on a tap.
    var body: some View {
        switch content {
        case let .shown(rarity, era):
            shownLine(rarity: rarity, era: era)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.spoken(rarity: rarity, era: era))
        case .locked:
            Button(action: onUnlock) {
                lockedLine
            }
            .buttonStyle(.plain)
            .snapHitTarget()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Rarity and era"))
            .accessibilityValue(String(localized: "Pro"))
            .accessibilityHint(String(localized: "A Pro feature. Opens subscription options."))
            .accessibilityAddTraits(.isButton)
        }
    }

    static func spoken(rarity: String?, era: String?) -> String {
        var parts: [String] = []
        if let rarity { parts.append(String(localized: "Rarity: \(rarity)")) }
        if let era { parts.append(String(localized: "Era: \(era)")) }
        parts.append(String(localized: "The AI's read of the photo."))
        return parts.joined(separator: ". ")
    }

    private func shownLine(rarity: String?, era: String?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .snapSymbol(14, weight: .semibold)
                .foregroundStyle(Color.snapTerracottaText)
            Text(verbatim: [rarity, era].compactMap { $0 }.joined(separator: " · "))
                .font(.dmSans(15, weight: .semibold))
                .foregroundStyle(Color.snapEspresso)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text("AI read")
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var lockedLine: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .snapSymbol(14, weight: .semibold)
                .foregroundStyle(Color.snapTerracottaText)
            Text("Rarity and era")
                .font(.dmSans(15, weight: .semibold))
                .foregroundStyle(Color.snapEspresso)
            ProBadge()
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.snapWarmGray)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Photo strip (1.9.2)

/// The scan's photos side by side over the hero, when it has close-ups: the
/// front and each one taken with it. Tapping one puts it in the hero.
struct ResultPhotoStrip: View {
    let front: UIImage?
    let extras: [(kind: ExtraPhotoKind, image: UIImage)]
    /// Nil is the front photo.
    @Binding var selected: ExtraPhotoKind?

    var body: some View {
        HStack(spacing: 8) {
            thumbnail(front, isSelected: selected == nil,
                      label: String(localized: "Front", comment: "Extra photo slot: the item photo")) {
                selected = nil
            }
            ForEach(extras, id: \.kind) { extra in
                thumbnail(extra.image, isSelected: selected == extra.kind, label: extra.kind.title) {
                    selected = extra.kind
                }
            }
        }
    }

    private func thumbnail(_ image: UIImage?, isSelected: Bool, label: String,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Color.snapBorder
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(isSelected ? 1 : 0.5), lineWidth: isSelected ? 2.5 : 1)
            )
            .shadow(color: .black.opacity(0.3), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .snapHitTarget()
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - The headline (1.13)

/// What the value card leads with: one likely price with the range as a
/// second line, or — when one number would claim a precision the estimate
/// does not have — "Not sure" with the range alone.
///
/// Every price is one model estimate (`valuation_source` is "model" on every
/// served answer), so the headline is the model's expected price where the
/// find carries one (`likely_price_usd`, sent on every tier, read through
/// `ScanResult.modelLikelyValue`), and the midpoint of the range, rounded,
/// where it does not. Pure, so the decision is tested rather than eyeballed.
/// It reads the condition-adjusted range the card shows; the condition
/// factor scales both ends alike, so it never changes the width test.
enum ResultHeadline: Equatable {
    case likely(Double)
    case notSure
    /// The range is not money at all (non-finite, negative, or $0–$0): the
    /// card shows it as it always did, with no headline drawn from it.
    case unavailable

    /// high ÷ low at or above which no single number is shown.
    ///
    /// The backend's confidence score (`backend/scan/confidence.py`) treats
    /// a ratio of 1.8 or under as tight and 6 or over as useless; 3 sits near
    /// their geometric middle (√(1.8 × 6) ≈ 3.3), rounded down to lean
    /// towards saying "not sure". It is the cut the quality research proposed
    /// (`03-quality-ideas.md` §4C). A range the server opened from a single
    /// point (×1.5, `promptsafety.py`) stays well under it. `$20–$60` is not
    /// sure; `$40–$60` and `$20–$59` are.
    static let wideRangeRatio: Double = 3.0

    static func decide(low: Double, high: Double, modelLikely: Double?,
                       confidence: String) -> ResultHeadline {
        guard low.isFinite, high.isFinite else { return .unavailable }
        let lo = min(low, high), hi = max(low, high)
        guard lo >= 0, hi > 0 else { return .unavailable }
        if confidence.lowercased() == "low" || isWide(low: lo, high: hi) {
            return .notSure
        }
        // The same tolerance `ScanResult.baselineLikely` allows: a figure
        // outside the range is from another estimate.
        if let modelLikely, modelLikely.isFinite, modelLikely > 0,
           modelLikely >= lo - 0.005, modelLikely <= hi + 0.005 {
            return .likely(modelLikely)
        }
        return .likely(roundedMidpoint(low: lo, high: hi))
    }

    /// A range starting at $0 is as wide as a range can be.
    static func isWide(low: Double, high: Double) -> Bool {
        guard low > 0 else { return true }
        return high / low >= wideRangeRatio
    }

    /// How coarsely a midpoint is rounded: a step that is at most about a
    /// tenth of the figure, so "$45" for a $40–$52 range rather than "$46",
    /// which would read as a figure someone had worked out. $1 under $20,
    /// where $5 would move a $7 midpoint by a third; $5 under $100; $10
    /// under $1,000; $50 above.
    static func roundingStep(for value: Double) -> Double {
        switch value {
        case ..<20: return 1
        case ..<100: return 5
        case ..<1_000: return 10
        default: return 50
        }
    }

    /// The midpoint, rounded to `roundingStep`, and never pushed outside the
    /// range or to $0 by the rounding: then the midpoint itself, which the
    /// currency formatter prints to the dollar.
    static func roundedMidpoint(low: Double, high: Double) -> Double {
        let mid = (low + high) / 2
        let step = roundingStep(for: mid)
        let rounded = (mid / step).rounded() * step
        return rounded >= low && rounded <= high && rounded > 0 ? rounded : mid
    }
}

/// The one next step under "Not sure".
///
/// A label photo is the biggest single lever on an estimate (`AddTagCard`),
/// but it is the Pro tag re-read: offered only where the sheet offers that
/// re-read (`ResultView.offersTagReread`) and only to a subscriber. A free
/// user is told how to take a better photo instead, not sent to the paywall
/// from the sentence that admits the app is unsure; the locked row under
/// "Improve the estimate" is still there. A typed description has no photo
/// to improve, so it suggests one.
enum NotSureNextStep: Equatable {
    case addLabelPhoto
    case clearerPhoto
    case takePhoto

    /// `freeFix`: a free user's first-week fix of this result is open
    /// (1.13), and the label photo is one of its three, so it is offered as
    /// it is to a subscriber.
    static func choose(hasPhoto: Bool, offersTagReread: Bool, isPro: Bool,
                       freeFix: Bool = false) -> NotSureNextStep {
        guard hasPhoto else { return .takePhoto }
        return offersTagReread && (isPro || freeFix) ? .addLabelPhoto : .clearerPhoto
    }

    /// Why there is no number, in one sentence.
    static func reason(hasPhoto: Bool) -> String {
        hasPhoto ? String(localized: "This one's hard to pin down from one photo.",
                          comment: "Result card, under \"Not sure\": why no single price is shown.")
                 : String(localized: "This one's hard to pin down from a description.",
                          comment: "Result card, under \"Not sure\", for an item typed in rather than photographed.")
    }
}
