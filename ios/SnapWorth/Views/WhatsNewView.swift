import SwiftUI
import UIKit

// MARK: - What a launch shows by itself

/// The one sheet, if any, that the main app opens by itself on a launch: the
/// release notes for someone who has just updated, or the Free vs Pro table
/// for a new free user who has come back.
///
/// At most one per launch, and What's New first: it is about this version and
/// stops being true at the next, while the table can wait a launch. A new
/// install never has release notes for the version it installed, so in
/// practice the two meet only when a new user's second day is also an update.
enum LaunchAnnouncement: Identifiable, Equatable {
    case whatsNew(WhatsNew.Release)
    case planComparison

    var id: String {
        switch self {
        case .whatsNew(let release): return "whatsNew-\(release.version)"
        case .planComparison: return "planComparison"
        }
    }

    static func next(whatsNew: WhatsNew.Release?, comparisonDue: Bool) -> LaunchAnnouncement? {
        if let whatsNew { return .whatsNew(whatsNew) }
        return comparisonDue ? .planComparison : nil
    }

    /// A deep link from outside brought the user in since the app last went
    /// to the background: a widget, notification, share, Siri or store link.
    /// They came for that, not for a sheet. Set where every such route is
    /// posted (`SnapWorthApp.open`, `scanSharedImage`) rather than where it is
    /// received, because on a cold launch it can be posted before
    /// `MainTabView` is listening.
    static var routeArrivedThisForeground = false

    /// `ScanView` is valuing something. Its result sheet is presented from
    /// the Scan tab's own state, and SwiftUI drops it if this sheet is up.
    static var isScanInFlight = false

    /// Whether anything is already presented over the app: a sheet, a cover,
    /// an alert or the camera's own UI. Each tab presents from its own private
    /// state, so asking UIKit is the only way to know from up here; a sheet
    /// opened on top of one of those is dropped by SwiftUI.
    @MainActor
    static var isAnythingPresented: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.isKeyWindow && $0.rootViewController?.presentedViewController != nil }
    }
}

// MARK: - Release notes

/// "What's New", shown once per version to someone who used the app before
/// updating to it.
///
/// Who has updated is decided at launch, before onboarding can run: a person
/// who had finished onboarding before this build existed is an existing user.
/// Anyone else is a new install, and the version they installed is recorded
/// as already seen, so they are never told what is "new" in the app they have
/// just met.
enum WhatsNew {
    /// The last version whose notes were shown, or decided against.
    static let lastVersionKey = "whatsNewLastVersion"
    /// `RootView`'s own key, read directly because this runs before any view.
    static let onboardedKey = "hasCompletedOnboarding"

    struct Item: Equatable {
        let icon: String
        let title: String
        let detail: String
        /// Marked with the Pro badge. Shown to everyone: a subscriber is
        /// told what they have, and a free user is not sold something by
        /// omission of the badge.
        let isPro: Bool
    }

    struct Release: Equatable {
        let version: String
        let items: [Item]
    }

    /// The notes for each version that has some. A version with none (most
    /// patch releases) shows nothing, and is recorded as seen.
    static var releases: [Release] {
        [
            Release(version: "1.13.0", items: [
                Item(icon: "tag",
                     title: String(localized: "One price first"),
                     detail: String(localized: "Each result leads with its likeliest price and the usual range. When one photo can't settle it, it says so."),
                     isPro: false),
                Item(icon: "moon.stars",
                     title: String(localized: "Free scans at midnight"),
                     detail: String(localized: "Your free scan comes back at midnight where you are."),
                     isPro: false),
                Item(icon: "checklist",
                     title: String(localized: "Your trial, step by step"),
                     detail: String(localized: "On a free trial, a short list on the camera shows what to try, with a recap before it ends."),
                     isPro: false),
            ]),
            Release(version: "1.12.1", items: [
                Item(icon: "square.grid.2x2",
                     title: String(localized: "Your finds come first"),
                     detail: String(localized: "My Finds opens on your items, with their total value at the top."),
                     isPro: false),
                Item(icon: "chart.bar.xaxis",
                     title: String(localized: "Profit at a glance"),
                     detail: String(localized: "My Flips shows your profit and your items. The stats and the six-month chart are in Insights."),
                     isPro: false),
                Item(icon: "gearshape",
                     title: String(localized: "A tidier Settings"),
                     detail: String(localized: "The switches you change most are at the top, grouped the way you'd look for them."),
                     isPro: false),
                Item(icon: "bell",
                     title: String(localized: "A reminder to guess"),
                     detail: String(localized: "Like the Daily guess? Tap Remind me under today's answer and we'll tell you when the next one is ready."),
                     isPro: false),
            ]),
            Release(version: "1.12.0", items: [
                Item(icon: "rectangle.stack",
                     title: String(localized: "A calmer result"),
                     detail: String(localized: "Your price first, then your next step, with everything that sharpens the estimate in one place."),
                     isPro: false),
                Item(icon: "camera",
                     title: String(localized: "A simpler camera"),
                     detail: String(localized: "Photo, Haul, Rack and Flip sit under the viewfinder. Everything else is behind the ••• button."),
                     isPro: false),
                Item(icon: "checklist",
                     title: String(localized: "Every box counts"),
                     detail: String(localized: "Ticking stains, damage or missing parts now always lowers the estimate."),
                     isPro: false),
            ]),
            Release(version: "1.11.0", items: [
                Item(icon: "tag",
                     title: String(localized: "Pay up to"),
                     detail: String(localized: "In Thrift Flip, see the most you can pay for an item and still make the profit you want."),
                     isPro: false),
                Item(icon: "questionmark.circle",
                     title: String(localized: "Could also be"),
                     detail: String(localized: "If the photo could be another item, the result shows up to two other matches. Re-valuing as one of them is Pro."),
                     isPro: false),
                Item(icon: "checklist",
                     title: String(localized: "What a photo can't show"),
                     detail: String(localized: "Tick stains, damage or missing parts, and the estimate drops to match."),
                     isPro: false),
                Item(icon: "basket",
                     title: String(localized: "Offer for the lot"),
                     detail: String(localized: "At the end of a haul, see the most to pay for everything together, after each item's fees and shipping."),
                     isPro: true),
            ]),
            Release(version: "1.10.0", items: [
                Item(icon: "barcode.viewfinder",
                     title: String(localized: "Scan a barcode"),
                     detail: String(localized: "For books, games and DVDs: tap Type it instead, then Scan a barcode, and the title is filled in for you."),
                     isPro: false),
                Item(icon: "shippingbox",
                     title: String(localized: "Shipping in My Flips"),
                     detail: String(localized: "Add what posting a sold item cost you, and it comes out of your profit."),
                     isPro: false),
            ]),
            Release(version: "1.9.2", items: [
                Item(icon: "photo.stack",
                     title: String(localized: "Extra photos"),
                     detail: String(localized: "Switch on Extra photos on the Scan tab to add a tag or label photo and a flaw photo before you scan. The estimate reads them all."),
                     isPro: true),
                Item(icon: "hourglass",
                     title: String(localized: "Rarity and era"),
                     detail: String(localized: "Pro results now show how rare a find is and roughly when it was made."),
                     isPro: true),
            ]),
        ]
    }

