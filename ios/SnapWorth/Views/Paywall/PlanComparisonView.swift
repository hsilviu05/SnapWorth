import SwiftUI

// MARK: - Free vs Pro: what each plan includes, and when it is offered

/// The Free vs Pro table, and when a new free user is shown it by itself.
///
/// Once, on the first launch or return to the app on a later day than the
/// install, and only with a saved find: someone who has valued something has
/// seen what the free plan does and has a reason to read the other column.
/// Not in the install session, which already has onboarding, the AI consent,
/// the camera permission and the first result's Pro card — and the paywall
/// that used to open by itself there sold nothing (`FirstResultOffer`).
///
/// Only installs from 1.9.2 on: an existing user has no install date here, so
/// the update brings them What's New, with a link to this, instead of both.
/// Never a subscriber.
enum PlanComparison {
    /// The install's date, written by `WhatsNew.recordLaunch` on a fresh
    /// install only. Its absence is what keeps existing users out.
    static let installDateKey = "planComparisonInstallDate"
    /// Set when the table has been shown by itself. Opening it from Settings
    /// or What's New does not count: those were asked for.
    static let shownKey = "planComparisonShown"

    static func recordInstall(defaults: UserDefaults = .standard, now: Date = Date()) {
        guard defaults.object(forKey: installDateKey) == nil else { return }
        defaults.set(now, forKey: installDateKey)
    }

    static func isDue(isPro: Bool, hasSavedFinds: Bool, now: Date = Date(),
                      calendar: Calendar = .current,
                      defaults: UserDefaults = .standard) -> Bool {
        guard !isPro, hasSavedFinds, !defaults.bool(forKey: shownKey),
              let installed = defaults.object(forKey: installDateKey) as? Date,
              now > installed else { return false }
        return !calendar.isDate(installed, inSameDayAs: now)
    }

    static func markShown(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: shownKey)
    }

    /// Where the table was opened from, for `plan_comparison_shown`.
    enum Source: String {
        /// By itself, on a later day (`isDue`).
        case launch
        case settings
        /// "Compare Free and Pro" on the release notes.
        case whatsNew = "whats_new"
        /// "See everything in Pro" under the paywall's four benefits (1.12).
        /// Already over the paywall, so its button goes back to it rather
        /// than opening another.
        case paywall
    }

    // ── The table ────────────────────────────────────────────────────────────

    enum Cell: Equatable {
        case included
        case notIncluded
        /// Included, with a limit or a qualifier, in a few words.
        case limited(String)
    }

    struct Row: Equatable {
        let icon: String
        let feature: String
        let free: Cell
        let pro: Cell
    }

    /// The paywall rows the free plan also has some of, by icon. They appear
    /// once, in `sharedRows`, with the free plan's limit; every other paywall
    /// row is Pro only.
    static let sharedIcons: Set<String> = [
        "infinity", "square.and.arrow.up", "bubble.left.and.bubble.right.fill",
    ]

    /// What both plans have, each with the free plan's real limit: the
    /// server's daily allowance (`Config.freeScansAllowed`, which matches
    /// `FREE_SCANS_PER_DAY`), Ask Tag's weekly question (`AskTagPreview`) and
    /// the ledger's sold-flip cap (`Config.ledgerFreeSoldCap`).
    static var sharedRows: [Row] {
        [
            Row(icon: "infinity",
                feature: String(localized: "Value items from a photo or a description"),
                free: .limited(String(localized: "\(Config.freeScansAllowed) a day")),
                pro: .limited(String(localized: "Unlimited"))),
            Row(icon: "bag.fill",
                feature: String(localized: "Save every find in My Finds"),
                free: .included, pro: .included),
            Row(icon: "arrow.left.arrow.right",
                feature: String(localized: "Thrift Flip profit check"),
                free: .included, pro: .included),
            Row(icon: "questionmark.circle",
                feature: String(localized: "Daily guess"),
                free: .included, pro: .included),
            Row(icon: "bubble.left.and.bubble.right.fill",
                feature: String(localized: "Ask Tag — tips and answers on pricing and listing each find"),
                free: .limited(String(localized: "1 question a week")),
                pro: .included),
            Row(icon: "square.and.arrow.up",
                feature: String(localized: "My Flips profit ledger"),
                free: .limited(String(localized: "Latest \(Config.ledgerFreeSoldCap) sales")),
                pro: .limited(String(localized: "Every sale, and CSV export"))),
        ]
    }

    /// New in 1.9.2, Pro only (the extra photos and the Rarity and Era
    /// chips). Not paywall rows: their gates lead with existing ones.
    static var newProRows: [Row] {
        [
            Row(icon: "photo.stack",
                feature: String(localized: "Extra photos — a tag or label and a flaw close-up with each scan"),
                free: .notIncluded, pro: .included),
            Row(icon: "hourglass",
                feature: String(localized: "Rarity and era"),
                free: .notIncluded, pro: .included),
        ]
    }

    /// Every row. The Pro-only part is the paywall's own list
    /// (`PaywallCopy.benefits`), so a gate added there appears here without
    /// anyone remembering to, and nothing here claims a gate that is not one.
    static var rows: [Row] {
        let proOnly = PaywallCopy.benefits
            .filter { !sharedIcons.contains($0.icon) }
            .map { Row(icon: $0.icon, feature: $0.text, free: .notIncluded, pro: .included) }
        return sharedRows + proOnly + newProRows
    }

    /// The line under "See Pro plans": what Pro costs, straight from
    /// StoreKit, and the free trial only when StoreKit says this account can
    /// start one (`IntroOffer.isFree`). The paywall it opens carries the full
    /// terms. Nil until the yearly plan has loaded, rather than a price that
    /// is not one.
    static func priceLine(yearly: PlanPricing?) -> String? {
        guard let yearly, yearly.displayPrice != "—" else { return nil }
        if let offer = yearly.introductoryOffer, offer.isFree {
            let regular = String(localized: "\(yearly.displayPrice)/year")
            return String(localized: "Free for \(PaywallCopy.duration(offer)), then \(regular). Cancel anytime.")
        }
        return PaywallCopy.subheadline(isYearly: true, price: yearly.displayPrice,
                                       offer: yearly.introductoryOffer)
    }
}

