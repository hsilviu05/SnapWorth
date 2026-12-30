import ActivityKit
import Foundation
import SwiftUI
import WidgetKit

// The widget model: what the app writes and the widget extension reads, and the
// Live Activity's attributes. This one file is compiled into both targets — an
// explicit PBXBuildFile in the app's Sources phase and another in the
// extension's, beside the extension's synchronised `SnapWorthWidgets` folder.
// A widget extension cannot import the app's module, so they share the source.
//
// It used to be two copies kept identical by a CI diff, and they had drifted
// before that check existed: the widget's `formattedRange` hardcoded its own
// formatter and lacked the empty-haul guard, so a library with no scans read
// "$0 – $0" on the Home Screen and "$0" in the app.
//
// Nothing here may reference a symbol that exists in only one of the targets.
// A user-facing string here resolves against whichever bundle is running, so it
// needs an entry in both `ios/Localization/App.json` and `Widgets.json`.

/// One recent find, for the list widgets.
struct WidgetFind: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var range: String
}

/// One currency's part of a money figure the app hands the widget.
struct WidgetMoney: Codable, Equatable {
    /// ISO 4217, as the ledger records it (`saleCurrency`, #224).
    var code: String
    var amount: Double
}

/// What the app last told the widgets about the user's library.
///
/// **Every field added after v1 must be optional or defaulted in `init(from:)`.**
/// Swift's synthesised `Codable` initialiser throws `keyNotFound` for a missing
/// key — it does *not* fall back to a property's default value. The widget
/// process routinely reads a blob written by an older build of the app (an
/// update installs the new extension before the user next opens the app), so a
/// strict decode would empty every Home Screen until the next scan. Hence the
/// hand-written decoder.
struct WidgetHaulData: Codable, Equatable {

    // v1 — shipped 1.3.x
    var totalLow: Double
    var totalHigh: Double
    var itemCount: Int
    var lastItemName: String
    var lastItemRange: String
    var updatedAt: Date

    // v2 — added 1.4.0
    /// Free scans left today. `nil` means Pro, or never established.
    var freeScansRemaining: Int?
    /// What the app last knew. The widget cannot ask StoreKit, so this can lag
    /// a lapsed subscription until the app next runs — it gates presentation
    /// only, never access.
    var isPro: Bool
    var streak: Int
    /// Newest first, capped by the writer.
    var recentFinds: [WidgetFind]
    /// Month-to-date profit. Written only while Pro, so a lapse clears it on
    /// the next write rather than leaving a paid number on the Home Screen.
    var monthProfit: Double?
    var monthFlips: Int

    // v3 — added 1.4.0, before release
    //
    // Three things above are scoped to a period and were stored as bare
    // numbers: the free-scan count (the server's day), the streak (a local day), and
    // the month's profit (a local month). The extension cannot recompute any
    // of them — `FreeScanCounter` and `ScanStreak` live in
    // `UserDefaults.standard`, not the App Group, and the ledger is in
    // SwiftData — and the providers' hourly refresh just re-read the same
    // frozen number. So each one outlived the period it described: a spent
    // allowance stayed spent past the reset, a lapsed streak kept showing, and
    // September's profit carried into October under a header reading "This
    // month". These two fields plus `updatedAt` are what let the widget tell.
    /// The day the streak was last extended. `ScanStreak.current()` returns 0
    /// once that is older than yesterday; without the date the widget has no
    /// way to apply the same test.
    var streakLastScan: Date?
    /// The full daily allowance, so a count that has aged out of its day can
    /// render the number actually available rather than nothing.
    var freeScanAllowance: Int?
    /// Everything sold this month, cost basis or not.
    ///
    /// `monthFlips` counts only the items that *contributed* to `monthProfit`,
    /// which is the right rule for "$214 from 6 flips" and the wrong one for
    /// answering "did anything sell at all". `realizedProfit` is nil without a
    /// paid price, `paidPrice` is optional, and the only benefit the app
    /// advertises for filling it in is the share card's multiple — so a month
    /// of sales with no cost basis is the common path, not an edge case. It
    /// wrote `monthProfit: nil`, and nil meant both "sold nothing" and "sold
    /// things and cannot price them": the widget said "No flips sold yet this
    /// month" while the Flips screen, on the same data, said two items sold.
    var monthSold: Int

    // v4 — added 1.4.0, before release
    /// The sum of the condition-adjusted *likely* values of the very items
    /// `totalLow` and `totalHigh` describe — the figure the app's own
    /// portfolio total and Most Valuable sort use. Until the model's expected
    /// price reached the app this was the sum of their midpoints; it is now
    /// the expected price wherever a find has one, which on a long-tailed
    /// range usually sits below the middle. The writer computes it and the
    /// widget only draws it, so the rule lives on the app side.
    ///
    /// The blob carried the two ends and nothing between them, so the one place
    /// a widget has room for a single number — the circular Lock Screen
    /// complication — drew `totalHigh` unqualified. Three items at $100-$200
    /// make the app's portfolio banner read "$450" and that complication read
    /// "$600", 33% higher, with nothing on screen saying it was the top of a
    /// range; and every re-graded item widens the gap, since the condition
    /// multiplier scales the spread.
    ///
    /// Optional because a blob written by 1.3.x has no such field and there is
    /// no honest way to derive one from a low and a high — `compactTotal` falls
    /// back to the old behaviour until the app next runs.
    var totalLikely: Double?

