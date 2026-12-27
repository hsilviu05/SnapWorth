import SwiftUI

// ═══════════════════════════════════════════════════════════════════
// MARK: - Tag's tips (Pro)
// ═══════════════════════════════════════════════════════════════════
//
// Tag, the mascot, gives one piece of resale advice on a result. Each tip is
// picked on the device from facts the find already has: its status, what was
// paid, the price range, the confidence and the number of sold listings. No
// request is made and no model is asked, so this sends nothing anywhere and
// costs nothing to run.

/// One piece of advice Tag can give, and the face it gives it with.
enum TagTip: String, CaseIterable {
    case sold
    case underwater
    case lowConfidence
    case doubled
    case fewSales
    case manySales
    case highValue
    case photos

    /// Settings' "Tag's tips" toggle. On by default. Off hides the card for
    /// Pro and free users alike.
    static let preferenceKey = "snapworth_tag_tips"

    /// A likely value at or above this counts as a higher-value find.
    static let highValueThreshold: Double = 150

    /// What a tip is chosen from. Kept apart from `ScanResult` so the rules
    /// can be tested without a SwiftData store.
    struct Facts: Equatable {
        var status: FlipStatus
        var confidence: String
        var paid: Double?
        var likely: Double
        var high: Double
        var soldListings: Int
    }

    /// Every tip that applies, most useful first. Never empty: `.photos`
    /// applies to anything not yet sold.
    static func tips(for facts: Facts) -> [TagTip] {
        // Once it has sold, listing advice is beside the point.
        if facts.status == .sold { return [.sold] }

        // A paid price of zero is a free find: no cost to compare against.
        let paid = facts.paid.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        var tips: [TagTip] = []
        if let paid, paid > facts.high { tips.append(.underwater) }
        if facts.confidence.lowercased() == "low" { tips.append(.lowConfidence) }
        if let paid, facts.likely >= paid * 2 { tips.append(.doubled) }
        // Zero means the scan had no sold listings to report, not that none
        // exist, so it says nothing either way.
        if (1..<5).contains(facts.soldListings) { tips.append(.fewSales) }
        if facts.soldListings >= 20 { tips.append(.manySales) }
        if facts.likely >= highValueThreshold { tips.append(.highValue) }
        tips.append(.photos)
        return tips
    }

    var mood: TagMascot.Mood {
        switch self {
        case .sold, .doubled: .joy
        case .underwater, .lowConfidence, .highValue: .wow
        case .fewSales, .manySales, .photos: .happy
        }
    }

    var message: String {
        switch self {
        case .sold:
            String(localized: "Sold! Nice flip. Scan your next find while you're on a roll.")
        case .underwater:
            String(localized: "You paid more than this usually sells for. Bundling it with something similar can make it worth listing.")
        case .lowConfidence:
            String(localized: "I'm not sure about this one. A close-up of the label or care tag will sharpen the estimate.")
        case .doubled:
            String(localized: "That's at least double what you paid. Worth listing soon.")
        case .fewSales:
            String(localized: "Only a few recent sales to compare. Start near the top of the range; you can always lower it.")
        case .manySales:
            String(localized: "Plenty of these sell. Price near the middle of the range to sell it quickly.")
        case .highValue:
            String(localized: "A higher-value find. Buyers look closely, so photograph the label and every flaw.")
        case .photos:
            String(localized: "Listings with four or more daylight photos tend to sell faster.")
        }
    }
}

extension TagTip.Facts {
    init(_ result: ScanResult) {
        self.init(status: result.status,
                  confidence: result.confidence,
                  paid: result.paidPrice,
                  likely: result.likelyValue,
                  high: result.displayValueHigh,
                  soldListings: result.soldListingsCount)
    }
}

/// "Tag's tips" on a subscriber's result (1.12: a section of the tools
/// card). Tag gives a tip and can be tapped for the next; the way to ask
/// Tag a question is a row under it (`AskTagLink`). A free user meets Tag
/// in the Pro card instead: a row naming Ask Tag, and the weekly free
/// question under its button.
struct TagTipsSection: View {
    let result: ScanResult
    /// The Ask Tag sheet's "Keep asking with Pro", which a subscriber does
    /// not see; kept so a lapsed subscription mid-sheet still has a way in.
    let onPaywall: (PaywallTrigger) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var appeared = false
    @State private var hops = 0

    private var tips: [TagTip] { TagTip.tips(for: TagTip.Facts(result)) }

