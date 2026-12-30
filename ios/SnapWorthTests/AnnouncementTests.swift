import XCTest
@testable import SnapWorth

// What's New and the Free vs Pro table (1.9.2): who is shown which, when, and
// that the table's columns are the gates the app actually has.

final class WhatsNewTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "WhatsNewTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private var withNotes: String { WhatsNew.releases[0].version }

    func test_aNewInstallNeverSeesTheNotesOfTheVersionItInstalled() {
        WhatsNew.recordLaunch(currentVersion: withNotes, defaults: defaults)
        XCTAssertNil(WhatsNew.pending(currentVersion: withNotes, defaults: defaults))
    }

    func test_aNewInstallStartsTheComparisonClock() {
        let now = Date()
        WhatsNew.recordLaunch(currentVersion: withNotes, defaults: defaults, now: now)
        XCTAssertEqual(defaults.object(forKey: PlanComparison.installDateKey) as? Date, now)
    }

    func test_someoneWhoUpdatedSeesTheNotesOnce() throws {
        defaults.set(true, forKey: WhatsNew.onboardedKey)
        WhatsNew.recordLaunch(currentVersion: withNotes, defaults: defaults)
        let release = try XCTUnwrap(WhatsNew.pending(currentVersion: withNotes, defaults: defaults))
        WhatsNew.markSeen(release, defaults: defaults)
        XCTAssertNil(WhatsNew.pending(currentVersion: withNotes, defaults: defaults))
    }

    /// An existing user has no install date, so the update brings What's New
    /// and never the table by itself as well.
    func test_someoneWhoUpdatedIsNotOfferedTheTableByItself() {
        defaults.set(true, forKey: WhatsNew.onboardedKey)
        WhatsNew.recordLaunch(currentVersion: withNotes, defaults: defaults)
        XCTAssertNil(defaults.object(forKey: PlanComparison.installDateKey))
        XCTAssertFalse(PlanComparison.isDue(isPro: false, hasSavedFinds: true,
                                            now: Date().addingTimeInterval(7 * 86_400),
                                            defaults: defaults))
    }

    func test_aLaterVersionWithNotesIsDueAfterAnEarlierOne() {
        defaults.set("1.9.1", forKey: WhatsNew.lastVersionKey)
        XCTAssertEqual(WhatsNew.pending(currentVersion: withNotes, defaults: defaults)?.version, withNotes)
    }

    /// Compared as numbers: "1.10.0" is after "1.9.2", which a string
    /// comparison gets backwards. Pinned to two versions that both have
    /// notes, so the next release's bump doesn't turn it into a test of
    /// whichever version happens to be newest.
    func test_versionsCompareNumerically() {
        XCTAssertNotNil(WhatsNew.release(for: "1.9.2"))
        defaults.set("1.10.0", forKey: WhatsNew.lastVersionKey)
        XCTAssertNil(WhatsNew.pending(currentVersion: "1.9.2", defaults: defaults))
    }

    func test_aVersionWithoutNotesIsRecordedAndQuiet() {
        defaults.set("1.9.1", forKey: WhatsNew.lastVersionKey)
        XCTAssertNil(WhatsNew.pending(currentVersion: "99.0.0", defaults: defaults))
        XCTAssertEqual(defaults.string(forKey: WhatsNew.lastVersionKey), "99.0.0")
    }

    func test_everyReleaseHasItems() {
        for release in WhatsNew.releases {
            XCTAssertFalse(release.items.isEmpty, release.version)
        }
    }

    func test_theNotesWinOverTheTable() throws {
        let release = try XCTUnwrap(WhatsNew.releases.first)
        XCTAssertEqual(LaunchAnnouncement.next(whatsNew: release, comparisonDue: true), .whatsNew(release))
        XCTAssertEqual(LaunchAnnouncement.next(whatsNew: nil, comparisonDue: true), .planComparison)
        XCTAssertNil(LaunchAnnouncement.next(whatsNew: nil, comparisonDue: false))
    }
}