    // v5 — added 1.5.3
    /// The month's profit per currency, the phone's own first.
    ///
    /// A flip's amounts are in the currency they were typed in (#224), so the
    /// month is a total per currency. `monthProfit` alone was printed as
    /// dollars whatever it was in: 100 lei of profit read "$100" on the Home
    /// Screen (AUDIT-2026-10-07, M1). `monthProfit` is still written, as the
    /// first part, and still decides whether there is a figure at all. Nil in
    /// a blob from an older build, which reads as dollars, as it always did.
    var monthProfitParts: [WidgetMoney]?

    // v6 — added 1.13
    /// When `freeScansRemaining` stops describing the current day: the
    /// instant the app's own counter rolls over (`FreeScanCounter.nextReset`),
    /// which already takes in the zone the server counts this install's days
    /// in and the server's `X-Quota-Resets-At`. The widget cannot ask the
    /// server, so it is handed the answer rather than a second way to work
    /// it out. Nil in a blob from an older build, which reads it the old way
    /// (`freeScansReset`).
    var freeScansResetAt: Date?

    static let empty = WidgetHaulData(
        totalLow: 0, totalHigh: 0, itemCount: 0,
        lastItemName: "", lastItemRange: "", updatedAt: .distantPast,
        freeScansRemaining: nil, isPro: false, streak: 0,
        recentFinds: [], monthProfit: nil, monthFlips: 0
    )

    var hasScans: Bool { itemCount > 0 }

    /// Unspaced, matching `ScanResult.formattedRange` — which is what the app
    /// shows everywhere, and what lands in `lastItemRange` and every
    /// `WidgetFind.range` in this very blob. This was spaced, so the medium
    /// widget printed "$348 – $620" for the haul and "$60–$95" for the last
    /// item a few points to its right: the same kind of quantity, in one card,
    /// punctuated two ways.
    var formattedRange: String {
        guard hasScans else { return "$0" }
        return "\(Self.money(totalLow))–\(Self.money(totalHigh))"
    }

    var formattedMonthProfit: String? {
        guard let monthProfit else { return nil }
        return Self.money(monthProfit)
    }

    static func money(_ value: Double) -> String {
        Self.currencyFormatter.string(from: NSNumber(value: value))
            ?? "$\(Int(value))"
    }

    /// Matches `NumberFormatter.snapCurrency` in the app's design system. Held
    /// separately because the widget target cannot see that file.
    private static let currencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.locale = Locale(identifier: "en_US")
        f.maximumFractionDigits = 0
        return f
    }()

    private enum CodingKeys: String, CodingKey {
        case totalLow, totalHigh, itemCount, lastItemName, lastItemRange, updatedAt
        case freeScansRemaining, isPro, streak, recentFinds, monthProfit, monthFlips
        case streakLastScan, freeScanAllowance, monthSold
        case totalLikely
        case monthProfitParts
        case freeScansResetAt
    }

    init(totalLow: Double, totalHigh: Double, itemCount: Int,
         lastItemName: String, lastItemRange: String, updatedAt: Date,
         freeScansRemaining: Int?, isPro: Bool, streak: Int,
         recentFinds: [WidgetFind], monthProfit: Double?, monthFlips: Int,
         streakLastScan: Date? = nil, freeScanAllowance: Int? = nil,
         monthSold: Int = 0, totalLikely: Double? = nil,
         monthProfitParts: [WidgetMoney]? = nil, freeScansResetAt: Date? = nil) {
        self.totalLow = totalLow
        self.totalHigh = totalHigh
        self.itemCount = itemCount
        self.lastItemName = lastItemName
        self.lastItemRange = lastItemRange
        self.updatedAt = updatedAt
        self.freeScansRemaining = freeScansRemaining
        self.isPro = isPro
        self.streak = streak
        self.recentFinds = recentFinds
        self.monthProfit = monthProfit
        self.monthFlips = monthFlips
        self.streakLastScan = streakLastScan
        self.freeScanAllowance = freeScanAllowance
        self.monthSold = monthSold
        self.totalLikely = totalLikely
        self.monthProfitParts = monthProfitParts
        self.freeScansResetAt = freeScansResetAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // v1 fields are defaulted too: a blob truncated or half-written by a
        // crash should render an empty widget, not no widget at all.
        totalLow = try c.decodeIfPresent(Double.self, forKey: .totalLow) ?? 0
        totalHigh = try c.decodeIfPresent(Double.self, forKey: .totalHigh) ?? 0
        itemCount = try c.decodeIfPresent(Int.self, forKey: .itemCount) ?? 0
        lastItemName = try c.decodeIfPresent(String.self, forKey: .lastItemName) ?? ""
        lastItemRange = try c.decodeIfPresent(String.self, forKey: .lastItemRange) ?? ""
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .distantPast
        freeScansRemaining = try c.decodeIfPresent(Int.self, forKey: .freeScansRemaining)
        isPro = try c.decodeIfPresent(Bool.self, forKey: .isPro) ?? false
        streak = try c.decodeIfPresent(Int.self, forKey: .streak) ?? 0
        recentFinds = try c.decodeIfPresent([WidgetFind].self, forKey: .recentFinds) ?? []
        monthProfit = try c.decodeIfPresent(Double.self, forKey: .monthProfit)
        monthFlips = try c.decodeIfPresent(Int.self, forKey: .monthFlips) ?? 0
        streakLastScan = try c.decodeIfPresent(Date.self, forKey: .streakLastScan)
        freeScanAllowance = try c.decodeIfPresent(Int.self, forKey: .freeScanAllowance)
        monthSold = try c.decodeIfPresent(Int.self, forKey: .monthSold) ?? 0
        totalLikely = try c.decodeIfPresent(Double.self, forKey: .totalLikely)
        monthProfitParts = try c.decodeIfPresent([WidgetMoney].self, forKey: .monthProfitParts)
        freeScansResetAt = try c.decodeIfPresent(Date.self, forKey: .freeScansResetAt)
    }
}