    /// Modulo because the list can shrink under the index: marking the find
    /// sold while the card is on screen leaves one tip.
    private var tip: TagTip {
        let tips = tips
        return tips[index % tips.count]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tag's tips")
                .snapSectionHeader()
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .center, spacing: 12) {
                Button(action: nextTip) {
                    TagMascot(mood: tip.mood, height: 48)
                        .modifier(TagHop(trigger: hops))
                        .scaleEffect(appeared ? 1 : 0.4, anchor: .bottom)
                        .opacity(appeared ? 1 : 0)
                }
                .buttonStyle(.plain)
                .snapHitTarget()
                // Tag is decorative; the button is for the next tip, and is
                // only offered to VoiceOver when there is one.
                .accessibilityLabel("Next tip")
                .accessibilityHidden(tips.count < 2)

                Text(tip.message)
                    .font(.snapBody)
                    .foregroundStyle(Color.snapEspresso)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(tip.rawValue)
                    .transition(reduceMotion ? AnyTransition.opacity
                                : AnyTransition.opacity.combined(with: .move(edge: .trailing)))
                    .padding(12)
                    .background(Color.snapBackground,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .opacity(appeared ? 1 : 0)
                    .offset(x: appeared || reduceMotion ? 0 : -12)
            }

            if tips.count > 1 {
                Text("Tap Tag for another tip")
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .accessibilityHidden(true)
            }

            AskTagLink(result: result, isPro: true, alignment: .leading, onPaywall: onPaywall)
        }
        .onAppear {
            guard !appeared else { return }
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.6).delay(0.2)) {
                    appeared = true
                }
            }
        }
    }

    private func nextTip() {
        Haptics.selection()
        hops += 1
        guard tips.count > 1 else { return }
        withAnimation(reduceMotion ? nil : .snappy) {
            index = (index + 1) % tips.count
        }
    }
}

/// The way into Ask Tag (`AskTagView`) from a result, as a text row:
/// "Ask Tag a question" or "Continue with Tag" for a subscriber; for a free
/// user the weekly free question (`AskTagPreview`), or the answer it got,
/// which reopens with the way to keep going.
struct AskTagLink: View {
    let result: ScanResult
    let isPro: Bool
    var alignment: Alignment = .center
    let onPaywall: (PaywallTrigger) -> Void

    @State private var showAskTag = false
    /// Set by the preview sheet's "Keep asking with Pro"; the paywall opens
    /// once the sheet has gone, since one sheet cannot present over another
    /// from here.
    @State private var paywallAfterAskTag = false

    /// Whether there is anything to open: always for a subscriber; for a free
    /// user, a question still to spend this week, or an answer to reread.
    static func isOffered(isPro: Bool, result: ScanResult) -> Bool {
        isPro || result.askTagData != nil || AskTagPreview.isAvailable()
    }

    private var title: LocalizedStringKey {
        if isPro {
            return result.askTagData == nil ? "Ask Tag a question" : "Continue with Tag"
        }
        return result.askTagData == nil ? "Ask Tag one question free" : "See Tag's answer"
    }

    var body: some View {
        Button {
            showAskTag = true
        } label: {
            Label(title, systemImage: "bubble.left.and.bubble.right")
                .font(.dmSans(15, weight: .semibold))
                .foregroundStyle(Color.snapTerracottaText)
                .frame(maxWidth: .infinity, alignment: alignment)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .snapHitTarget()
        .sheet(isPresented: $showAskTag, onDismiss: {
            if paywallAfterAskTag {
                paywallAfterAskTag = false
                onPaywall(.tagTips)
            }
        }) {
            AskTagView(result: result, isPreview: !isPro, onClose: { showAskTag = false },
                       onUpgrade: {
                           paywallAfterAskTag = true
                           showAskTag = false
                       })
        }
    }
}

/// Tag hops and wobbles each time `trigger` changes. Nothing under Reduce
/// Motion.
private struct TagHop: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Int

    private struct Frame {
        var lift: CGFloat = 0
        var tilt: Double = 0
    }

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: Frame(), trigger: trigger) { view, frame in
                view
                    .rotationEffect(.degrees(frame.tilt), anchor: .bottom)
                    .offset(y: frame.lift)
            } keyframes: { _ in
                KeyframeTrack(\.lift) {
                    SpringKeyframe(-16, duration: 0.18)
                    SpringKeyframe(0, duration: 0.35, spring: .bouncy)
                }
                KeyframeTrack(\.tilt) {
                    LinearKeyframe(-8, duration: 0.1)
                    LinearKeyframe(8, duration: 0.15)
                    SpringKeyframe(0, duration: 0.3, spring: .bouncy)
                }
            }
        }
    }
}
