import SwiftUI

// ═══════════════════════════════════════════════════════════════════
// MARK: - Trial checklist (1.13)
// ═══════════════════════════════════════════════════════════════════

/// The three things the "You're in" screen suggests, kept on the Scan tab
/// for the rest of a free trial with the ones already tried ticked.
///
/// None of the last 21 trials converted and most cancellations came on the
/// trial's first day. The welcome is shown once and gone, and the trial tip
/// reaches only those who allowed notifications, so nothing in the app was
/// still pointing at what the trial unlocks by the time anyone decided.
///
/// Read from what `TrialActivation` stores rather than from the purchase
/// service: the same stored end date stops counting by itself when the
/// trial is over, and the steps are ticked by the same first in-trial use
/// that `trial_activation_step` reports, so the list and the analytics can
/// never disagree.
///
/// Pure apart from `defaults`, for the tests.
struct TrialChecklist: Equatable {
    let trialEnd: Date
    let tried: Set<TrialActivation.Step>

    /// Holds the end date of the trial the list was hidden for, not a flag,
    /// so that hiding it is never carried into a later trial on this device.
    static let dismissedKey = "trial_checklist_dismissed_for"

    static var total: Int { TrialActivation.Step.allCases.count }

    var triedCount: Int { tried.count }

    func isTried(_ step: TrialActivation.Step) -> Bool { tried.contains(step) }

    /// The list to show now, or nil: no trial, the trial is over, it was
    /// hidden for this trial, or all three have been tried.
    static func current(now: Date = Date(), defaults: UserDefaults = .standard) -> TrialChecklist? {
        guard let end = defaults.object(forKey: TrialActivation.trialEndKey) as? Date, end > now,
              defaults.object(forKey: dismissedKey) as? Date != end
        else { return nil }
        let tried = Set(TrialActivation.Step.allCases.filter {
            defaults.bool(forKey: TrialActivation.usedKey($0))
        })
        guard tried.count < total else { return nil }
        return TrialChecklist(trialEnd: end, tried: tried)
    }

    static func dismiss(_ checklist: TrialChecklist, defaults: UserDefaults = .standard) {
        defaults.set(checklist.trialEnd, forKey: dismissedKey)
    }

    enum Destination: Equatable {
        /// A listing and Ask Tag are both on a find, so their rows open My
        /// Finds, as the trial tip does, rather than a find picked for the
        /// user.
        case myFinds
        case haul
    }

    /// Where a row's tap goes, or nil when it has nowhere to go yet: with no
    /// finds, My Finds is an empty list, and the row says to scan first.
    static func destination(for step: TrialActivation.Step, hasFinds: Bool) -> Destination? {
        switch step {
        case .listing, .askTag: return hasFinds ? .myFinds : nil
        case .haul: return .haul
        }
    }

    /// The welcome's own icon, name and line for each step, so the two
    /// screens describe the same three things in the same words.
    static func idea(for step: TrialActivation.Step) -> ProWelcomeCopy.Idea {
        let ideas = ProWelcomeCopy.ideas
        switch step {
        case .listing: return ideas[0]
        case .askTag: return ideas[1]
        case .haul: return ideas[2]
        }
    }
}

/// The trial's capsule in the camera's top bar, where a free user's scan
/// count would be: a subscriber never has that one, so the two cannot meet.
/// Tapping it opens `TrialChecklistSheet`.
struct TrialChecklistCapsule: View {
    let checklist: TrialChecklist
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 5) {
                Text("Pro trial · \(checklist.triedCount) of \(TrialChecklist.total) tried")
                    .contentTransition(.numericText())
                Image(systemName: "chevron.down")
                    .snapSymbol(9, weight: .bold, relativeTo: .caption2)
                    .opacity(0.7)
                    .accessibilityHidden(true)
            }
            .font(.snapCaption.bold())
            .foregroundStyle(Color.snapOnCharcoal.opacity(0.9))
            .multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.snapCameraScrim)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .snapHitTarget()
        .snapAnimation(.easeInOut(duration: 0.25), value: checklist.triedCount)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Pro trial, \(checklist.triedCount) of \(TrialChecklist.total) tried"))
        .accessibilityHint("Shows three things to try during your trial")
    }
}

/// The capsule's sheet: when the trial ends, and the welcome's three ideas
/// with the ones tried ticked, each opening its feature. Sized to what it
/// holds, as the free user's status sheet is.
struct TrialChecklistSheet: View {
    let checklist: TrialChecklist
    let hasFinds: Bool
    let streak: Int
    let onOpen: (TrialChecklist.Destination) -> Void
    let onHide: () -> Void

    /// The content's measured height, which the detent follows. Grows with
    /// Dynamic Type; past the screen, the scroll view takes over.
    @State private var contentHeight: CGFloat = 360

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Three things to try")
                        .font(.snapTitle)
                        .foregroundStyle(Color.snapEspresso)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: endsLine)
                        .font(.snapBody)
                        .foregroundStyle(Color.snapWarmGray)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 4) {
                    ForEach(TrialActivation.Step.allCases, id: \.self) { step in
                        row(step)
                    }
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .snapCard()

                // The trial's capsule takes the streak's place in the top
                // bar, so the streak is kept here rather than lost for the
                // days the two overlap.
                if streak >= 2 {
                    Text("🔥 \(streak)-day streak")
                        .font(.snapBodyMedium)
                        .foregroundStyle(Color.snapEspresso)
                        .accessibilityLabel(String(localized: "\(streak) day scanning streak"))
                }

                GhostButton(title: "Hide this list", action: onHide)
                    .accessibilityHint("Removes the trial list from the camera")
            }
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GeometryReader { proxy in
                Color.clear
                    .onAppear { contentHeight = proxy.size.height }
                    .onChange(of: proxy.size.height) { _, height in contentHeight = height }
            })
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.snapBackground.ignoresSafeArea())
        .presentationDetents([.height(contentHeight)])
        .presentationDragIndicator(.visible)
    }

    /// The welcome's own sentence in the welcome's format, so the date reads
    /// the same on both screens.
    private var endsLine: String {
        let format = Date.FormatStyle(date: .abbreviated, time: .shortened)
        return String(localized: "Your free trial ends \(checklist.trialEnd.formatted(format)).")
    }

    @ViewBuilder
    private func row(_ step: TrialActivation.Step) -> some View {
        let destination = TrialChecklist.destination(for: step, hasFinds: hasFinds)
        if let destination {
            Button {
                Haptics.selection()
                onOpen(destination)
            } label: {
                rowContent(step, opens: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint(destination == .haul ? Text("Opens Haul") : Text("Opens My Finds"))
        } else {
            rowContent(step, opens: false)
        }
    }

    private func rowContent(_ step: TrialActivation.Step, opens: Bool) -> some View {
        let idea = TrialChecklist.idea(for: step)
        let tried = checklist.isTried(step)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: tried ? "checkmark.circle.fill" : idea.icon)
                .snapSymbol(16, weight: .medium)
                .foregroundStyle(tried ? Color.snapSageText : Color.snapTerracottaText)
                .frame(minWidth: 24)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: idea.title)
                    .font(.snapBodyMedium)
                    .foregroundStyle(Color.snapEspresso)
                Group {
                    if opens {
                        Text(verbatim: idea.detail)
                    } else {
                        Text("Scan something first: this works on any find in My Finds.")
                    }
                }
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if opens {
                Image(systemName: "chevron.right")
                    .snapSymbol(12, weight: .semibold, relativeTo: .caption)
                    .foregroundStyle(Color.snapWarmGray)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(tried ? Text("Tried") : Text("Not tried yet"))
    }
}