/// Where the two targets meet.
enum WidgetBridge {
    static let appGroupID = "group.eu.snapworth.app"
    static let haulKey = "snapworth.widget.haul"
    /// How many finds the list widgets can show at their largest.
    ///
    /// Sized for `.systemLarge`, which is what the writer has to fill: four
    /// rows occupied about a third of that tile and left a visibly empty
    /// bottom half, because this number was chosen when the list only ever
    /// rendered at `.systemMedium`.
    static let maxRecentFinds = 6
    /// `WidgetGuessData`, for the Daily guess widget.
    static let guessKey = "snapworth.widget.guess"
}

// ── Daily guess ───────────────────────────────────────────────────────────────

/// The daily guess game's streak, as the Daily guess widget needs it: the last
/// day played and the streak on that day. Written by the app when a guess is
/// made and on every launch (`WidgetDataStore.writeGuess`).
///
/// The day numbering lives here, not in the app's `DailyGuess`, because the
/// widget has to know when "today" moves on without the app running, and both
/// sides must count days the same way. `DailyGuess.dayNumber` calls this.
struct WidgetGuessData: Codable, Equatable {
    /// `dayNumber` of the last day played; 0 before the first.
    var lastDay: Int
    /// Days played in a row, as of `lastDay`.
    var streak: Int

    static let empty = WidgetGuessData(lastDay: 0, streak: 0)

    /// Where the rotation is counted from (#411). Only sets which round falls
    /// on which date, so it is in the past.
    static let epoch = DateComponents(year: 2026, month: 10, day: 1)

    /// Which day of the rotation `date` falls on, counting from 1, in the
    /// calendar's time zone.
    ///
    /// Counted in the Gregorian calendar, whatever the phone's calendar is.
    /// `epoch` is a Gregorian date, and read in the calendar the user picked
    /// it is a different one: under the Japanese calendar the year 2026 is in
    /// the current era, two thousand years ahead, so every day was day 1, the
    /// game played its first round forever and a guess made once read as
    /// played for good. Under the Buddhist calendar (Thailand's default) it
    /// is the year 1483, a different round from everyone else's. Only the
    /// time zone is taken from `calendar`, so the day still turns at local
    /// midnight.
    static func dayNumber(for date: Date, calendar: Calendar = .current) -> Int {
        let gregorian = Calendar.gregorian(in: calendar.timeZone)
        guard let start = gregorian.date(from: epoch) else { return 1 }
        let days = gregorian.dateComponents([.day], from: gregorian.startOfDay(for: start),
                                            to: gregorian.startOfDay(for: date)).day ?? 0
        return max(1, days + 1)
    }

    func hasPlayed(on date: Date, calendar: Calendar = .current) -> Bool {
        lastDay > 0 && lastDay == Self.dayNumber(for: date, calendar: calendar)
    }

    /// The streak as of `date`: kept while the last play was today or
    /// yesterday, else 0. The same rule as `DailyGuessRecord.streak(on:)`.
    func liveStreak(on date: Date, calendar: Calendar = .current) -> Int {
        guard lastDay > 0 else { return 0 }
        let today = Self.dayNumber(for: date, calendar: calendar)
        return (today == lastDay || today == lastDay + 1) ? streak : 0
    }
}

extension Calendar {
    /// The Gregorian calendar in `timeZone`: for a fixed date written as
    /// year, month and day (`WidgetGuessData.epoch`, a Year in Finds year),
    /// which means something else in the Japanese or Buddhist calendar.
    static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

// ── Compact money, for the accessory families ────────────────────────────────

extension WidgetHaulData {
    /// `$1.2K` rather than `$1,240`.
    ///
    /// A circular accessory is about 72 points across; a four-figure total with
    /// a thousands separator does not fit there at a legible size.
    ///
    /// Both boundaries are decided *after* rounding, which is where this went
    /// wrong twice. Choosing the branch from the raw value put 999.6 in the
    /// sub-thousand case, printing the "$1000" the abbreviation exists to
    /// avoid; and it made 9,999 read "$10.0K" while 10,000 read "$10K" — the
    /// same number, spelled two ways, one dollar apart.
    ///
    /// The sign is prefixed to the whole thing, not left inside the amount.
    /// Interpolating the signed number straight after the "$" printed a loss
    /// as "$-1.2K", and the month's profit is the one consumer that expects
    /// negatives. The app spells the same figure "−$420"
    /// (`FlipsViewModel.signedMoney`), and one number must not read two ways
    /// on two surfaces — so this uses the same U+2212 minus.
    ///
    /// Never traps. `Int(Double)` does outside Int's range, and a month's
    /// profit has no ceiling on a row saved before the app capped its money
    /// fields (`MoneyInput.ceiling`): a pasted 22-digit "price" crashed the
    /// widget extension on every timeline.
    static func compactMoney(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let dollars = value.rounded()
        let sign = dollars < 0 ? "−" : ""
        let magnitude = abs(dollars)
        guard magnitude >= 1_000 else { return "\(sign)$\(Int(magnitude))" }

        let thousands = (magnitude / 100).rounded() / 10
        guard thousands >= 10 else {
            return "\(sign)$\(String(format: "%.1f", thousands))K"
        }
        return "\(sign)$\(String(format: "%.0f", thousands.rounded()))K"
    }