final class PlanComparisonTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "PlanComparisonTests"
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        return calendar
    }

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func isDue(isPro: Bool = false, hasSavedFinds: Bool = true, at now: Date) -> Bool {
        PlanComparison.isDue(isPro: isPro, hasSavedFinds: hasSavedFinds, now: now,
                             calendar: calendar, defaults: defaults)
    }

    func test_notOnTheDayOfTheInstall() {
        PlanComparison.recordInstall(defaults: defaults, now: date(8, 9))
        XCTAssertFalse(isDue(at: date(8, 23)))
    }

    func test_dueOnALaterDayWithAFind() {
        PlanComparison.recordInstall(defaults: defaults, now: date(8, 23))
        XCTAssertTrue(isDue(at: date(9, 8)))
    }

    func test_neverForASubscriber() {
        PlanComparison.recordInstall(defaults: defaults, now: date(8, 9))
        XCTAssertFalse(isDue(isPro: true, at: date(10, 9)))
    }

    func test_notBeforeTheFirstFind() {
        PlanComparison.recordInstall(defaults: defaults, now: date(8, 9))
        XCTAssertFalse(isDue(hasSavedFinds: false, at: date(10, 9)))
    }

    func test_onlyOnce() {
        PlanComparison.recordInstall(defaults: defaults, now: date(8, 9))
        PlanComparison.markShown(defaults: defaults)
        XCTAssertFalse(isDue(at: date(10, 9)))
    }

    /// A clock set back is not "a later day".
    func test_notWhenTheClockIsBeforeTheInstall() {
        PlanComparison.recordInstall(defaults: defaults, now: date(8, 9))
        XCTAssertFalse(isDue(at: date(7, 9)))
    }

    func test_theInstallDateIsWrittenOnce() {
        PlanComparison.recordInstall(defaults: defaults, now: date(8, 9))
        PlanComparison.recordInstall(defaults: defaults, now: date(12, 9))
        XCTAssertEqual(defaults.object(forKey: PlanComparison.installDateKey) as? Date, date(8, 9))
    }

    // ── The table is the gates ──────────────────────────────────────────

    /// Every row of the paywall's list appears in the table, so the two
    /// cannot drift apart.
    func test_everyPaywallBenefitIsARow() {
        let icons = Set(PlanComparison.rows.map(\.icon))
        for benefit in PaywallCopy.benefits {
            XCTAssertTrue(icons.contains(benefit.icon), benefit.text)
        }
    }

    /// A paywall row the free plan has none of is Pro only in the table.
    func test_paywallOnlyRowsAreNotInTheFreeColumn() {
        for row in PlanComparison.rows where !PlanComparison.sharedIcons.contains(row.icon)
            && PaywallCopy.benefits.contains(where: { $0.icon == row.icon }) {
            XCTAssertEqual(row.free, .notIncluded, row.feature)
            XCTAssertEqual(row.pro, .included, row.feature)
        }
    }

    /// Every shared icon names a paywall row, so the exclusion cannot hide
    /// a gate that was renamed.
    func test_everySharedIconIsAPaywallRow() {
        for icon in PlanComparison.sharedIcons {
            XCTAssertTrue(PaywallCopy.benefits.contains { $0.icon == icon }, icon)
        }
    }

    func test_eachRowAppearsOnce() {
        let features = PlanComparison.rows.map(\.feature)
        XCTAssertEqual(features.count, Set(features).count)
    }

    func test_theFreeLimitsAreTheConfiguredOnes() {
        let free = PlanComparison.sharedRows.map(\.free)
        XCTAssertTrue(free.contains(.limited(String(localized: "\(Config.freeScansAllowed) a day"))))
        XCTAssertTrue(free.contains(.limited(String(localized: "Latest \(Config.ledgerFreeSoldCap) sales"))))
    }

    // ── The price line (guideline 3.1.2) ────────────────────────────────

    private func yearly(offer: IntroOffer?) -> PlanPricing {
        PlanPricing(productID: Config.yearlyProductID, displayPrice: "$39.99",
                    displayPricePerMonth: "$3.34", introductoryOffer: offer, savingsPercent: 33)
    }

    func test_noPriceLineBeforeStoreKitAnswers() {
        XCTAssertNil(PlanComparison.priceLine(yearly: nil))
        XCTAssertNil(PlanComparison.priceLine(yearly: .loading(Config.yearlyProductID)))
    }

    func test_theTrialIsNamedOnlyWhenItIsFreeAndOnOffer() throws {
        let trial = IntroOffer(kind: .freeTrial, displayPrice: "",
                               unitCount: 3, unit: "day", periodCount: 1)
        let withTrial = try XCTUnwrap(PlanComparison.priceLine(yearly: yearly(offer: trial)))
        XCTAssertTrue(withTrial.contains("$39.99"), withTrial)

        let withoutTrial = try XCTUnwrap(PlanComparison.priceLine(yearly: yearly(offer: nil)))
        XCTAssertTrue(withoutTrial.contains("$39.99"), withoutTrial)
        XCTAssertNotEqual(withTrial, withoutTrial)
    }
}