// MARK: - The sheet

/// Free and Pro side by side, ending in the existing paywall.
///
/// It sells nothing itself: no price is tapped here, and "See Pro plans"
/// opens `PaywallView`, which states every plan, the trial and the renewal
/// terms, in place of the table and in the same sheet, so closing the paywall
/// closes both.
struct PlanComparisonView: View {
    let purchaseService: any PurchaseService
    let source: PlanComparison.Source
    @Environment(\.dismiss) private var dismiss
    @State private var showPaywall = false
    /// Read from the service as `PaywallView` does, for the same reason: a
    /// service held in a `let` registers no dependency on its prices.
    @State private var yearly: PlanPricing?

    init(purchaseService: any PurchaseService, source: PlanComparison.Source) {
        self.purchaseService = purchaseService
        self.source = source
        _yearly = State(initialValue: purchaseService.pricing[Config.yearlyProductID])
    }

    var body: some View {
        if showPaywall {
            PaywallView(purchaseService: purchaseService, trigger: .comparePlans)
                .transition(.opacity)
        } else {
            table
                .transition(.opacity)
                .onAppear {
                    Analytics.shared.track(.planComparisonShown(source: source.rawValue))
                }
                .task {
                    if !purchaseService.isPricingLoaded || purchaseService.pricing.isEmpty {
                        await purchaseService.reloadProducts()
                    }
                    yearly = purchaseService.pricing[Config.yearlyProductID]
                }
        }
    }

    private var table: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top) {
                        Text("Free and Pro")
                            .font(.fraunces(32, weight: .bold, relativeTo: .largeTitle))
                            .foregroundStyle(Color.snapEspresso)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .snapSymbol(14, weight: .semibold)
                                .foregroundStyle(Color.snapWarmGray)
                                .padding(10)
                                .background(Color.snapBorder)
                                .clipShape(Circle())
                        }
                        .snapHitTarget()
                        .accessibilityLabel("Close")
                    }
                    .padding(.top, 32)

                    VStack(spacing: 0) {
                        header
                        ForEach(PlanComparison.rows, id: \.feature) { row in
                            Divider().overlay(Color.snapBorder)
                            ComparisonRow(row: row)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.snapCard)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                    Text(PaywallCopy.fairUse)
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }

            VStack(spacing: 8) {
                PrimaryButton(title: "See Pro plans") {
                    if source == .paywall {
                        // The plans are on the sheet underneath.
                        dismiss()
                    } else {
                        withAnimation(.easeInOut(duration: 0.25)) { showPaywall = true }
                    }
                }
                if let line = PlanComparison.priceLine(yearly: yearly) {
                    Text(line)
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .background(Color.snapBackground)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Spacer()
            Text("Free")
                .frame(width: ComparisonRow.columnWidth)
            Text("Pro")
                .frame(width: ComparisonRow.columnWidth)
                .foregroundStyle(Color.snapTerracottaText)
        }
        .font(.snapLabel)
        .foregroundStyle(Color.snapWarmGray)
        .padding(.vertical, 10)
        .accessibilityHidden(true)
    }
}

private struct ComparisonRow: View {
    static let columnWidth: CGFloat = 76
    let row: PlanComparison.Row

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: row.icon)
                .snapSymbol(15, weight: .medium)
                .foregroundStyle(Color.snapSageText)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(row.feature)
                .font(.snapBody)
                .foregroundStyle(Color.snapEspresso)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            cell(row.free)
            cell(row.pro)
        }
        .padding(.vertical, 12)
        // One stop per row, read as a sentence: "Daily guess. Free: included.
        // Pro: included."
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.feature)
        .accessibilityValue(String(localized: "Free: \(spoken(row.free)). Pro: \(spoken(row.pro))."))
    }

    @ViewBuilder
    private func cell(_ cell: PlanComparison.Cell) -> some View {
        Group {
            switch cell {
            case .included:
                Image(systemName: "checkmark.circle.fill")
                    .snapSymbol(18, weight: .semibold)
                    .foregroundStyle(Color.snapSageText)
            case .notIncluded:
                Image(systemName: "minus")
                    .snapSymbol(14, weight: .semibold)
                    .foregroundStyle(Color.snapWarmGray)
            case .limited(let text):
                Text(text)
                    .font(.dmSans(12, weight: .semibold, relativeTo: .caption))
                    .foregroundStyle(Color.snapEspresso)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: Self.columnWidth)
    }

    private func spoken(_ cell: PlanComparison.Cell) -> String {
        switch cell {
        case .included: return String(localized: "included")
        case .notIncluded: return String(localized: "not included")
        case .limited(let text): return text
        }
    }
}