    /// `compactMoney` in a ledger currency (#224). Dollars keep the "$1.2K"
    /// form. Any other currency is printed whole, as `locale` writes it ("1,240
    /// lei", "1.240 €"): where the symbol goes and what a "K" reads as differ
    /// by locale, and a wrong abbreviation is worse than a long figure on a
    /// tile that scales its text down to fit. The minus is U+2212, as above.
    static func compactMoney(_ value: Double, code: String,
                             locale: Locale = .current) -> String {
        guard code != "USD" else { return compactMoney(value) }
        guard value.isFinite else { return "—" }
        let whole = value.rounded()
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = locale
        f.currencyCode = code
        f.maximumFractionDigits = 0
        let money = f.string(from: NSNumber(value: abs(whole)))
            ?? "\(String(format: "%.0f", abs(whole))) \(code)"
        return whole < 0 ? "−\(money)" : money
    }

    /// The one number, when there is room for one number.
    ///
    /// The likely total when the writer had one — the figure the app prints
    /// under "Your finds are worth", and a complication that disagrees with
    /// the app by a third is worse than no complication. `totalHigh` only for
    /// a blob from a build that did not write it.
    var compactTotal: String { Self.compactMoney(totalLikely ?? totalHigh) }

    var compactRange: String {
        "\(Self.compactMoney(totalLow))–\(Self.compactMoney(totalHigh))"
    }

    /// "8 finds" / "1 find". Spelled out because the accessory families have no
    /// room for a label beside the number.
    var findsLabel: String {
        String(localized: "\(itemCount) finds")
    }

    /// A display range, respelled for VoiceOver.
    ///
    /// `ScanResult.formattedRange` and every `WidgetFind.range` carry an en
    /// dash, which a voice either reads as "dash" or drops — and dropping it
    /// runs the two figures together into a number that means nothing. Only
    /// the separator changes; the money is already formatted.
    static func spoken(_ range: String) -> String {
        range.replacingOccurrences(
            of: "\u{2013}",
            with: String(localized: " to ",
                         comment: "Spoken separator between the two ends of a range"))
    }

    /// The haul range as a sentence, for VoiceOver.
    ///
    /// `formattedRange` is display text, and the widgets were handing it
    /// straight to `accessibilityLabel`. "$348–$620" is announced as "348 dash
    /// 620" — or the en dash is swallowed entirely, depending on the voice, so
    /// the two figures run together into one number that is not the answer to
    /// anything. A range has to be spoken as a range.
    var spokenRange: String {
        guard hasScans else { return String(localized: "nothing scanned yet") }
        return String(localized: "\(Self.money(totalLow)) to \(Self.money(totalHigh))")
    }

    /// The whole haul as one sentence, for a widget that should be a single
    /// VoiceOver element rather than five unlabelled fragments and a symbol
    /// name.
    var spokenHaul: String {
        guard hasScans else { return String(localized: "SnapWorth. Nothing scanned yet.") }
        return String(localized:
            "SnapWorth haul, \(Self.itemsLabel(itemCount)) scanned, worth \(spokenRange).")
    }

    /// "8 items" / "1 item".
    ///
    /// Static because the Quick Scan widget's entry carries a bare count
    /// rather than a whole haul — which is how it came to hardcode the plural
    /// and greet a brand-new user with "1 items in your haul" on the very
    /// first impression the widget ever makes. Three widgets were spelling
    /// this out inline; one of them got it wrong.
    static func itemsLabel(_ count: Int) -> String {
        String(localized: "\(count) items")
    }
}

// ── Palette ──────────────────────────────────────────────────────────────────
//
// The widget extension cannot import `DesignSystem.swift`, so its palette was
// typed by hand — and drifted. Every accent ended up at a *light-mode* value
// sitting on a dark tile, which is the wrong half of each adaptive pair, and
// two of them failed WCAG AA on the ground they were drawn on: terracotta at
// 3.29:1 and warm grey at 3.82:1 against the old `#2C2C2C`, both carrying
// 10-13pt text. The app had already done exactly this work — `snapWarmGray`
// was 3.1:1 on cream and was darkened to 5.7:1 — and the widget's copy never
// got it.
//
// The hexes live here, in the file both targets compile, and
// `DesignSystem.swift` reads them for its dark-mode values while the
// extension's `Color` extension reads them for its fixed ones. Being strings
// rather than `Color`s is what lets a test in the app target compute the
// contrast ratios — which is how the drift was found.

/// Brand hexes for a dark surface.
enum SnapDarkHex {

    /// The widget tile, and the camera screen in the app: a dark surface by
    /// design rather than by theme, so it does not adapt.
    static let charcoal = "1C1714"

    /// Cream. Text on `charcoal`, and on any filled accent.
    static let cream = "FBF7F2"

