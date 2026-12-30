import StoreKit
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

/// A free trial whose auto-renew is off: Pro until the end, then nothing.
///
/// 8 of the last 9 trials had auto-renew turned off, the median 3 hours in
/// and many while using Pro heavily, and none converted. They keep Pro to
/// the end and nothing in the app said so, or how to keep it after. While a
/// trial is in this state the capsule says when Pro ends instead of the
/// checklist's count, whether or not the list was hidden or finished, and
/// its sheet leads with that and with Apple's own subscription settings.
///
/// From what `TrialActivation` stores, like `TrialChecklist`: StoreKit's
/// renewal setting is kept beside the trial's end and cleared with it.
///
/// Pure apart from `defaults`, for the tests.
struct TrialEnding: Equatable {
    let trialEnd: Date

    /// Holds the end date of the trial the sheet opened by itself for, so
    /// that it does so once per trial, as `TrialChecklist.dismissedKey` does.
    static let autoPresentedKey = "trial_ending_presented_for"
    /// How close to the end the sheet may open by itself: the last two days,
    /// when the decision is near, and never in a trial's first five.
    static let autoPresentWindow: TimeInterval = 48 * 3600

    /// The trial's end while it is ahead and StoreKit last said auto-renew
    /// is off, else nil — on, unknown, no trial, or over.
    static func current(now: Date = Date(), defaults: UserDefaults = .standard) -> TrialEnding? {
        guard let end = defaults.object(forKey: TrialActivation.trialEndKey) as? Date, end > now,
              TrialActivation.willAutoRenew(defaults: defaults) == false
        else { return nil }
        return TrialEnding(trialEnd: end)
    }

    /// Whether the Scan tab should open the sheet by itself now: within
    /// `autoPresentWindow` of the end, and not yet for this trial. Whether
    /// anything else is on screen is the caller's to ask.
    static func isAutoPresentDue(now: Date = Date(), defaults: UserDefaults = .standard) -> Bool {
        guard let ending = current(now: now, defaults: defaults) else { return false }
        return ending.trialEnd.timeIntervalSince(now) <= autoPresentWindow
            && defaults.object(forKey: autoPresentedKey) as? Date != ending.trialEnd
    }

    static func markAutoPresented(_ ending: TrialEnding, defaults: UserDefaults = .standard) {
        defaults.set(ending.trialEnd, forKey: autoPresentedKey)
    }

    /// How the capsule names the end: by its time on the day itself, by
    /// weekday within the week, and by date from seven calendar days out,
    /// where a weekday would read as today's. Day 0 of a 7-day trial is that.
    enum CapsuleDate: Equatable { case time, weekday, date }

    func capsuleDate(now: Date, calendar: Calendar = .current) -> CapsuleDate {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: trialEnd)).day ?? 0
        if days <= 0 { return .time }
        return days < 7 ? .weekday : .date
    }

    /// "Pro until Mon".
    func capsuleTitle(now: Date = Date(), calendar: Calendar = .current,
                      locale: Locale = .autoupdatingCurrent) -> String {
        let base = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        let when: String
        switch capsuleDate(now: now, calendar: calendar) {
        case .time:    when = trialEnd.formatted(base.hour().minute())
        case .weekday: when = trialEnd.formatted(base.weekday(.abbreviated))
        case .date:    when = trialEnd.formatted(base.month(.abbreviated).day())
        }
        return String(localized: "Pro until \(when)")
    }

    /// The capsule for VoiceOver, with the date in full and the reason the
    /// capsule changed.
    func spokenLabel(calendar: Calendar = .current,
                     locale: Locale = .autoupdatingCurrent) -> String {
        let style = Date.FormatStyle(date: .long, time: .shortened, locale: locale,
                                     calendar: calendar, timeZone: calendar.timeZone)
        return String(localized: "Pro trial ends \(trialEnd.formatted(style)), auto-renew is off")
    }

    /// The sheet's headline: weekday, day and time, without the year, which
    /// a trial a week long never needs and which pushed the time onto a
    /// line of its own on a standard-width phone.
    func headline(calendar: Calendar = .current, locale: Locale = .autoupdatingCurrent) -> String {
        let style = Self.headlineStyle(calendar: calendar, locale: locale)
        return String(localized: "Pro stays on until \(trialEnd.formatted(style))")
    }

    static func headlineStyle(calendar: Calendar, locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated).month(.abbreviated).day().hour().minute()
    }
}

