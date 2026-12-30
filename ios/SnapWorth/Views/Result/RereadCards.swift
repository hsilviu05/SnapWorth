import SwiftUI

// The two cards that offer a re-read, out of `ResultView` (#229, stage 6):
// "Sharpen this estimate" (the tag) and "Why this price" (the full
// breakdown). The re-reads themselves are `ResultViewModel`'s (stage 2), and
// whether each is offered is the sheet's (`offersTagReread`,
// `fullDetailOffer`). These cards take what they show in their initializers,
// read none of the sheet's @State, and ask for the tag camera, the re-read
// and the paywall through closures.

/// The second photo. Identification is what the estimate rests on, and the
/// tag is the biggest single lever on it — which is why "Sharpen this
/// estimate" above so often says "photograph the tag" and, until now, gave
/// the user nowhere to put it.
///
/// Since 1.12 a row of "Improve the estimate" rather than a card with a
/// full-width button: it is one of four ways to correct the estimate, and
/// for a free user it was one of six paywall buttons in a row. A free
/// user's tap still opens the paywall (`.addTag`); the lock says so first.
struct AddTagCard: View {
    let vm: ResultViewModel
    let isPro: Bool
    /// A free user's first-week fix of this result (1.13): the label is
    /// read without a scan, so the row is open as it is for Pro.
    var freeFix = false
    /// The sheet presents `TagCameraSheet`.
    let onAddTag: () -> Void
    let onPaywall: (PaywallTrigger) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                guard !vm.isRescanning else { return }
                if unlocked {
                    vm.tagError = nil
                    onAddTag()
                } else {
                    onPaywall(.addTag)
                }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "tag")
                        .snapSymbol(16, weight: .medium)
                        .foregroundStyle(Color.snapTerracottaText)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sharpen this estimate")
                            .font(.dmSans(15, weight: .semibold))
                            .foregroundStyle(Color.snapEspresso)
                        Text("Photograph the care tag, size label or sole stamp and we'll re-read the item with both photos.")
                            .font(.snapCaption)
                            .foregroundStyle(Color.snapWarmGray)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    trailing
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(vm.isRescanning)
            .snapHitTarget()
            .accessibilityHint(unlocked ? Text("Add the tag")
                                        : Text("A Pro feature. Opens subscription options."))

            if let tagError = vm.tagError {
                Text(tagError)
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapTerracottaText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let tagSuccess = vm.tagSuccess {
                Label(tagSuccess, systemImage: "checkmark.circle.fill")
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapSageText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var unlocked: Bool { isPro || freeFix }

    @ViewBuilder
    private var trailing: some View {
        if vm.isRescanning {
            Text("Re-reading…")
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
        } else {
            Image(systemName: unlocked ? "camera" : "lock.fill")
                .snapSymbol(14, weight: .semibold)
                .foregroundStyle(unlocked ? Color.snapTerracottaText : Color.snapWarmGray)
                .accessibilityHidden(true)
        }
    }
}

/// The panel the backend has been paying for since July: a subscriber's,
/// folded to its title (1.12) so the result stays short; it is the detail
/// behind the number, for whoever wants it. A free user is offered it as the
/// first row of the Pro card (`ProOfferCard`), which replaced the blurred
/// teaser this card used to show them.
struct WhyThisPriceCard: View {
    let result: ScanResult
    /// `result.valuationDetail`, unwrapped by the sheet.
    let detail: ValuationDetail
    /// The sheet's `fullDetailOffer`.
    let offer: FullDetailOffer
    let vm: ResultViewModel
    /// The sheet's `rereadForFullDetail`.
    let onReread: () -> Void

    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 14) {
                ValuationDetailView(detail: detail,
                                    priceFactor: result.conditionPriceFactor,
                                    gradeWasOverridden: result.conditionWasOverridden)
                switch offer {
                case .reread:           fullDetailPrompt
                case .scannedBeforePro: scannedBeforeProNote
                // `.teaserNewScansOnly` is a free user's; it never gets here.
                case .none, .teaserNewScansOnly:
                    EmptyView()
                }
            }
            .padding(.top, 16)
        } label: {
            Text("Why this price")
                .font(.fraunces(20, weight: .bold, relativeTo: .title3))
                .foregroundStyle(Color.snapEspresso)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .tint(Color.snapTerracottaText)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .snapCard()
    }

    /// For a subscriber looking at a fresh result that was saved with only
    /// the free part of the panel. Worded without claiming *why* it is thin,
    /// because the blob cannot say; in practice it is a scan made before Pro.
    ///
    /// It names everything a re-read replaces (`applySharpened`). It said only
    /// that "the estimate may change", and a tap also renames the item and
    /// rewrites its details and listing draft.
    private var fullDetailPrompt: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(FullDetailOffer.rereadPrompt)
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
                .fixedSize(horizontal: false, vertical: true)
            if let fullDetailError = vm.fullDetailError {
                Text(fullDetailError)
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapTerracottaText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            PrimaryButton(title: vm.isRescanning ? "Re-reading…" : "Show the full breakdown") {
                onReread()
            }
            .disabled(vm.isRescanning)
        }
    }

    /// For a subscriber reopening a thin find from My Finds or My Flips,
    /// which is not re-read (`FullDetailOffer`). Without it the panel is a
    /// score, a sentence and a grade, and nothing says that is not all Pro
    /// has to show.
    ///
    /// "Scanned before Pro" names the usual cause. The blob cannot prove it:
    /// a scan the server answered as free while the device was already Pro is
    /// thin too. That is a scan in the moments after a purchase, before the
    /// server has been told, and "before Pro" is how the server saw it.
    private var scannedBeforeProNote: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Scanned before Pro", systemImage: "clock")
                .font(.dmSans(13, weight: .semibold))
                .foregroundStyle(Color.snapEspresso)
            Text("The full breakdown is only available for new scans. This find keeps the summary it was saved with.")
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Not this item?" (1.11): the user types what the item actually is, and
/// the stored photo is re-read with that as its identity. Collapsed to one
/// line until asked for, because most reads are right and this sits on every
/// fresh result. The re-read is `ResultViewModel.correctIdentity`.
///
/// "Could also be" (1.11) sits at the top of it: up to two other names the
/// scan says the item may have. Seeing them is free; tapping one is the same
/// corrected re-read as typing it, so it is Pro on the same terms.
struct FixItemCard: View {
    let vm: ResultViewModel
    let isPro: Bool
    /// A free user's first-week fix of this result (1.13): typing the name
    /// or tapping an alternative re-values without a scan, so both are open
    /// as they are for Pro.
    var freeFix = false
    /// The scan's `alternativeIdentities`.
    var alternatives: [String] = []
    /// Runs the re-read with the typed identity.
    let onCorrect: (String) -> Void
    /// Runs the re-read with one of `alternatives`.
    var onChooseAlternative: (String) -> Void = { _ in }
    let onPaywall: (PaywallTrigger) -> Void