    // Accents, at their dark-mode values. A widget tile is dark, so the
    // light-mode values are the wrong half of each pair — which is what was
    // shipping in the extension.
    static let terracotta = "E8845F"
    static let sage = "8FB08A"
    static let warmGray = "B0A297"
    static let espresso = "F0E9E2"
    /// Amber stays *light* in both themes — it is a highlight, not a surface —
    /// which is why anything drawn on it needs fixed dark ink.
    static let amber = "E5BE7C"

    /// The app's dark-theme surfaces. Not used by the widget extension, whose
    /// tile is `charcoal` in both themes — they live here so the whole palette
    /// is measurable from one place.
    static let ground = "17120F"
    static let card = "221B17"

    /// Terracotta as a *filled* surface with cream on top: the Quick Scan tile
    /// and the medium widget's Scan chip.
    ///
    /// A fill and a foreground are opposite requirements — a foreground on a
    /// dark ground wants lifting, a fill under cream wants darkening — and one
    /// token was doing both jobs. Cream on the old `#C9583A` fill was 3.99:1,
    /// and on the foreground terracotta above it would be 2.53:1. This is
    /// `snapTerracotta` darkened until cream clears AA: 5.43:1.
    static let terracottaFill = "A8482C"

    /// The far end of the Quick Scan gradient. 6.99:1 under cream.
    static let terracottaFillDeep = "8F3B22"
}

// ── Recent finds, and Scans left ─────────────────────────────────────────────
//
// Both live here rather than in the widget views because the app test target
// cannot import the widget extension. The two defects below compiled fine and
// were invisible to every test: a widget's strings are only testable if the
// strings are in the shared model.

extension WidgetHaulData {
    /// The rows the "Recent finds" widget should draw, newest first.
    ///
    /// `recentFinds` is a v2 key, so a 1.3.x blob decodes it to `[]` — the
    /// hand-written `init(from:)` defaults every v2 field — while `itemCount`
    /// and the totals decode from v1 perfectly. That is exactly the case this
    /// model documents above: an update installs the new extension before the
    /// user next opens the app. The widget's header branched on `hasScans` and
    /// its body on `recentFinds.isEmpty`, so it rendered "$348 – $620" and
    /// "Nothing scanned yet" at the same time. A v1 blob does carry one find,
    /// in `lastItemName`/`lastItemRange` — draw that instead of claiming there
    /// are none.
    func recentRows(limit: Int) -> [WidgetFind] {
        if !recentFinds.isEmpty { return Array(recentFinds.prefix(limit)) }
        guard hasScans, !lastItemName.isEmpty else { return [] }
        return [WidgetFind(id: "last", name: lastItemName, range: lastItemRange)]
    }

    /// What the "Scans left" widget is looking at.
    ///
    /// Three states, not a number with a fallback. Every read used
    /// `freeScansRemaining ?? 0`, and nil on a non-Pro blob does not mean
    /// zero — it means the app has never written a count: no blob in the App
    /// Group yet, a decode failure, or a v1 blob from an install that has not
    /// been reopened since the update. Zero is the alarming branch, a large
    /// terracotta "0" captioned "Back tomorrow, or go Pro", and it was being
    /// shown to people whose whole daily allowance was untouched.
    enum ScansLeft: Equatable {
        case pro(streak: Int)
        case remaining(Int)
        case unknown
    }

}

extension WidgetHaulData.ScansLeft {
    /// The widget is called "Scans left", and for a subscriber the answer is
    /// "unlimited" — so that is what the big line says, at every size.
    ///
    /// It used to hand the slot to the streak and print "5-day streak", which
    /// answered a question nobody had asked of *this* widget: a subscriber
    /// with a live streak was never told their scans were unlimited, and the
    /// one state that did say so ("Pro", streak zero) is the state they see
    /// least. The streak has not been dropped — it moved to the subtitle,
    /// under the answer rather than in place of it.
    var headline: String {
        switch self {
        case .pro:                 return "∞"
        case .remaining(let left): return "\(left)"
        case .unknown:             return "—"
        }
    }

    var subtitle: String {
        switch self {
        case .pro(let streak):
            return streak > 0
                ? String(localized: "Unlimited · \(streak)-day streak")
                : String(localized: "Unlimited scans")
        case .remaining(0):
            return String(localized: "Back tomorrow, or go Pro")
        case .remaining(let left):
            // The number is the headline above this line, so the subtitle is
            // the noun on its own and inflects without carrying the count.
            return left == 1
                ? String(localized: "free scan left today")
                : String(localized: "free scans left today")
        case .unknown:
            return String(localized: "Open SnapWorth")
        }
    }

    /// The same string as `headline`, delegated rather than copied.
    ///
    /// These held two different switches over the same three cases until Pro
    /// stopped printing its streak here, at which point the bodies became
    /// identical — two names for one string table, free to drift apart while
    /// they were meant to agree. They stay separate members because a circular
    /// accessory is about 72 points across and a Home Screen tile is not, so
    /// the day one of them needs a shorter form is the day this stops being an
    /// alias. Until then there is exactly one place to change.
    var circularValue: String { headline }

    var spoken: String {
        switch self {
        case .pro(let streak):
            return streak > 0
                ? String(localized: "Unlimited scans, \(streak) day scanning streak")
                : String(localized: "Unlimited scans")
        case .remaining(0):
            return String(localized: "No free scans left today")
        case .remaining(let left):
            return String(localized: "\(left) free scans left today")
        case .unknown:
            return String(localized: "Scan count not available yet. Open SnapWorth.")
        }
    }