// MARK: - Pop-ups kept apart (1.12.1)

final class AskPacingTests: XCTestCase {
    func test_twoAsksNeverShareAResult() {
        var pacing = AskPacing()
        XCTAssertTrue(pacing.claim(.notifications, scans: 1))
        XCTAssertFalse(pacing.claim(.review, scans: 1))
        XCTAssertTrue(pacing.claim(.review, scans: 2), "a new item was valued in between")
        XCTAssertFalse(pacing.claim(.notifications, scans: 2))
    }

    func test_aLaunchPopUpIsTheOnlyOneOfTheVisit() {
        var pacing = AskPacing()
        XCTAssertTrue(pacing.claim(.launch, scans: 4))
        XCTAssertFalse(pacing.claim(.launch, scans: 4))
        XCTAssertFalse(pacing.claim(.review, scans: 5))
        XCTAssertFalse(pacing.claim(.notifications, scans: 6))
    }

    func test_aLaunchPopUpWaitsWhenSomethingWasAlreadyAsked() {
        var pacing = AskPacing()
        XCTAssertTrue(pacing.claim(.review, scans: 1))
        XCTAssertFalse(pacing.claim(.launch, scans: 3))
    }

    func test_onlyALongAbsenceStartsANewVisit() {
        let now = Date()
        var pacing = AskPacing()
        XCTAssertTrue(pacing.claim(.launch, scans: 1))
        pacing.appLeft(now: now)
        pacing.appReturned(now: now.addingTimeInterval(AskPacing.visitGap - 1))
        XCTAssertFalse(pacing.claim(.review, scans: 2), "a glance at another app is the same visit")
        pacing.appLeft(now: now)
        pacing.appReturned(now: now.addingTimeInterval(AskPacing.visitGap))
        XCTAssertTrue(pacing.claim(.review, scans: 2))
    }

    /// The system's own alerts make the app inactive and active again without
    /// it ever leaving.
    func test_aReturnWithoutLeavingChangesNothing() {
        var pacing = AskPacing()
        XCTAssertTrue(pacing.claim(.notifications, scans: 1))
        pacing.appReturned()
        XCTAssertFalse(pacing.claim(.review, scans: 1))
    }

    /// The paywall after the first result is claimed first as that result
    /// closes, so the notification prompt waits for the next one.
    func test_thePaywallAfterTheFirstResultHoldsTheNotificationPromptBack() {
        var pacing = AskPacing()
        XCTAssertTrue(pacing.claim(.paywall, scans: 1))
        XCTAssertFalse(pacing.claim(.notifications, scans: 1))
        XCTAssertFalse(pacing.claim(.review, scans: 1))
        XCTAssertTrue(pacing.claim(.notifications, scans: 2))
    }

    func test_thePaywallWaitsBehindALaunchPopUpAndAnEarlierAsk() {
        var launched = AskPacing()
        XCTAssertTrue(launched.claim(.launch, scans: 0))
        XCTAssertFalse(launched.claim(.paywall, scans: 1))

        var asked = AskPacing()
        XCTAssertTrue(asked.claim(.notifications, scans: 1))
        XCTAssertFalse(asked.claim(.paywall, scans: 1))
    }
}