    @State private var isOpen = false
    @State private var text = ""
    @FocusState private var fieldFocused: Bool

    private var sendable: Bool { ScanAPIClient.isSendableDescription(text) }
    private var unlocked: Bool { isPro || freeFix }
    /// Only names the server would take back as a correction.
    private var choices: [String] {
        Array(alternatives.filter(ScanAPIClient.isSendableDescription).prefix(2))
    }
    /// Open, or still carrying the outcome of a re-read.
    private var expanded: Bool { isOpen || vm.identityError != nil || vm.identitySuccess != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !choices.isEmpty {
                couldAlsoBe
            }
            if expanded {
                HStack {
                    Text("Not this item?")
                        .snapSectionHeader()
                    Spacer()
                    if !unlocked { proLock }
                }
                Text("Type the brand and model, and we'll re-value it from the same photo.")
                    .font(.snapBody)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
                TextField("e.g. Carhartt Detroit jacket", text: $text)
                    .font(.dmSans(15, weight: .medium))
                    .foregroundStyle(Color.snapEspresso)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($fieldFocused)
                    .padding(12)
                    .background(Color.snapBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onChange(of: text) { _, new in
                        // The server's own cap (`prompts.MAX_DESCRIPTION`).
                        if new.count > ScanAPIClient.maxDescriptionLength {
                            text = String(new.prefix(ScanAPIClient.maxDescriptionLength))
                        }
                    }
                    .accessibilityLabel("What the item is")

                if let error = vm.identityError {
                    Text(error)
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapTerracottaText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let success = vm.identitySuccess {
                    Label(success, systemImage: "checkmark.circle.fill")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapSageText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                PrimaryButton(title: vm.isRescanning ? "Re-reading…" : "Re-value") {
                    guard !vm.isRescanning else { return }
                    fieldFocused = false
                    if unlocked {
                        vm.identityError = nil
                        onCorrect(text)
                    } else {
                        onPaywall(.fixItem)
                    }
                }
                .disabled(vm.isRescanning || (unlocked && !sendable))
            } else {
                Button {
                    isOpen = true
                    fieldFocused = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "pencil")
                        Text("Not this item? Fix it")
                    }
                    .font(.dmSans(14, weight: .semibold))
                    .foregroundStyle(Color.snapTerracottaText)
                }
                .buttonStyle(.plain)
                .snapHitTarget()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Since 1.12 these rows sit inside "Improve the estimate", whose one Pro
    /// offer is the Pro card further down; a lock, not a second PRO badge,
    /// says a free user's tap opens the paywall (`.fixItem`).
    private var proLock: some View {
        Image(systemName: "lock.fill")
            .snapSymbol(13, weight: .semibold)
            .foregroundStyle(Color.snapWarmGray)
            .accessibilityLabel("Pro feature")
    }

    private var couldAlsoBe: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Could also be")
                    .snapSectionHeader()
                Spacer()
                if !unlocked { proLock }
            }
            Text("Tap the right one and we'll re-value it from the same photo.")
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(choices, id: \.self) { name in
                Button {
                    guard !vm.isRescanning else { return }
                    if unlocked {
                        vm.identityError = nil
                        onChooseAlternative(name)
                    } else {
                        onPaywall(.fixItem)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(name)
                            .font(.dmSans(15, weight: .medium))
                            .foregroundStyle(Color.snapEspresso)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .foregroundStyle(Color.snapTerracottaText)
                            .accessibilityHidden(true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.snapBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(vm.isRescanning)
                .accessibilityLabel(Text("Re-value as \(name)"))
            }
        }
    }
}

/// The line over the fixes while a free user's first-week fix is open
/// (1.13), once for all three: they are one fix between them.
struct FreeFixNote: View {
    var body: some View {
        Label {
            Text("Free this week: fix it once without using a scan.")
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "gift")
                .accessibilityHidden(true)
        }
        .font(.snapCaption)
        .foregroundStyle(Color.snapSageText)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