    /// True only when the count is known and spent — the view paints terracotta
    /// here, which reads as "you are out" and must not fire on `.unknown`.
    var isSpent: Bool { self == .remaining(0) }

    /// `subtitle`, except that a spent allowance says when it comes back —
    /// the same "Next free scan at 8:00 PM" the Scan tab's capsule shows.
    ///
    /// "Back tomorrow" was wrong for most of the world while the allowance
    /// reset at UTC midnight, which is the evening in the Americas and the
    /// small hours of *today* in Bucharest. Since 1.13 it is usually the
    /// local midnight, but not always (a trip, a backend that still counts
    /// UTC), so the time is printed rather than assumed: `.remaining(0)` is
    /// only reached before `freeScansReset()`, which is the instant passed
    /// here and the one `refreshBoundaries` schedules an entry for.
    func subtitle(nextFreeScan: Date, timeZone: TimeZone = .current,
                  locale: Locale = .current) -> String {
        guard isSpent else { return subtitle }
        return Self.nextFreeScanLine(nextFreeScan, timeZone: timeZone, locale: locale)
    }

    /// `spoken`, with the same return time after "No free scans left today".
    func spoken(nextFreeScan: Date, timeZone: TimeZone = .current,
                locale: Locale = .current) -> String {
        guard isSpent else { return spoken }
        return [spoken, Self.nextFreeScanLine(nextFreeScan, timeZone: timeZone, locale: locale)]
            .joined(separator: ". ")
    }

    private static func nextFreeScanLine(_ reset: Date, timeZone: TimeZone,
                                         locale: Locale) -> String {
        let time = WidgetHaulData.clockTime(reset, timeZone: timeZone, locale: locale)
        return String(localized: "Next free scan at \(time)")
    }
}

// ── Freshness ────────────────────────────────────────────────────────────────
//
// A widget renders an entry, and an entry has a date. Everything below asks
// whether a stored number still describes the period it was written for, using
// that date rather than `Date.now` — so the answer is the same whether it is
// computed for a timeline entry scheduled at a boundary or for a test.

// ── The free-scan day ────────────────────────────────────────────────────────

/// Where the free allowance's day turns over, as the app last learned it.
///
/// `quota.py` counted UTC days until 1.13: the reset came at 7 pm in New York
/// and 2 am in Bucharest. A 1.13 build sends its zone (`X-Time-Zone`) and the
/// server counts that zone's days — but not always straight away, and not
/// always the zone asked for. It moves a subject's zone at most once a week,
/// a backend from before 1.13 never does, and it says which zone it used
/// (`X-Quota-Time-Zone`). So there are two zones here: the one the server
/// counted in, and the one the next request will ask it to move to.
///
/// While they differ, the server may or may not move on the next request. If
/// it stays, a use is back at the counted zone's next midnight; if it moves,
/// it counts the use against the new zone's day the app's last scan fell in
/// (`X-Last-Scan`, `quota._carry`), so it is back at the asked-for zone's
/// next midnight. The later of the two is right whichever way it goes. When
/// the zones agree that is just the next midnight.
///
/// The app and the widget both compile this, so the counter, "Next free scan
/// at …", the reminder and the widget cannot disagree about it.
struct QuotaClock: Equatable {
    /// The zone the server last said it counts this install's days in.
    var counted: TimeZone
    /// The zone the next request asks for, when the server may still move to
    /// it; nil when it will not (a backend that ignores `X-Time-Zone`).
    var asking: TimeZone?

    /// Stored by `FreeScanCounter` when a backend answered a quota request
    /// without naming a zone: it counts UTC days and will not move.
    static let legacyServer = "-"

    static var utc: TimeZone { TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0) ?? .gmt }

    init(counted: TimeZone, asking: TimeZone?) {
        self.counted = counted
        self.asking = asking
    }

    /// From what `FreeScanCounter` stores: nil before the server has said
    /// anything (it counts UTC until the first 1.13 request reaches it, and
    /// may move then), `legacyServer`, or a zone id.
    init(stored: String?, phone: TimeZone = .current) {
        guard let stored else {
            self.init(counted: Self.utc, asking: phone)
            return
        }
        if stored == Self.legacyServer {
            self.init(counted: Self.utc, asking: nil)
        } else {
            self.init(counted: TimeZone(identifier: stored) ?? Self.utc, asking: phone)
        }
    }

    /// The instant an allowance counted at `stamped` comes back.
    func expiry(of stamped: Date) -> Date {
        let reset = Self.nextMidnight(after: stamped, in: counted)
        guard let asking else { return reset }
        return max(reset, Self.nextMidnight(after: stamped, in: asking))
    }

    /// Whether a count written at `stamped` still describes the day `now`
    /// falls in. A stamp in the future (the clock went back) still counts:
    /// reading it as spent for a while is safer than as reset.
    func isCurrent(_ stamped: Date, at now: Date) -> Bool {
        now < expiry(of: stamped)
    }

    /// The first instant of the day after the one `date` falls in, in
    /// `zone`. From the day's interval rather than "start of day plus one
    /// day", which lands an hour late after a day that DST started at
    /// midnight (Santiago, Havana, Beirut): that day begins at 01:00 and
    /// adding a day keeps the 01:00.
    static func nextMidnight(after date: Date, in zone: TimeZone) -> Date {
        let calendar = Calendar.gregorian(in: zone)
        return calendar.dateInterval(of: .day, for: date)?.end
            ?? date.addingTimeInterval(86_400)
    }
}

