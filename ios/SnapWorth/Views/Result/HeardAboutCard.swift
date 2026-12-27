import SwiftUI

/// "Where did you hear about SnapWorth?" (1.11), asked once, on one of the
/// first results and never before one.
///
/// App Store Connect cannot say which post or video sent someone: a tagged
/// link rarely clears its privacy threshold, and many people search the
/// name instead of tapping it, which it counts as search. The answer goes to
/// analytics as one fixed value (`heard_about`), never text.
enum HeardAboutSource: String, CaseIterable, Identifiable {
    case reddit
    case tiktok
    case instagram
    case friend
    case appStoreSearch = "app_store_search"
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        // Brand names, the same in every language.
        case .reddit:         return "Reddit"
        case .tiktok:         return "TikTok"
        case .instagram:      return "Instagram"
        case .friend:         return String(localized: "A friend", comment: "Where the user heard about the app")
        case .appStoreSearch: return String(localized: "App Store search", comment: "Where the user heard about the app")
        case .other:          return String(localized: "Somewhere else", comment: "Where the user heard about the app")
        }
    }
}

/// Whether the question is still to be asked. Once answered or skipped it
/// never comes back, on this install.
enum HeardAboutQuestion {
    static let doneKey = "snapworth_heard_about_done"

    /// Asked on the first four results, so a first result closed straight
    /// away is not the only chance. Past that the person has their own
    /// reasons for being here, and the question is noise.
    ///
    /// Four, from three (1.12.1): it now steps aside on a result where the
    /// rating request is due (`ResultView`), which for a free user is the
    /// second, so it keeps two chances after that. It used to be the other
    /// way round, and with the first result's Pro card also holding the
    /// rating back, a free user was asked to rate on scan 2 only if they had
    /// answered this, or on scan 3: the store page sat on six ratings.
    static let lastScanAsked = 4

    static func isDue(defaults: UserDefaults = .standard) -> Bool {
        !defaults.bool(forKey: doneKey)
            && (1...lastScanAsked).contains(ScanTally.completedCount(defaults: defaults))
    }

    /// Records the answer, or a skip (`source == nil`), and closes the
    /// question for good.
    static func answer(_ source: HeardAboutSource?, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: doneKey) else { return }
        defaults.set(true, forKey: doneKey)
        Analytics.shared.track(.heardAbout(source: source))
    }
}

struct HeardAboutCard: View {
    /// Takes the card away. An answer keeps it up, saying thanks.
    let onSkip: () -> Void

    @State private var answered = false

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if answered {
                Label("Thanks, that helps a lot.", systemImage: "heart.fill")
                    .font(.dmSans(15, weight: .semibold))
                    .foregroundStyle(Color.snapSageText)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text("Where did you hear about SnapWorth?")
                        .font(.dmSans(16, weight: .semibold))
                        .foregroundStyle(Color.snapEspresso)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Skip") { finish(nil) }
                        .font(.dmSans(14, weight: .semibold))
                        .foregroundStyle(Color.snapWarmGray)
                        .buttonStyle(.plain)
                        .snapHitTarget()
                }
                Text("One tap, asked once. It tells a one-person team where to keep posting.")
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(HeardAboutSource.allCases) { source in
                        Button { finish(source) } label: {
                            Text(source.label)
                                .font(.dmSans(14, weight: .semibold))
                                .foregroundStyle(Color.snapEspresso)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .padding(.horizontal, 6)
                                .overlay(Capsule().strokeBorder(Color.snapBorder, lineWidth: 1))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color.snapCardShadow.opacity(0.08), radius: 24, x: 0, y: 8)
    }

    private func finish(_ source: HeardAboutSource?) {
        Haptics.selection()
        HeardAboutQuestion.answer(source)
        if source != nil {
            withAnimation(.easeInOut(duration: 0.25)) { answered = true }
        } else {
            onSkip()
        }
    }
}