// MARK: - Onboarding ends in the AI consent (1.12.1)

@MainActor
final class OnboardingPagesTests: XCTestCase {
    func test_theConsentIsTheLastPageAndNextLeadsToIt() {
        XCTAssertEqual(OnboardingPage.allCases.last, .consent)
        let vm = OnboardingViewModel()
        XCTAssertEqual(vm.currentPage, .value)
        vm.advance()
        XCTAssertEqual(vm.currentPage, .consent)
        vm.advance()
        XCTAssertEqual(vm.currentPage, .consent)
    }

    /// Guideline 5.1.2(i). Source-inspected: the page is the consent screen
    /// itself, not a shortened copy, and only its buttons finish onboarding.
    func test_onlyAgreeingFinishesOnboarding() throws {
        func source(_ path: String) throws -> String {
            try String(contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("SnapWorth/\(path)"), encoding: .utf8)
        }
        let view = try source("Views/OnboardingView.swift")
        let consent = try XCTUnwrap(view.range(of: "AIConsentView("))
        let end = try XCTUnwrap(view.range(of: ".tag(OnboardingPage.consent)"))
        XCTAssertLessThan(consent.lowerBound, end.lowerBound)
        for exit in ["onFinish()", "onTypeIt()"] {
            XCTAssertEqual(view.components(separatedBy: exit).count, 2, exit)
            XCTAssertTrue(view[consent.lowerBound..<end.lowerBound].contains(exit), exit)
        }
        let screen = try source("Views/AIConsentView.swift")
        XCTAssertTrue(screen.contains("Google's Gemini AI"))
        XCTAssertTrue(screen.contains("Read the privacy policy"))
        // Each way out stores the consent.
        let root = try source("SnapWorthApp.swift")
        XCTAssertEqual(root.components(separatedBy: "aiConsentGiven = true").count, 4,
                       "both onboarding exits and the standalone screen")
    }
}

// MARK: - The free trial by date (1.12.1)

final class TrialTimelineTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        return calendar
    }

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute))!
    }

    private func offer(_ kind: IntroOffer.Kind = .freeTrial, count: Int = 3, unit: String = "day") -> IntroOffer {
        IntroOffer(kind: kind, displayPrice: kind == .freeTrial ? "" : "$9.99",
                   unitCount: count, unit: unit, periodCount: 1)
    }

    private func steps(_ offer: IntroOffer, price: String = "$39.99", canRemind: Bool = true,
                       now: Date) -> [PaywallCopy.TrialStep] {
        PaywallCopy.trialSteps(offer: offer, price: price, canRemind: canRemind,
                               now: now, calendar: calendar)
    }

    func test_threeStepsEndingInTheRealPrice() {
        let steps = steps(offer(), now: at(4, 12))
        XCTAssertEqual(steps.count, 3)
        XCTAssertTrue(steps[2].detail.contains("$39.99"))
        // Noon on the 4th plus three days, warned at noon on the 6th.
        XCTAssertTrue(steps[1].title.contains("6"), steps[1].title)
        XCTAssertTrue(steps[2].title.contains("7"), steps[2].title)
    }

    /// The date shown is when the notification fires, and a cancellation up to
    /// then is always in time.
    func test_theReminderLeavesTimeToCancelWheneverTheTrialStarts() throws {
        for hour in 0..<24 {
            let now = at(4, hour, 30)
            let end = try XCTUnwrap(calendar.date(byAdding: .day, value: 3, to: now))
            let fire = try XCTUnwrap(NotificationManager.trialReminderFireDate(
                endDate: end, now: now, calendar: calendar))
            XCTAssertGreaterThanOrEqual(end.timeIntervalSince(fire), 24 * 3600, "\(hour):30")
            XCTAssertEqual(steps(offer(), now: now).count, 3)
        }
    }

    func test_noReminderIsPromisedWhereNoneCanArrive() {
        let promised = steps(offer(), now: at(4, 12))[1]
        let blocked = steps(offer(), canRemind: false, now: at(4, 12))[1]
        XCTAssertTrue(promised.detail.contains("remind"))
        XCTAssertFalse(blocked.detail.contains("remind"))
        XCTAssertEqual(promised.title, blocked.title)
    }

    func test_onlyForAFreeTrialWithAPriceAndRoomForAWarning() {
        XCTAssertTrue(steps(offer(.payUpFront), now: at(4, 12)).isEmpty, "a paid offer is not free")
        XCTAssertTrue(steps(offer(), price: "—", now: at(4, 12)).isEmpty, "still loading")
        XCTAssertTrue(steps(offer(count: 1), now: at(4, 12)).isEmpty, "a one-day trial")
        XCTAssertEqual(steps(offer(count: 1, unit: "week"), now: at(4, 12)).count, 3)
    }
}