extension WidgetHaulData {
    /// A UTC calendar: the day every build before 1.13 was counted on, and
    /// the one a backend from before 1.13 still counts. `QuotaClock` decides
    /// which day applies; this is kept for what is genuinely about UTC.
    static var serverCalendar: Calendar {
        Calendar.gregorian(in: QuotaClock.utc)
    }

    /// The next UTC midnight after `now`: when a UTC-counted allowance comes
    /// back.
    static func nextServerDay(after now: Date) -> Date {
        QuotaClock.nextMidnight(after: now, in: QuotaClock.utc)
    }

    /// When `freeScansRemaining` stops describing the day: what the app
    /// wrote, or for a blob from before 1.13, the clock that applies before
    /// the server has said anything — UTC days, possibly moving to the
    /// phone's zone, so the later of the two midnights.
    func freeScansReset(phone: TimeZone = .current) -> Date {
        freeScansResetAt ?? QuotaClock(stored: nil, phone: phone).expiry(of: updatedAt)
    }

    /// A reset as a time of day on the phone's clock — a UTC midnight is
    /// "7:00 PM" in New York and "2:00 AM" in Bucharest, a local one "12:00 AM".
    /// No date: the reset is nearly always within a day, so "2:00 AM" means
    /// the next one.
    static func clockTime(_ date: Date, timeZone: TimeZone = .current,
                          locale: Locale = .current) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = timeZone
        style.locale = locale
        return date.formatted(style)
    }

    /// Whether `freeScansRemaining` still describes the day `now` falls in.
    func quotaIsCurrent(at now: Date, phone: TimeZone = .current) -> Bool {
        now < freeScansReset(phone: phone)
    }

    /// The streak as the app would compute it: the stored count if the last
    /// scan was today or yesterday, else zero. Mirrors `ScanStreak.current()`,
    /// including its use of the *local* calendar — the streak is a habit, and a
    /// habit is kept in the timezone you live in, unlike the allowance.
    ///
    /// A blob written before `streakLastScan` existed has no date to test
    /// against, so its count is taken at face value: showing a possibly-stale
    /// streak for one launch is better than blanking a real one.
    func liveStreak(at now: Date) -> Int {
        guard streak > 0 else { return 0 }
        guard let last = streakLastScan else { return streak }
        let calendar = Calendar.current
        if calendar.isDate(last, inSameDayAs: now) { return streak }
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: now) else {
            return streak
        }
        return calendar.isDate(last, inSameDayAs: yesterday) ? streak : 0
    }

    /// Whether `monthProfit` still describes the month `now` falls in. The
    /// figure is labelled "This month" in the widget, so once this is false the
    /// label is a false claim and the number has to go.
    func monthIsCurrent(at now: Date) -> Bool {
        Calendar.current.isDate(updatedAt, equalTo: now, toGranularity: .month)
    }

    /// The month's profit, or nil once the month it belongs to has ended.
    func monthProfit(at now: Date) -> Double? {
        guard monthIsCurrent(at: now) else { return nil }
        return monthProfit
    }

    /// The flip count behind `monthProfit(at:)`, zeroed on the same boundary so
    /// the two cannot disagree — "$0 from 6 flips" is worse than either alone.
    func monthFlips(at now: Date) -> Int {
        monthIsCurrent(at: now) ? monthFlips : 0
    }

    /// Everything sold in the month, on the same boundary as the other two —
    /// a sold count that outlived its month would caption October with
    /// September's sales just as the profit figure once did.
    func monthSold(at now: Date) -> Int {
        monthIsCurrent(at: now) ? monthSold : 0
    }

    /// The month's profit as the widget prints it, in each currency it was
    /// made in: "$214", "80 lei · $12". Nil exactly when `monthProfit(at:)` is.
    /// A blob with no parts was written before currencies, and reads as dollars.
    func monthProfitText(at now: Date, locale: Locale = .current) -> String? {
        guard let profit = monthProfit(at: now) else { return nil }
        guard let parts = monthProfitParts, !parts.isEmpty else {
            return Self.compactMoney(profit)
        }
        return parts.map { Self.compactMoney($0.amount, code: $0.code, locale: locale) }
            .joined(separator: " · ")
    }

    /// Whether the month reads as a loss: every currency it was made in is one.
    func monthProfitIsLoss(at now: Date) -> Bool {
        guard let profit = monthProfit(at: now) else { return false }
        guard let parts = monthProfitParts, !parts.isEmpty else { return profit < 0 }
        return parts.allSatisfy { $0.amount < 0 }
    }

    /// What the "Scans left" widget is looking at, as of `now`.
    func scansLeft(at now: Date, phone: TimeZone = .current) -> ScansLeft {
        if isPro { return .pro(streak: liveStreak(at: now)) }
        guard let left = freeScansRemaining else { return .unknown }
        guard quotaIsCurrent(at: now, phone: phone) else {
            // The allowance has reset since this was written, and the app has
            // not run to record a scan against the new day — so the whole
            // allowance is available. Saying so beats both the stale zero and
            // an em dash.
            guard let allowance = freeScanAllowance, allowance > 0 else { return .unknown }
            return .remaining(allowance)
        }
        return .remaining(left)
    }

    /// The instants at which one of the snapshots above stops being true.
    ///
    /// The providers emitted a single entry dated `.now` with a blind hourly
    /// `.after` policy, so every refresh re-read the same frozen numbers and
    /// nothing was scheduled where they actually expire. A timeline entry at
    /// each boundary makes the correction happen without the app running.
    ///
    /// Three boundaries, because the three values are scoped differently:
    /// the allowance's reset (`freeScansReset`, which since 1.13 is usually
    /// the next local midnight), the next local midnight (the streak), and the
    /// start of the next local month (the profit). Deduplicated, because the
    /// first two are usually the same instant. `freeScansReset` nil is a
    /// caller with no blob, which gets the next UTC midnight as before.
    static func refreshBoundaries(after now: Date, freeScansReset: Date? = nil) -> [Date] {
        var dates: [Date] = []

        dates.append(freeScansReset ?? nextServerDay(after: now))

        let local = Calendar.current
        if let nextLocalDay = local.date(byAdding: .day, value: 1,
                                         to: local.startOfDay(for: now)) {
            dates.append(nextLocalDay)
        }
        if let nextMonth = local.dateInterval(of: .month, for: now)?.end {
            dates.append(nextMonth)
        }

        return Set(dates.filter { $0 > now }).sorted()
    }
}