/// The trial's capsule in the camera's top bar, where a free user's scan
/// count would be: a subscriber never has that one, so the two cannot meet.
/// Tapping it opens `TrialChecklistSheet`. With auto-renew off it names when
/// Pro ends (`TrialEnding`) instead of the checklist's count, so the caller
/// passes at least one of the two.
struct TrialChecklistCapsule: View {
    let checklist: TrialChecklist?
    let ending: TrialEnding?
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 5) {
                title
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
        .snapAnimation(.easeInOut(duration: 0.25), value: checklist?.triedCount)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spokenLabel)
        .accessibilityHint(ending != nil ? Text("Shows when your trial ends")
                                         : Text("Shows three things to try during your trial"))
    }

    @ViewBuilder
    private var title: some View {
        if let ending {
            Text(verbatim: ending.capsuleTitle())
        } else if let checklist {
            Text("Pro trial · \(checklist.triedCount) of \(TrialChecklist.total) tried")
        }
    }

    private var spokenLabel: String {
        if let ending { return ending.spokenLabel() }
        let tried = checklist?.triedCount ?? 0
        return String(localized: "Pro trial, \(tried) of \(TrialChecklist.total) tried")
    }
}

/// The capsule's sheet: when the trial ends, and the welcome's three ideas
/// with the ones tried ticked, each opening its feature. Sized to what it
/// holds, as the free user's status sheet is.
///
/// With auto-renew off (`ending`), it leads with when Pro ends, that nothing
/// will be charged, the trial's own finds, and "Keep Pro", which opens
/// Apple's subscription settings — where the plan is chosen and renewal
/// turned back on. Nothing here counts down or offers a price: it says what
/// is true and where the switch is. The checklist follows while there is one.
struct TrialChecklistSheet: View {
    let checklist: TrialChecklist?
    let ending: TrialEnding?
    /// `NotificationManager.TrialRecap.body` for the trial so far, or nil.
    let recap: String?
    let hasFinds: Bool
    let streak: Int
    let onOpen: (TrialChecklist.Destination) -> Void
    let onHide: () -> Void
    /// "Keep Pro" was tapped, just before Apple's sheet opens.
    var onKeepPro: () -> Void = {}
    /// Apple's sheet has closed: the caller re-reads the renewal setting.
    var onManageClosed: () -> Void = {}

    @State private var showManageSubscriptions = false

    /// The content's measured height, which the detent follows. Grows with
    /// Dynamic Type; past the screen, the scroll view takes over.
    @State private var contentHeight: CGFloat = 360

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let ending {
                    endingSection(ending)
                }

                if let checklist {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Three things to try")
                            .font(ending == nil ? Font.snapTitle : Font.snapBodyMedium)
                            .foregroundStyle(Color.snapEspresso)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        // The ending's headline already says when.
                        if ending == nil {
                            Text(verbatim: endsLine(checklist))
                                .font(.snapBody)
                                .foregroundStyle(Color.snapWarmGray)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(TrialActivation.Step.allCases, id: \.self) { step in
                            row(step, checklist: checklist)
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .snapCard()
                }

                // The trial's capsule takes the streak's place in the top
                // bar, so the streak is kept here rather than lost for the
                // days the two overlap.
                if streak >= 2 {
                    Text("🔥 \(streak)-day streak")
                        .font(.snapBodyMedium)
                        .foregroundStyle(Color.snapEspresso)
                        .accessibilityLabel(String(localized: "\(streak) day scanning streak"))
                }

                if checklist != nil {
                    GhostButton(title: "Hide this list", action: onHide)
                        .accessibilityHint("Removes the trial list from the camera")
                }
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
        .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
        .onChange(of: showManageSubscriptions) { _, shown in
            if !shown { onManageClosed() }
        }
    }

    private func endingSection(_ ending: TrialEnding) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: ending.headline())
                    .font(.snapTitle)
                    .foregroundStyle(Color.snapEspresso)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("Auto-renew is off, so you won't be charged.")
                    .font(.snapBody)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
                if let recap {
                    Text(verbatim: recap)
                        .font(.snapBody)
                        .foregroundStyle(Color.snapEspresso)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            PrimaryButton(title: "Keep Pro") {
                onKeepPro()
                showManageSubscriptions = true
            }
            .accessibilityHint("Opens your Apple subscription settings")
            Text("Choose yearly or monthly in your Apple subscription settings.")
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The welcome's own sentence in the welcome's format, so the date reads
    /// the same on both screens.
    private func endsLine(_ checklist: TrialChecklist) -> String {
        let format = Date.FormatStyle(date: .abbreviated, time: .shortened)
        return String(localized: "Your free trial ends \(checklist.trialEnd.formatted(format)).")
    }

    @ViewBuilder
    private func row(_ step: TrialActivation.Step, checklist: TrialChecklist) -> some View {
        let destination = TrialChecklist.destination(for: step, hasFinds: hasFinds)
        if let destination {
            Button {
                Haptics.selection()
                onOpen(destination)
            } label: {
                rowContent(step, checklist: checklist, opens: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint(destination == .haul ? Text("Opens Haul") : Text("Opens My Finds"))
        } else {
            rowContent(step, checklist: checklist, opens: false)
        }
    }

    private func rowContent(_ step: TrialActivation.Step, checklist: TrialChecklist,
                            opens: Bool) -> some View {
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