// MARK: - The Daily guess reminder (1.12.1)

final class DailyGuessReminderTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        return calendar
    }

    private func at(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour))!
    }

    private func played(on day: Date, streak: Int) -> DailyGuessRecord {
        let number = DailyGuess.dayNumber(for: day, calendar: calendar)
        return DailyGuessRecord(firstDay: number - streak + 1, lastDay: number, lastGuess: 10,
                                streak: streak, best: streak)
    }

    private func reminders(_ record: DailyGuessRecord, now: Date) -> [NotificationManager.DailyGuessReminder] {
        NotificationManager.dailyGuessReminders(record: record, now: now, hour: 18, minute: 0,
                                                calendar: calendar)
    }

    func test_aDayAlreadyPlayedIsSkippedAndOnlyTheNextNamesTheStreak() {
        let result = reminders(played(on: at(4, 9), streak: 3), now: at(4, 9))
        XCTAssertEqual(result.count, NotificationManager.dailyGuessLadderDays)
        XCTAssertEqual(result.first?.fireDate, at(5, 18))
        XCTAssertEqual(result.map(\.streak), [3, 0, 0, 0, 0, 0, 0])
    }

    func test_todayWhenItIsStillUnplayedAndAhead() {
        let result = reminders(played(on: at(3, 9), streak: 2), now: at(4, 9))
        XCTAssertEqual(result.first?.fireDate, at(4, 18))
        XCTAssertEqual(result.first?.streak, 2)
    }

    /// Yesterday's streak ends at midnight if today's hour has passed unplayed.
    func test_aStreakThatWillHaveEndedIsNotNamed() {
        let result = reminders(played(on: at(3, 9), streak: 2), now: at(4, 20))
        XCTAssertEqual(result.first?.fireDate, at(5, 18))
        XCTAssertEqual(result.first?.streak, 0)
    }

    func test_someoneWhoNeverPlayedHasNoStreak() {
        XCTAssertTrue(reminders(.empty, now: at(4, 9)).allSatisfy { $0.streak == 0 })
    }

    func test_theCopyCountsTodaysPlay() {
        XCTAssertTrue(NotificationManager.dailyGuessBody(streak: 4).contains("Day 5"))
        XCTAssertFalse(NotificationManager.dailyGuessBody(streak: 1).contains("streak"))
    }

    func test_theFreeScanReminderCarriesBothUnlessItNamesAStreak() {
        XCTAssertTrue(NotificationManager.freeScanBody(streak: 0, withDailyGuess: true).contains("Daily guess"))
        XCTAssertFalse(NotificationManager.freeScanBody(streak: 3, withDailyGuess: true).contains("Daily guess"))
    }

    /// It gives its day to everything else, and its ids name its category,
    /// which is how the daily cap knows it.
    func test_itRanksLastAndItsIdsNameItsCategory() {
        for other in NotificationManager.Category.allCases where other != .dailyGuess {
            XCTAssertLessThan(NotificationManager.Category.dailyGuess.priority, other.priority, "\(other)")
        }
        XCTAssertEqual(NotificationManager.dailyGuessIDs.count, NotificationManager.dailyGuessLadderDays)
        for id in NotificationManager.dailyGuessIDs {
            XCTAssertEqual(id.components(separatedBy: ".").first,
                           NotificationManager.Category.dailyGuess.rawValue)
        }
    }
}