    static func release(for version: String) -> Release? {
        releases.first { $0.version == version }
    }

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    /// Run once per process, from `SnapWorthApp.init`, before onboarding can
    /// finish. A fresh install records its version as seen and starts the
    /// Free vs Pro clock (`PlanComparison`); an existing user who updated is
    /// left unrecorded, so this version's notes are due.
    static func recordLaunch(currentVersion: String, defaults: UserDefaults = .standard,
                             now: Date = Date()) {
        guard defaults.string(forKey: lastVersionKey) == nil,
              !defaults.bool(forKey: onboardedKey) else { return }
        defaults.set(currentVersion, forKey: lastVersionKey)
        PlanComparison.recordInstall(defaults: defaults, now: now)
    }

    /// The notes due on this launch, if any. Never for a version at or below
    /// the last one seen, so a TestFlight build going back a version is quiet.
    static func pending(currentVersion: String, defaults: UserDefaults = .standard) -> Release? {
        guard !currentVersion.isEmpty else { return nil }
        if let last = defaults.string(forKey: lastVersionKey),
           last.compare(currentVersion, options: .numeric) != .orderedAscending {
            return nil
        }
        guard let release = release(for: currentVersion) else {
            // Nothing to say about this version: recorded, so the next one's
            // notes are compared against it.
            defaults.set(currentVersion, forKey: lastVersionKey)
            return nil
        }
        return release
    }

    static func markSeen(_ release: Release, defaults: UserDefaults = .standard) {
        defaults.set(release.version, forKey: lastVersionKey)
    }
}

// MARK: - The sheet

struct WhatsNewView: View {
    let release: WhatsNew.Release
    let purchaseService: any PurchaseService
    let isPro: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var showComparison = false

    var body: some View {
        if showComparison {
            PlanComparisonView(purchaseService: purchaseService, source: .whatsNew)
                .transition(.opacity)
        } else {
            notes
                .transition(.opacity)
        }
    }

    private var notes: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("What's New")
                            .font(.fraunces(32, weight: .bold, relativeTo: .largeTitle))
                            .foregroundStyle(Color.snapEspresso)
                            .accessibilityAddTraits(.isHeader)
                        // The brand and a version number: the same in every language.
                        Text(verbatim: "SnapWorth \(release.version)")
                            .font(.snapCaption)
                            .foregroundStyle(Color.snapWarmGray)
                    }
                    .padding(.top, 40)

                    ForEach(release.items, id: \.title) { item in
                        WhatsNewRow(item: item)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }

            VStack(spacing: 8) {
                PrimaryButton(title: "Continue") { dismiss() }
                // A subscriber already has every Pro row; the table would
                // only sell them what they pay for.
                if !isPro {
                    GhostButton(title: "Compare Free and Pro") {
                        withAnimation(.easeInOut(duration: 0.25)) { showComparison = true }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .background(Color.snapBackground)
    }
}

private struct WhatsNewRow: View {
    let item: WhatsNew.Item

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: item.icon)
                .snapSymbol(22, weight: .medium)
                .foregroundStyle(Color.snapTerracottaText)
                .frame(width: 32)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(item.title)
                        .font(.dmSans(17, weight: .semibold, relativeTo: .headline))
                        .foregroundStyle(Color.snapEspresso)
                    if item.isPro { ProBadge() }
                }
                Text(item.detail)
                    .font(.snapBody)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