// ── Pending action ───────────────────────────────────────────────────────────

extension WidgetBridge {
    /// A Control Centre tap waiting for the app to notice it.
    ///
    /// A Control Widget cannot carry a `widgetURL` the way a Home Screen widget
    /// can — it runs an App Intent instead. That intent opens the app, which
    /// means posting a navigation notification from `perform()` races the
    /// app's own launch: on a cold start there is no view listening yet, and
    /// the tap is silently swallowed. Leaving the request here instead lets the
    /// app drain it when it is ready, cold start or resume alike.
    static let pendingActionKey = "snapworth.widget.pendingAction"
    /// When the waiting action was asked for. Written with it, read with it.
    static let pendingActionDateKey = "snapworth.widget.pendingActionDate"

    /// How long a waiting tap stays worth acting on.
    ///
    /// A tap is an instruction about *now* — "open the camera, I am standing
    /// in front of something". Nothing aged one out: the writer stored no
    /// time, the reader returned whatever was there regardless, and nothing
    /// clears the key on background. So a press the app never came forward to
    /// drain — a launch the system killed, a phone locked on the way out of a
    /// pocket, a mind changed — sat in the App Group until the next launch,
    /// whenever that was, and then opened the camera for a tap from days ago.
    ///
    /// Five minutes is far longer than any real hand-off (a cold launch is
    /// seconds) and far shorter than "later today".
    static let pendingActionTTL: TimeInterval = 5 * 60

    enum PendingAction: String {
        case scan
    }

    static func request(_ action: PendingAction, now: Date = Date()) {
        guard let suite = UserDefaults(suiteName: appGroupID) else { return }
        suite.set(action.rawValue, forKey: pendingActionKey)
        suite.set(now, forKey: pendingActionDateKey)
    }

    /// The waiting action, if any, and only while it is still fresh. Clears it
    /// either way, so a tap is acted on once — re-reading on every foreground
    /// would otherwise reopen the camera every time the user came back.
    static func takePendingAction(now: Date = Date()) -> PendingAction? {
        guard let suite = UserDefaults(suiteName: appGroupID),
              let raw = suite.string(forKey: pendingActionKey) else { return nil }
        let requested = suite.object(forKey: pendingActionDateKey) as? Date
        suite.removeObject(forKey: pendingActionKey)
        suite.removeObject(forKey: pendingActionDateKey)
        // No date means a request written by a build from before this key
        // existed. Its age is unknowable, so it is dropped rather than acted
        // on — losing one tap across one upgrade, against reopening the camera
        // for an arbitrarily old one.
        guard let requested, isFresh(requested: requested, now: now) else { return nil }
        return PendingAction(rawValue: raw)
    }

    /// Whether a request written at `requested` is still worth acting on.
    ///
    /// Pure, so the window is testable without an App Group — the same split
    /// `flashMode` and `hasExpired` use.
    ///
    /// A negative age means the clock moved backwards between the write and
    /// the read, which makes the age meaningless rather than small. Dropped
    /// for the same reason an undated one is.
    static func isFresh(requested: Date, now: Date) -> Bool {
        let age = now.timeIntervalSince(requested)
        return age >= 0 && age <= pendingActionTTL
    }
}

// ── Live Activity ────────────────────────────────────────────────────────────

/// A thrift run: one trip, one running total.
///
/// Deliberately not the whole library. The haul widgets already answer "what is
/// everything worth"; this answers "what have I found *since I walked in*",
/// which is the number you want while deciding whether the next thing is worth
/// picking up. `startedAt` is what makes that possible — the app counts only
/// scans at or after it.
struct ThriftRunAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var itemCount: Int
        var totalLow: Double
        var totalHigh: Double
        var lastItemName: String

        var formattedRange: String {
            guard itemCount > 0 else { return "$0" }
            return "\(WidgetHaulData.money(totalLow))–\(WidgetHaulData.money(totalHigh))"
        }

        var compactTotal: String { WidgetHaulData.compactMoney(totalHigh) }

        var findsLabel: String {
            String(localized: "\(itemCount) finds")
        }

        static let empty = ContentState(itemCount: 0, totalLow: 0, totalHigh: 0,
                                        lastItemName: "")
    }

    var startedAt: Date
}
