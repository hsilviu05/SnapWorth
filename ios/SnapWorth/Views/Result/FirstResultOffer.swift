import SwiftUI

// MARK: - When the first result offers Pro

/// Whether a result is the first-result Pro moment (`ProOfferCard` carries it
/// since 1.12; it was `FirstResultOfferCard`): a free user's first fresh
/// result, once.
///
/// This replaced a full-screen paywall that opened by itself as the first
/// result's sheet closed (trigger `onboarding`). It led with the trial and a
/// list of ten features, none of them about the find just valued, and in the
/// 28 days to 17 Nov 2026 it had 100 views and no trial or purchase, while
/// the paywalls opened from something the user tapped all sold. So the offer
/// moved into the result, beside the find, and opens the paywall only when
/// tapped.
///
/// A value rather than conditions in the view, so who sees it is tested
/// directly.
enum FirstResultOffer {
    /// Set once the card has been on screen. The key the full-screen paywall
    /// used, on purpose: someone who already met that one is not offered Pro
    /// a second time as a "first" result.
    static let seenKey = "hasSeenFirstResultPaywall"

    /// A fresh scan only (`ResultView.isFreshScan`): a find reopened from My
    /// Finds or My Flips is not a first result. A typed item counts: the card
    /// promises nothing a photo is needed for.
    static func isOffered(isPro: Bool, isFreshScan: Bool, alreadySeen: Bool) -> Bool {
        !isPro && isFreshScan && !alreadySeen
    }

    /// What Pro does with this find, in the card's order. The first row is
    /// what the paywall it opens leads with (`PaywallCopy.pitch(for:
    /// .firstResult)`).
    static var rows: [PaywallCopy.Benefit] {
        [
            PaywallCopy.Benefit(icon: "cart.fill",
                                text: String(localized: "Turn it into a ready-to-post listing")),
            PaywallCopy.Benefit(icon: "bubble.left.and.bubble.right.fill",
                                text: String(localized: "Ask Tag how to price and sell it")),
            PaywallCopy.Benefit(icon: "infinity",
                                text: String(localized: "Scan the rest of your finds, with no daily limit")),
        ]
    }
}

// MARK: - The card

/// "Do more with this find" (1.12): a free user's one Pro offer on a result.
///
/// It replaced seven cards in a row under the price — the "Why this price"
/// teaser, `FirstResultOfferCard`, the locked "Sharpen this estimate" and
/// "Could also be", the Legit check, Tag's tips and Snap → Sell teasers —
/// each with its own PRO badge and its own big paywall button, so that none
/// of them stood out and the free next step was two screens down. Now the
/// things Pro would do with this find are rows, there is one badge and one
/// button, and the sheet decides which rows apply (`rows(for:…)`).
struct ProOfferCard: View {
    struct Row: Identifiable, Equatable {
        let id: String
        let icon: String
        let title: String
        let detail: String
    }

    let rows: [Row]
    /// "3 days" when StoreKit says this account can take the free trial, for
    /// the button. Nil reads "See Pro plans".
    let trialDuration: String?
    /// What the button reports the paywall as opened from — see
    /// `ResultView.proOfferTrigger`.
    let trigger: PaywallTrigger
    /// The find, when the weekly free Ask Tag question (or the answer it got)
    /// is on offer under the button; nil for none.
    let askTag: ScanResult?
    let onPaywall: (PaywallTrigger) -> Void

    /// The rows for this find, most useful first, at most four.
    ///
    /// - "Why this price" only where buying shows it (`showsBreakdown`).
    /// - Listings always: every find can be listed.
    /// - Legit check only for a brand that is commonly faked, and not once
    ///   the find has a read.
    /// - Ask Tag unless Tag's tips are off in Settings.
    static func rows(for result: ScanResult, showsBreakdown: Bool, showsAskTag: Bool) -> [Row] {
        var rows: [Row] = []
        if showsBreakdown {
            rows.append(Row(id: "breakdown", icon: "chart.line.uptrend.xyaxis",
                            title: String(localized: "Why this price"),
                            detail: String(localized: "The four price points and what moves them")))
        }
        rows.append(Row(id: "listings", icon: "cart.fill",
                        title: String(localized: "Listings for eBay, Depop, Vinted and more"),
                        detail: String(localized: "Tailored title, price and a clean photo")))
        if result.legitRead == nil, LegitBrands.isCommonlyFaked(result.brand) {
            rows.append(Row(id: "legit", icon: "checkmark.seal.fill",
                            title: String(localized: "Legit check"),
                            detail: String(localized: "\(result.brand) is often faked. Check the stitching and hardware.")))
        }
        if showsAskTag {
            rows.append(Row(id: "tag", icon: "bubble.left.and.bubble.right.fill",
                            title: String(localized: "Ask Tag"),
                            detail: String(localized: "How to price it, where it sells fastest")))
        }
        return Array(rows.prefix(4))
    }

    private var buttonTitle: LocalizedStringKey {
        if let trialDuration { return "Try Pro free for \(trialDuration)" }
        return "See Pro plans"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 8) {
                Text("Do more with this find")
                    .font(.fraunces(20, weight: .bold, relativeTo: .title3))
                    .foregroundStyle(Color.snapEspresso)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                ProBadge()
            }

            VStack(alignment: .leading, spacing: 14) {
                ForEach(rows) { row in
                    rowView(row)
                }
            }

            PrimaryButton(title: buttonTitle) {
                onPaywall(trigger)
            }

            if let askTag {
                AskTagLink(result: askTag, isPro: false, onPaywall: onPaywall)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The tint over the card colour, so it reads the same over the cream
        // page in light mode and the dark one at night.
        .background(Color.snapTerracotta.opacity(0.08))
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.snapTerracotta.opacity(0.25), lineWidth: 1)
        )
        .shadow(color: Color.snapCardShadow.opacity(0.08), radius: 24, x: 0, y: 8)
    }

    private func rowView(_ row: Row) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: row.icon)
                .snapSymbol(15, weight: .semibold)
                .foregroundStyle(Color.snapTerracottaText)
                .frame(width: 32, height: 32)
                .background(Color.snapBackground,
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(.dmSans(15, weight: .semibold))
                    .foregroundStyle(Color.snapEspresso)
                    .fixedSize(horizontal: false, vertical: true)
                Text(row.detail)
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Legit check, compact (1.12)

/// The Legit check on a subscriber's result, as a section of the tools card
/// rather than a card with a full-width button of its own. Offered on the
/// terms of `LegitCheckCard.isOffered`; a find that already has a read shows
/// it, with the way to check again. A free user sees this only for a read
/// they made while subscribed, and checking again opens the paywall.
struct LegitCheckSection: View {
    let result: ScanResult
    let isPro: Bool
    /// The sheet presents `LegitCheckFlow`.
    let onStart: () -> Void
    let onPaywall: (PaywallTrigger) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Legit check")
                .snapSectionHeader()
                .accessibilityAddTraits(.isHeader)

            if let read = result.legitRead {
                LegitReadSummary(read: read)
                rowButton("Check again", icon: "arrow.clockwise")
            } else {
                Text("Photograph the logo, the inside label, the stitching and the hardware, and we'll look for the usual signs of a replica.")
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
                rowButton("Start a legit check", icon: "checkmark.seal")
            }
        }
    }

    private func rowButton(_ title: LocalizedStringKey, icon: String) -> some View {
        Button {
            if isPro { onStart() } else { onPaywall(.legitCheck) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .accessibilityHidden(true)
                Text(title)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.snapWarmGray)
                    .accessibilityHidden(true)
            }
            .font(.dmSans(15, weight: .semibold))
            .foregroundStyle(Color.snapTerracottaText)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .snapHitTarget()
    }
}
