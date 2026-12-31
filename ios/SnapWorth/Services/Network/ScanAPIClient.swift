import Foundation
import ImageIO
import os
import UIKit

// ── Where the number came from (#40) ─────────────────────────────────────────

/// The backend's `valuation_source`: whether real sales backed the estimate.
///
/// Anything but an exact "comps" is `.model` — a missing field (every server
/// before #41), an unknown future value, a typo. The two mistakes are not
/// symmetric: calling a comps-backed number an AI estimate undersells it,
/// while calling a model guess sales-backed is the unsupported claim #35 was
/// about. So the wording that claims sales is reachable only from "comps".
enum ValuationSource: String, Codable, Equatable {
    case model
    case comps

    init(serverValue: String?) {
        self = serverValue == ValuationSource.comps.rawValue ? .comps : .model
    }

    /// The caption beside the confidence badge.
    var caption: String {
        switch self {
        case .model: return String(localized: "AI estimate")
        case .comps: return String(localized: "Based on recent sales")
        }
    }

    /// The result card's VoiceOver value, and what is announced on reveal.
    func spokenSummary(range: String, confidence: String) -> String {
        switch self {
        case .model: return String(localized: "\(range). \(confidence) AI estimate.")
        case .comps: return String(localized: "\(range). \(confidence) Based on recent sales.")
        }
    }

    func revealAnnouncement(range: String, confidence: String) -> String {
        switch self {
        case .model:
            return String(localized: "Estimated resale value \(range). \(confidence) AI estimate.")
        case .comps:
            return String(localized:
                "Estimated resale value \(range). \(confidence) Based on recent sales.")
        }
    }
}

// ── API response model ────────────────────────────────────────────────────────
struct ScanAPIResponse: Decodable {
    let itemName: String
    let brand: String
    let category: String
    let conditionNotes: String
    let estValueLowUsd: Double
    let estValueHighUsd: Double
    let confidence: String
    /// Legacy field. The backend stopped sending it in September 2026 (#49):
    /// it had been a hardcoded 0 since 1.2, the model never produced it and no
    /// comps source exists, and no UI surface renders it. Decoded as optional
    /// with a 0 default, so its absence is the normal case and its presence in
    /// an old cached response is harmless.
    ///
    /// Kept here only because `ScanResult.soldListingsCount` is persisted in
    /// SwiftData, and the store's schema is additive-only. A real
    /// comparable-sales count, when it ships, uses a new name.
    let soldListingsCount: Int
    let listingTitle: String
    let listingDescription: String
    /// Free scans left after this one, straight from the server. `nil` for Pro
    /// and when the quota store was unreachable — the caller must fall back to
    /// its local count rather than invent a number.
    let freeScansRemaining: Int?

    // ── v2 detail (#87) ──────────────────────────────────────────────────────
    // Everything the backend has returned since July and the app ignored: the
    // four price points, the computed confidence with its reasons, what drives
    // the value, what was assumed, how to sharpen the estimate, and the
    // authenticity read. All optional — an older server simply omits them.
    let confidenceScore: Int?
    let confidenceSummary: String?
    let confidenceReasons: [String]
    /// One token per entry of `confidenceReasons`, same order — see
    /// `ConfidenceReason`. Empty from a server before the codes and on a free
    /// scan, which is sent no reasons either.
    let confidenceReasonCodes: [String]
    let quickSalePriceUsd: Double?
    let expectedPriceUsd: Double?
    let bestCasePriceUsd: Double?
    let worstCasePriceUsd: Double?
    /// The expected price after the server's bounds, sent on every tier —
    /// unlike `expectedPriceUsd`, which is blanked for free users. What the
    /// app's own maths use; see `ValuationDetail.likely`. Nil from a server
    /// older than the field.
    let likelyPriceUsd: Double?
    let valueDrivers: [String]
    let assumptions: [String]
    let uncertaintyFactors: [String]
    let improveEstimate: [String]
    let authenticityAssessment: String?
    let authenticityReasoning: String?
    let demand: String?
    let supply: String?
    let conditionGrade: String?
    let size: String?
    let era: String?
    let material: String?
    /// `.model` unless the server said, exactly, "comps". See `ValuationSource`.
    let valuationSource: ValuationSource
    /// Which scan prompt priced this item (`v2`, `v2.1`, …). Nil from a
    /// server older than the field, and when it sent an empty string. Kept in
    /// `ValuationDetail.promptVersion`, so that an exported sale can be scored
    /// against the prompt that made its estimate (#214).
    let promptVersion: String?
    /// "Could also be" (1.11): at most two other names the item may have,
    /// most likely first. Empty when the read was certain, on a corrected or
    /// typed scan, and from a server older than the field.
    let alternativeIdentities: [String]

    /// The free first-week fix this scan can have (1.13): the server's
    /// `X-Fix-Ref`, sent only to a free user in their first week who asked
    /// (`FreeFixRequest.offer`). A header, not a key, so it is not decoded.
    var fixRef: String?
    /// The server took this re-read as the free fix it named
    /// (`X-Free-Fix: applied`), without spending a scan.
    var freeFixApplied = false

    /// `CaseIterable` so the lenient-decoding tests (#222) cover every key,
    /// including one added after them.
    enum CodingKeys: String, CodingKey, CaseIterable {
        case itemName            = "item_name"
        case brand
        case category
        case conditionNotes      = "condition_notes"
        case estValueLowUsd      = "est_value_low_usd"
        case estValueHighUsd     = "est_value_high_usd"
        case confidence
        case soldListingsCount   = "sold_listings_count"
        case listingTitle        = "listing_title"
        case listingDescription  = "listing_description"
        case freeScansRemaining  = "free_scans_remaining"
        case confidenceScore     = "confidence_score"
        case confidenceSummary   = "confidence_summary"
        case confidenceReasons   = "confidence_reasons"
        case confidenceReasonCodes = "confidence_reason_codes"
        case quickSalePriceUsd   = "quick_sale_price_usd"
        case expectedPriceUsd    = "expected_price_usd"
        case bestCasePriceUsd    = "best_case_price_usd"
        case worstCasePriceUsd   = "worst_case_price_usd"
        case likelyPriceUsd      = "likely_price_usd"
        case valueDrivers        = "value_drivers"
        case assumptions
        case uncertaintyFactors  = "uncertainty_factors"
        case improveEstimate     = "improve_estimate"
        case authenticityAssessment = "authenticity_assessment"
        case authenticityReasoning  = "authenticity_reasoning"
        case demand, supply
        case conditionGrade      = "condition_grade"
        case size, era, material
        case valuationSource     = "valuation_source"
        case promptVersion       = "prompt_version"
        case alternativeIdentities = "alternative_identities"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        itemName            = try c.decode(String.self, forKey: .itemName)
        brand               = try c.decode(String.self, forKey: .brand)
        category            = try c.decode(String.self, forKey: .category)
        conditionNotes      = try c.decode(String.self, forKey: .conditionNotes)
        estValueLowUsd      = try c.decode(Double.self, forKey: .estValueLowUsd)
        estValueHighUsd     = try c.decode(Double.self, forKey: .estValueHighUsd)
        confidence          = try c.decode(String.self, forKey: .confidence)
        listingTitle        = try c.decode(String.self, forKey: .listingTitle)
        listingDescription  = try c.decode(String.self, forKey: .listingDescription)

        // Everything below is optional, and each field is read on its own
        // (#222): a wrong type costs that one field, logged by key, instead
        // of failing a scan the user has already been charged for. A list
        // falls back to `[]` and anything else to its absent value — what a
        // server that omits the field produces.
        soldListingsCount   = c.lenient(Int.self, forKey: .soldListingsCount) ?? 0
        freeScansRemaining  = c.lenient(Int.self, forKey: .freeScansRemaining)
        confidenceScore     = c.lenientWholeNumber(forKey: .confidenceScore)
        confidenceSummary   = c.lenient(String.self, forKey: .confidenceSummary)
        confidenceReasons   = c.lenient([String].self, forKey: .confidenceReasons) ?? []
        confidenceReasonCodes = c.lenient([String].self, forKey: .confidenceReasonCodes) ?? []
        quickSalePriceUsd   = c.lenient(Double.self, forKey: .quickSalePriceUsd)
        expectedPriceUsd    = c.lenient(Double.self, forKey: .expectedPriceUsd)
        bestCasePriceUsd    = c.lenient(Double.self, forKey: .bestCasePriceUsd)
        worstCasePriceUsd   = c.lenient(Double.self, forKey: .worstCasePriceUsd)
        likelyPriceUsd      = c.lenient(Double.self, forKey: .likelyPriceUsd)
        valueDrivers        = c.lenient([String].self, forKey: .valueDrivers) ?? []
        assumptions         = c.lenient([String].self, forKey: .assumptions) ?? []
        uncertaintyFactors  = c.lenient([String].self, forKey: .uncertaintyFactors) ?? []
        improveEstimate     = c.lenient([String].self, forKey: .improveEstimate) ?? []
        authenticityAssessment = c.lenient(String.self, forKey: .authenticityAssessment)
        authenticityReasoning  = c.lenient(String.self, forKey: .authenticityReasoning)
        demand              = c.lenient(String.self, forKey: .demand)
        supply              = c.lenient(String.self, forKey: .supply)
        conditionGrade      = c.lenient(String.self, forKey: .conditionGrade)
        size                = c.lenient(String.self, forKey: .size)
        era                 = c.lenient(String.self, forKey: .era)
        material            = c.lenient(String.self, forKey: .material)
        // Decoded as a string and mapped, so an unknown value degrades to
        // `.model` just as a mistyped one does.
        valuationSource     = ValuationSource(serverValue:
            c.lenient(String.self, forKey: .valuationSource))
        promptVersion       = c.lenient(String.self, forKey: .promptVersion)
            .flatMap { $0.isEmpty ? nil : $0 }
        alternativeIdentities = c.lenient([String].self, forKey: .alternativeIdentities) ?? []
    }

    /// Memberwise init retained for mocks and previews.
    init(itemName: String, brand: String, category: String, conditionNotes: String,
         estValueLowUsd: Double, estValueHighUsd: Double, confidence: String,
         soldListingsCount: Int = 0, listingTitle: String, listingDescription: String,
         freeScansRemaining: Int? = nil,
         confidenceScore: Int? = nil, confidenceSummary: String? = nil,
         confidenceReasons: [String] = [], confidenceReasonCodes: [String] = [],
         quickSalePriceUsd: Double? = nil,
         expectedPriceUsd: Double? = nil, bestCasePriceUsd: Double? = nil,
         worstCasePriceUsd: Double? = nil, likelyPriceUsd: Double? = nil,
         valueDrivers: [String] = [],
         assumptions: [String] = [], uncertaintyFactors: [String] = [],
         improveEstimate: [String] = [], authenticityAssessment: String? = nil,
         authenticityReasoning: String? = nil, demand: String? = nil, supply: String? = nil,
         conditionGrade: String? = nil, size: String? = nil, era: String? = nil,
         material: String? = nil, valuationSource: ValuationSource = .model,
         promptVersion: String? = nil, alternativeIdentities: [String] = []) {
        self.itemName = itemName
        self.brand = brand
        self.category = category
        self.conditionNotes = conditionNotes
        self.estValueLowUsd = estValueLowUsd
        self.estValueHighUsd = estValueHighUsd
        self.confidence = confidence
        self.soldListingsCount = soldListingsCount
        self.listingTitle = listingTitle
        self.listingDescription = listingDescription
        self.freeScansRemaining = freeScansRemaining
        self.confidenceScore = confidenceScore
        self.confidenceSummary = confidenceSummary
        self.confidenceReasons = confidenceReasons
        self.confidenceReasonCodes = confidenceReasonCodes
        self.quickSalePriceUsd = quickSalePriceUsd
        self.expectedPriceUsd = expectedPriceUsd
        self.bestCasePriceUsd = bestCasePriceUsd
        self.worstCasePriceUsd = worstCasePriceUsd
        self.likelyPriceUsd = likelyPriceUsd
        self.valueDrivers = valueDrivers
        self.assumptions = assumptions
        self.uncertaintyFactors = uncertaintyFactors
        self.improveEstimate = improveEstimate
        self.authenticityAssessment = authenticityAssessment
        self.authenticityReasoning = authenticityReasoning
        self.demand = demand
        self.supply = supply
        self.conditionGrade = conditionGrade
        self.size = size
        self.era = era
        self.material = material
        self.valuationSource = valuationSource
        self.promptVersion = promptVersion
        self.alternativeIdentities = alternativeIdentities
    }
}

// MARK: - Lenient optional fields (#222)

/// Where an optional `/scan` field that did not decode is reported.
///
/// `decodeIfPresent` accepts `null` or absence but throws on a wrong type, and
/// one throw used to fail the whole scan — after the free allowance was
/// charged, so the retry was the paywall. Builds up to and including 1.5.0
/// (build 20) still decode that way, which is why `contract/README.md` rule 2 still binds
/// the server; this only keeps later builds from being among them.
///
/// Reported by **key**, never value: the value is model output about the
/// user's item, and the key is one of a fixed set.
enum ScanFieldDecoding {
    private static let log = Logger(subsystem: "eu.snapworth.app", category: "scan")

    static func reportUndecodable(_ key: CodingKey) {
        log.error("scan field \(key.stringValue, privacy: .public) has the wrong type; read as absent")
        Analytics.shared.track(.scanFieldUndecodable(field: key.stringValue))
    }
}

extension KeyedDecodingContainer {
    /// `try? decodeIfPresent`, plus a report when the key was there with a
    /// type that did not decode. `null` and absence are not reported.
    func lenient<T: Decodable>(_ type: T.Type, forKey key: Key) -> T? {
        do {
            return try decodeIfPresent(type, forKey: key)
        } catch {
            ScanFieldDecoding.reportUndecodable(key)
            return nil
        }
    }

    /// An integer the server may also write as a whole-number double
    /// (`37.0`). A fractional one (`37.5`) is a wrong type, like a string.
    func lenientWholeNumber(forKey key: Key) -> Int? {
        guard let number = lenient(Double.self, forKey: key) else { return nil }
        guard let whole = Int(exactly: number) else {
            ScanFieldDecoding.reportUndecodable(key)
            return nil
        }
        return whole
    }
}

// MARK: - Valuation detail (#87)

/// The "why this price" payload, kept with the scan.
///
/// One Codable blob stored on `ScanResult.valuationDetailData` rather than
/// nineteen new SwiftData properties: it is only ever read whole for one
/// result's panel, never queried across rows, and a single optional `Data`
/// column is the smallest possible additive migration (the same reasoning as
/// `valueHistoryData`). Nil for every scan saved before this shipped and for
/// any server that does not send the fields; the panel simply does not appear.
struct ValuationDetail: Codable, Equatable {
    var confidenceScore: Int?
    var confidenceSummary: String?
    var confidenceReasons: [String] = []
    /// `confidenceReasons` as codes, by position. Optional, unlike the list
    /// beside it: this blob is decoded with the synthesised `init(from:)`,
    /// which requires every non-optional key, and every blob written before
    /// the codes has none — a non-optional here would have made each of
    /// those finds lose its panel. Read through `shownConfidenceReasons`.
    var confidenceReasonCodes: [String]?
    var quickSale: Double?
    var expected: Double?
    var bestCase: Double?
    var worstCase: Double?
    var valueDrivers: [String] = []
    var assumptions: [String] = []
    var uncertaintyFactors: [String] = []
    var improveEstimate: [String] = []
    var authenticityAssessment: String?
    var authenticityReasoning: String?
    var demand: String?
    var supply: String?
    var conditionGrade: String?
    var size: String?
    var era: String?
    var material: String?
    /// Set only when comps backed the estimate; nil means the model, which is
    /// every blob written before #40. Kept out of `isEmpty` for that reason —
    /// it is provenance, not panel content. Read it through `source`.
    var valuationSource: ValuationSource?
    /// The scan prompt behind this estimate, as the server named it. Nil on
    /// every blob written before the field (#214), which the flips export
    /// writes as `unknown`. Provenance, like `valuationSource`: kept out of
    /// `isEmpty` and `lacksProDetail`. A re-read replaces the blob, so this
    /// always names the prompt behind the estimate on screen.
    var promptVersion: String?

    /// The price the app's own maths start from: `likely_price_usd`, the
    /// model's expected price after the server's bounds, at the condition the
    /// model graded (`conditionGrade`) — the same basis as the scan's low and
    /// high. Read through `ScanResult.currentPriceRange`, never directly.
    ///
    /// Stored for every tier, where `expected` is Pro-only on the wire and so
    /// nil on a free scan. Not panel content: kept out of `isEmpty` (a blob
    /// holding only this would render an empty panel) and out of
    /// `lacksProDetail` (a free scan carries it, so counting it would call
    /// every free blob full). Nil on every blob written before the field.
    var likely: Double?

    /// "Could also be" (1.11), as the scan sent it; nil when it sent none
    /// and on every blob written before the field. Optional for the reason
    /// `confidenceReasonCodes` is. Not panel content: it is shown beside
    /// "Not this item?", on every tier, so it is kept out of `isEmpty` and
    /// `lacksProDetail`. A re-read replaces the blob, and a corrected one
    /// carries none, so the choices go once one is taken.
    var alternativeIdentities: [String]?

    var source: ValuationSource { valuationSource ?? .model }

    /// Nil when the response carried nothing beyond the v1 fields, so an old
    /// server never produces an empty panel.
    init?(response r: ScanAPIResponse) {
        confidenceScore = r.confidenceScore
        confidenceSummary = r.confidenceSummary
        confidenceReasons = r.confidenceReasons
        confidenceReasonCodes = r.confidenceReasonCodes.isEmpty ? nil : r.confidenceReasonCodes
        quickSale = r.quickSalePriceUsd
        expected = r.expectedPriceUsd
        bestCase = r.bestCasePriceUsd
        worstCase = r.worstCasePriceUsd
        // A server older than this field sent the same number only under
        // its ladder name — and, since 44a107e, only to Pro.
        likely = r.likelyPriceUsd ?? r.expectedPriceUsd
        valueDrivers = r.valueDrivers
        assumptions = r.assumptions
        uncertaintyFactors = r.uncertaintyFactors
        improveEstimate = r.improveEstimate
        authenticityAssessment = r.authenticityAssessment
        authenticityReasoning = r.authenticityReasoning
        demand = r.demand
        supply = r.supply
        conditionGrade = r.conditionGrade
        size = r.size
        era = r.era
        material = r.material
        valuationSource = r.valuationSource == .comps ? .comps : nil
        promptVersion = r.promptVersion
        alternativeIdentities = r.alternativeIdentities.isEmpty ? nil : r.alternativeIdentities
        guard !isEmpty else { return nil }
    }

    init() {}

    var isEmpty: Bool {
        confidenceScore == nil && confidenceSummary == nil && confidenceReasons.isEmpty
            && quickSale == nil && expected == nil && bestCase == nil && worstCase == nil
            && valueDrivers.isEmpty && assumptions.isEmpty && uncertaintyFactors.isEmpty
            && improveEstimate.isEmpty && authenticityAssessment == nil
            && demand == nil && supply == nil && conditionGrade == nil
            && size == nil && era == nil && material == nil
    }

    /// True when this holds only what a free scan is sent: the confidence
    /// score, its one-line summary and the condition grade.
    ///
    /// The server blanks everything else on a free response
    /// (`_PRO_ONLY_DETAIL_FIELDS` in main.py) and the blob is written once, at
    /// scan time. So a find scanned before its owner subscribed stays this
    /// thin forever, and the Pro panel — which shows only the sections that
    /// have content — rendered a score, a sentence and "good" to someone who
    /// had just paid to see the rest. On a fresh result the sheet offers a
    /// re-read; a find reopened from My Finds or My Flips says why its panel
    /// is thin instead, and is never re-read — see `FullDetailOffer`.
    var lacksProDetail: Bool {
        confidenceReasons.isEmpty && quickSale == nil && expected == nil
            && bestCase == nil && worstCase == nil
            && valueDrivers.isEmpty && assumptions.isEmpty && uncertaintyFactors.isEmpty
            && improveEstimate.isEmpty && authenticityAssessment == nil
            && authenticityReasoning == nil && demand == nil && supply == nil
            && size == nil && era == nil && material == nil
    }

    /// The price points that exist, floor to ceiling, ready to render.
    ///
    /// `isExpected` rather than a comparison against the label: the view used
    /// to pick out the expected row with `row.label == "Expected"`, which is a
    /// test against display copy and stops being true the moment the copy is
    /// translated.
    var ladder: [(label: String, value: Double, isExpected: Bool)] {
        var rows: [(String, Double, Bool)] = []
        if let v = worstCase, v > 0 {
            rows.append((String(localized: "Floor", comment: "Price ladder row"), v, false))
        }
        if let v = quickSale, v > 0 {
            rows.append((String(localized: "Quick sale", comment: "Price ladder row"), v, false))
        }
        if let v = expected, v > 0 {
            rows.append((String(localized: "Expected", comment: "Price ladder row"), v, true))
        }
        if let v = bestCase, v > 0 {
            rows.append((String(localized: "Best case", comment: "Price ladder row"), v, false))
        }
        return rows.map { (label: $0.0, value: $0.1, isExpected: $0.2) }
    }

    // The four fields below arrive as tokens from closed vocabularies
    // (`valuation.py` validates each one and sends the token, never prose), and
    // were printed as received: `cannot_verify`, `likeNew · M · Fleece`,
    // "Demand high" — debug output on the main Pro panel, in every language.
    // Each is now worded by a client enum, and a token this build does not know
    // is dropped rather than shown.

    /// The reasons for the confidence score, as the panel shows them: in the
    /// app's language for each code this build knows, as the server wrote
    /// them otherwise — a find saved before the codes, a code newer than this
    /// build. See `ServerCopy.text` for why English keeps the server's words.
    ///
    /// Matched by position, and only when the two lists are the same length:
    /// codes that do not line up with the reasons cannot be trusted to say
    /// which reason is which, so the reasons are shown as sent.
    func shownConfidenceReasons(inEnglish: Bool = ServerCopy.appIsInEnglish) -> [String] {
        guard let codes = confidenceReasonCodes, codes.count == confidenceReasons.count else {
            return confidenceReasons
        }
        return zip(confidenceReasons, codes).map { reason, code in
            ServerCopy.text(server: reason, translated: ConfidenceReason(rawValue: code)?.label,
                            inEnglish: inEnglish)
        }
    }

    /// `conditionGrade` as the condition picker words it.
    var gradeLabel: String? {
        conditionGrade.flatMap(Condition.init(serverGrade:))?.label
    }

    /// Identification facts worth a line: grade, size, era, material.
    var facts: [String] {
        [gradeLabel, size, era, material].compactMap { $0 }.filter { !$0.isEmpty }
    }

    /// `facts`, with the grade marked as the model's read rather than stated
    /// as the item's condition. For a result whose condition the user has
    /// corrected — see `ValuationDetailView.factsRow`.
    var factsWithReadGrade: [String] {
        let rest = [size, era, material].compactMap { $0 }.filter { !$0.isEmpty }
        guard let grade = gradeLabel else { return rest }
        return [String(localized: "AI read: \(grade)")] + rest
    }

    var authenticityRead: AuthenticityRead? {
        authenticityAssessment.flatMap(AuthenticityRead.init(serverValue:))
    }

    /// Demand and supply, attributed to the model.
    ///
    /// Always prefixed: the prompt asks for both with no data source behind
    /// them (`prompts.py`), and SnapWorth has no market data. Printed bare,
    /// "high demand" reads as a fact about the market rather than the model's
    /// guess at it — the claim the listing copy is careful never to make.
    var marketRead: String? {
        let demandLabel = demand.flatMap(MarketDemand.init(serverValue:))?.label
        let supplyLabel = supply.flatMap(MarketSupply.init(serverValue:))?.label
        switch (demandLabel, supplyLabel) {
        case let (demandLabel?, supplyLabel?):
            return String(localized: "AI read: \(demandLabel), \(supplyLabel)")
        case let (only?, nil), let (nil, only?):
            return String(localized: "AI read: \(only)")
        case (nil, nil):
            return nil
        }
    }

    /// The Rarity chip's word, from `supply`. Nil when the model gave none
    /// or a token this build does not know.
    var rarityLabel: String? {
        supply.flatMap(MarketSupply.init(serverValue:))?.rarityLabel
    }

    /// The Era chip's text: the model's period as written ("1990s",
    /// "2015-2020"), like the facts line. Nil when it gave none.
    var shownEra: String? {
        guard let era = era?.trimmingCharacters(in: .whitespacesAndNewlines), !era.isEmpty else {
            return nil
        }
        return era
    }

    func encoded() -> Data? { try? JSONEncoder().encode(self) }

    static func decode(_ data: Data?) -> ValuationDetail? {
        guard let data, let detail = try? JSONDecoder().decode(ValuationDetail.self, from: data),
              !detail.isEmpty else { return nil }
        return detail
    }
}

/// `authenticity_assessment` — `valuation.py` `_AUTHENTICITY`.
///
/// Worded as what one photo shows, under a heading that already says so:
/// an observation, never a verdict.
enum AuthenticityRead: String, CaseIterable {
    case noConcerns    = "no_concerns"
    case minorConcerns = "minor_concerns"
    case cannotVerify  = "cannot_verify"
    case likelyReplica = "likely_replica"

    init?(serverValue raw: String) {
        self.init(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    var label: String {
        switch self {
        case .noConcerns:    return String(localized: "No concerns", comment: "Authenticity read")
        case .minorConcerns: return String(localized: "Minor concerns", comment: "Authenticity read")
        case .cannotVerify:  return String(localized: "Can't tell from this photo", comment: "Authenticity read")
        case .likelyReplica: return String(localized: "Likely a replica", comment: "Authenticity read")
        }
    }
}

/// `confidence_reason_codes` — `confidence.py`, one per reason the server
/// sends in `confidence_reasons`.
///
/// Those reasons are English clauses the server builds from the signals it
/// measured, and the Pro panel printed them as received in every language.
/// Each is worded here instead; `ValuationDetail.shownConfidenceReasons`
/// decides when. Written as the clauses they replace — lower case, no full
/// stop — because that is how the panel sets them. The two category reasons
/// leave the category out: the server names it in English, and a translated
/// sentence around an English word reads worse than none.
enum ConfidenceReason: String, CaseIterable {
    case brandIdentified        = "brand_identified"
    case brandUnidentified      = "brand_unidentified"
    case brandNotFromLabel      = "brand_not_from_label"
    case describedNotPhotographed = "described_not_photographed"
    case rangeUnusable          = "range_unusable"
    case rangeTight             = "range_tight"
    case rangeVeryWide          = "range_very_wide"
    case rangeModeratelyWide    = "range_moderately_wide"
    case rangeSinglePrice       = "range_single_price"
    case photoSoft              = "photo_soft"
    case photoLightingUneven    = "photo_lighting_uneven"
    case photoLowResolution     = "photo_low_resolution"
    case photoLowContrast       = "photo_low_contrast"
    case photoClear             = "photo_clear"
    case photoLimitsConfidence  = "photo_limits_confidence"
    case categoryEstablished    = "category_established"
    case categoryVaried         = "category_varied"
    case itemRecognised         = "item_recognised"
    case itemUncertain          = "item_uncertain"
    case modelUnconfirmed       = "model_unconfirmed"
    case authenticityNoConcerns = "authenticity_no_concerns"
    case likelyReplica          = "likely_replica"
    case authenticityUnverified = "authenticity_unverified"
    case marketRead             = "market_read"
    case marketReadIncomplete   = "market_read_incomplete"
    case analysisComplete       = "analysis_complete"
    case analysisPartial        = "analysis_partial"
    case estimateAdjusted       = "estimate_adjusted"

    var label: String {
        switch self {
        case .brandIdentified:
            return String(localized: "the brand is identified", comment: "Confidence reason")
        case .brandUnidentified:
            return String(localized: "the brand could not be identified", comment: "Confidence reason")
        case .brandNotFromLabel:
            return String(localized: "the brand was not confirmed from a label photo", comment: "Confidence reason")
        case .describedNotPhotographed:
            return String(localized: "the estimate is from a description, not a photo", comment: "Confidence reason")
        case .rangeUnusable:
            return String(localized: "the price range is not usable", comment: "Confidence reason")
        case .rangeTight:
            return String(localized: "the price range is tight", comment: "Confidence reason")
        case .rangeVeryWide:
            return String(localized: "the price range is very wide", comment: "Confidence reason")
        case .rangeModeratelyWide:
            return String(localized: "the price range is moderately wide", comment: "Confidence reason")
        case .rangeSinglePrice:
            return String(localized: "the range was estimated from a single price", comment: "Confidence reason")
        case .photoSoft:
            return String(localized: "the photo is soft or out of focus", comment: "Confidence reason")
        case .photoLightingUneven:
            return String(localized: "the lighting is uneven — too dark or blown out", comment: "Confidence reason")
        case .photoLowResolution:
            return String(localized: "the photo is low resolution, so small details like tags aren't legible",
                          comment: "Confidence reason")
        case .photoLowContrast:
            return String(localized: "the item doesn't stand out clearly from the background",
                          comment: "Confidence reason")
        case .photoClear:
            return String(localized: "the photo is clear enough to work from", comment: "Confidence reason")
        case .photoLimitsConfidence:
            return String(localized: "the photo quality limits how confident this estimate can be",
                          comment: "Confidence reason")
        case .categoryEstablished:
            return String(localized: "this category has a well-established resale market",
                          comment: "Confidence reason")
        case .categoryVaried:
            return String(localized: "values in this category vary a lot between individual items",
                          comment: "Confidence reason")
        case .itemRecognised:
            return String(localized: "the item was recognised confidently", comment: "Confidence reason")
        case .itemUncertain:
            return String(localized: "the item could not be identified with certainty", comment: "Confidence reason")
        case .modelUnconfirmed:
            return String(localized: "the exact model could not be pinned down", comment: "Confidence reason")
        case .authenticityNoConcerns:
            return String(localized: "no authenticity concerns", comment: "Confidence reason")
        case .likelyReplica:
            return String(localized: "the item may not be authentic", comment: "Confidence reason")
        case .authenticityUnverified:
            return String(localized: "authenticity could not be verified from the photo", comment: "Confidence reason")
        case .marketRead:
            return String(localized: "the AI gave a read on demand and supply", comment: "Confidence reason")
        case .marketReadIncomplete:
            return String(localized: "the AI's read on demand and supply is incomplete", comment: "Confidence reason")
        case .analysisComplete:
            return String(localized: "the analysis is complete", comment: "Confidence reason")
        case .analysisPartial:
            return String(localized: "the analysis came back partial", comment: "Confidence reason")
        case .estimateAdjusted:
            return String(localized: "the estimate was outside the plausible range for this category and was adjusted",
                          comment: "Confidence reason")
        }
    }
}

/// `demand` — `valuation.py` `_DEMAND`. Only ever shown inside
/// `ValuationDetail.marketRead`, which attributes it to the model.
enum MarketDemand: String, CaseIterable {
    case high, medium, low

    init?(serverValue raw: String) {
        self.init(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    var label: String {
        switch self {
        case .high:   return String(localized: "high demand", comment: "The model's read of demand")
        case .medium: return String(localized: "medium demand", comment: "The model's read of demand")
        case .low:    return String(localized: "low demand", comment: "The model's read of demand")
        }
    }
}

/// `supply` — `valuation.py` `_SUPPLY`. Same rule as `MarketDemand`.
enum MarketSupply: String, CaseIterable {
    case scarce, moderate, abundant

    init?(serverValue raw: String) {
        self.init(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    var label: String {
        switch self {
        case .scarce:   return String(localized: "scarce supply", comment: "The model's read of supply")
        case .moderate: return String(localized: "moderate supply", comment: "The model's read of supply")
        case .abundant: return String(localized: "abundant supply", comment: "The model's read of supply")
        }
    }

    /// The same read, as the result's Rarity chip words it (1.9.2). Supply is
    /// "how many comparable units are typically available" (`prompts.py`),
    /// which is what rarity means to a reseller: no second field, and no
    /// second guess that could disagree with this one.
    var rarityLabel: String {
        switch self {
        case .scarce:   return String(localized: "Rare", comment: "Rarity chip: the model read supply as scarce")
        case .moderate: return String(localized: "Uncommon", comment: "Rarity chip: the model read supply as moderate")
        case .abundant: return String(localized: "Common", comment: "Rarity chip: the model read supply as abundant")
        }
    }
}

/// `category` — the eleven the scan prompt offers the model (`prompts.py`).
///
/// The app's one copy of that list. There were two, and they had drifted: the
/// trend card kept an emoji table and printed the server's token capitalised,
/// in English under a translated heading; analytics kept `ItemCategory`, whose
/// set had grown bags, media and beauty (which the prompt never offers) and
/// lost books, furniture and sports — so a sports scan was counted as "other"
/// here and as "sports" in the server's own tally.
///
/// The server does not hold the model to the list (`valuation.py` passes the
/// word through), so anything else is `.other`. That is the rule the server's
/// tallies apply (`notify._normalise_category`), which keeps the two counting
/// a scan in the same bucket. The raw value is the wire token — analytics and
/// the server; `label` is for the screen.
enum ScanCategory: String, CaseIterable {
    case clothing, shoes, accessories, electronics, books, furniture
    case home, sports, toys, collectibles, other

    init(normalizing raw: String) {
        self = ScanCategory(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            ?? .other
    }

    var label: String {
        switch self {
        case .clothing:     return String(localized: "Clothing")
        case .shoes:        return String(localized: "Shoes")
        case .accessories:  return String(localized: "Accessories")
        case .electronics:  return String(localized: "Electronics")
        case .books:        return String(localized: "Books")
        case .furniture:    return String(localized: "Furniture")
        case .home:         return String(localized: "Home")
        case .sports:       return String(localized: "Sports")
        case .toys:         return String(localized: "Toys")
        case .collectibles: return String(localized: "Collectibles")
        case .other:        return String(localized: "Other")
        }
    }

    /// The same marks the server's scan feed uses (`notify.CATEGORY_EMOJI`).
    var emoji: String {
        switch self {
        case .clothing:     return "🧥"
        case .shoes:        return "👟"
        case .accessories:  return "👜"
        case .electronics:  return "📱"
        case .books:        return "📚"
        case .furniture:    return "🪑"
        case .home:         return "🏠"
        case .sports:       return "⚽"
        case .toys:         return "🧸"
        case .collectibles: return "🏺"
        case .other:        return "📦"
        }
    }
}

// ── Client ────────────────────────────────────────────────────────────────────
actor ScanAPIClient {
    static let shared = ScanAPIClient()
    private init() {}

    /// Shared pinned session — see `CertificatePinning.swift`. Using the shared
    /// instance (rather than a private one) is what puts API traffic behind the
    /// pinning delegate; a locally-built session would silently bypass it.
    private let session: URLSession = .snapWorthAPI

    /// Uploads `image` to the backend and returns the AI analysis.
    /// When `Config.mockScans` is true, returns realistic canned data instantly.
    /// `tagImage` is an optional close-up of the item's label (#88). When
    /// present it is uploaded alongside the item photo and the backend hands
    /// both to one model call; when absent nothing changes.
    func scan(image: UIImage, tagImage: UIImage? = nil) async throws -> ScanAPIResponse {
        if Config.mockScans {
            return try await mockScan(sharpened: tagImage != nil)
        }
        return try await liveScan(image: image, tagImage: tagImage)
    }

    /// The item photo with the close-ups taken beside it (1.9.2), in one
    /// model call. `reread` says whether this is a second look at an item
    /// already scanned, which the server keeps out of `/trends`; without it
    /// the server takes a tag photo to mean a re-read, which is what every
    /// build before this one meant by sending one.
    func scan(image: UIImage, extras: ScanExtraPhotos, reread: Bool) async throws -> ScanAPIResponse {
        if Config.mockScans {
            return try await mockScan(sharpened: !extras.isEmpty)
        }
        return try await liveScan(image: image, tagImage: extras.tag, flawImage: extras.flaws,
                                  reread: reread)
    }

    /// A re-read of an item the person says was named wrongly (1.11):
    /// `identity` is what it actually is, as they typed it, and the close-ups
    /// kept with the find go again so the re-read sees what the first one
    /// saw. The server cleans `identity` as it cleans a description, so
    /// `isSendableDescription` is the test for it too.
    func scan(image: UIImage, extras: ScanExtraPhotos, identity: String) async throws -> ScanAPIResponse {
        if Config.mockScans {
            return try await mockScan(sharpened: true)
        }
        return try await liveScan(image: image, tagImage: extras.tag, flawImage: extras.flaws,
                                  reread: true,
                                  identity: identity.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// The longest description `/scan/text` takes (`prompts.MAX_DESCRIPTION`).
    /// The server refuses past it rather than truncating, so the field stops
    /// here.
    static let maxDescriptionLength = 200

    /// Whether `text` is worth sending: at least three characters once
    /// trimmed, a letter among them, and within `maxDescriptionLength`. The
    /// server's own rule (`main._clean_description`), checked here so the
    /// button is off rather than a request coming back 400.
    nonisolated static func isSendableDescription(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= 3 && trimmed.count <= maxDescriptionLength
            && trimmed.contains(where: \.isLetter)
    }

    /// "Type it instead": an item described in words, priced like a photo.
    /// Same allowance and the same response as `scan(image:)`; confidence
    /// stops below High and says why (`described_not_photographed`).
    func scan(description: String) async throws -> ScanAPIResponse {
        let text = description.trimmingCharacters(in: .whitespacesAndNewlines)
        if Config.mockScans {
            return try await mockScan()
        }
        var request = URLRequest(url: Config.baseURL.appendingPathComponent("scan/text"))
        request.httpMethod = "POST"
        try await request.requireBearerToken()
        request.setQuotaTimeZone()
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["description": text])

        let (data, http) = try await request.sendRetryingAuth(on: session)
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 402 {
                FreeScanCounter.noteQuotaResponse(http, isFreeAnswer: true)
            }
            throw ScanAPIError.from(http, data: data)
        }
        let decoded = try JSONDecoder().decode(ScanAPIResponse.self, from: data)
        FreeScanCounter.noteQuotaResponse(http, isFreeAnswer: decoded.freeScansRemaining != nil)
        return decoded
    }

    /// What a barcode names, worded for the Type it instead field (`/barcode`).
    /// Free and spends no scan: the price comes from `scan(description:)`
    /// once the user has seen the match. `symbology` is VisionKit's name for
    /// what it read, which the server needs to tell a UPC-E from an EAN-8.
    func lookupBarcode(code: String, symbology: String) async throws -> BarcodeMatch {
        if Config.mockScans {
            try await Task.sleep(for: .seconds(0.8))
            // The mock's sample is what the server would send, in English as
            // the server's descriptions are; only the description is shown.
            let sample = "Book: The Hobbit by J.R.R. Tolkien, HarperCollins, 1991"
            return BarcodeMatch(code: code, kind: "book", title: sample, description: sample)
        }
        var request = URLRequest(url: Config.baseURL.appendingPathComponent("barcode"))
        request.httpMethod = "POST"
        try await request.requireBearerToken()
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["code": code, "symbology": symbology])

        let (data, http) = try await request.sendRetryingAuth(on: session)
        guard (200..<300).contains(http.statusCode) else {
            throw ScanAPIError.from(http, data: data)
        }
        return try JSONDecoder().decode(BarcodeMatch.self, from: data)
    }

    /// Legit check (#90): two to four close-ups, one model call, a read on
    /// whether they show the usual signs of a replica. `brand`, `itemName`
    /// and `category` are what the item scan identified; the server fences
    /// them as data and compares against that brand.
    func legitCheck(photos: [(LegitPhotoSlot, UIImage)], brand: String, itemName: String,
                    category: String) async throws -> LegitAPIResponse {
        if Config.mockScans {
            try await Task.sleep(for: .seconds(2.2))
            return LegitAPIResponse(
                verdict: "some_concerns",
                reasons: ["The inside label's font is evenly spaced, like the brand's current labels.",
                          "The logo's stitching is uneven, with a loose thread under the second letter."],
                unclearPhotos: [], promptVersion: "legit-v1")
        }
        // Each at the scan's upload size: the small print on a label and the
        // engraving on a zip are what this is read for.
        var encoded: [(LegitPhotoSlot, Data)] = []
        for (slot, image) in photos {
            guard let data = await Self.encodeForUpload(image) else {
                throw ScanAPIError.imageEncodingFailed
            }
            encoded.append((slot, data))
        }

        var request = URLRequest(url: Config.baseURL.appendingPathComponent("legit"))
        request.httpMethod = "POST"
        try await request.requireBearerToken()
        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.legitMultipart(
            photos: encoded,
            // Within the server's form limits (`promptsafety.MAX_*`), which
            // answer anything longer with a 422 for the whole check.
            fields: [("brand", String(brand.prefix(100))),
                     ("item_name", String(itemName.prefix(200))),
                     ("category", String(category.prefix(50)))],
            boundary: boundary)

        let (data, http) = try await request.sendRetryingAuth(on: session)
        guard (200..<300).contains(http.statusCode) else {
            throw ScanAPIError.from(http, data: data)
        }
        return try JSONDecoder().decode(LegitAPIResponse.self, from: data)
    }

    /// `/legit`'s body: one file part per photo, named by its slot, then the
    /// item's text fields. Internal and static so a test can read it.
    static func legitMultipart(photos: [(LegitPhotoSlot, Data)], fields: [(String, String)],
                               boundary: String) -> Data {
        var body = Data()
        let crlf = "\r\n"
        for (slot, payload) in photos {
            body.append(Data("--\(boundary)\(crlf)".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(slot.rawValue)\"; filename=\"\(slot.rawValue).jpg\"\(crlf)".utf8))
            body.append(Data("Content-Type: image/jpeg\(crlf)\(crlf)".utf8))
            body.append(payload)
            body.append(Data(crlf.utf8))
        }
        for (name, value) in fields where !value.isEmpty {
            body.append(Data("--\(boundary)\(crlf)".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\(crlf)\(crlf)".utf8))
            body.append(Data(value.utf8))
            body.append(Data(crlf.utf8))
        }
        body.append(Data("--\(boundary)--\(crlf)".utf8))
        return body
    }

    /// Rack scan (#89): one photo of a rail, shelf or bin, read for the
    /// items most worth picking up. Pro-only on the server.
    func rackScan(image: UIImage) async throws -> RackAPIResponse {
        if Config.mockScans {
            try await Task.sleep(for: .seconds(2.2))
            let json = """
            {"candidates": [
              {"rank": 1, "box": {"x": 0.08, "y": 0.18, "width": 0.22, "height": 0.55},
               "position": "second from the left, red plaid", "name": "Pendleton wool board shirt",
               "brand": "Pendleton", "category": "clothing", "low_usd": 25, "high_usd": 60,
               "why": "Wool and a label resellers look for."},
              {"rank": 2, "box": {"x": 0.52, "y": 0.12, "width": 0.24, "height": 0.62},
               "position": "middle, tan canvas", "name": "Carhartt Detroit jacket",
               "brand": "Carhartt", "category": "clothing", "low_usd": 60, "high_usd": 140,
               "why": "Workwear in this colour sells quickly."}
            ], "prompt_version": "rack-v1"}
            """
            return try JSONDecoder().decode(RackAPIResponse.self, from: Data(json.utf8))
        }
        guard let jpegData = await Self.encodeForUpload(image) else {
            throw ScanAPIError.imageEncodingFailed
        }
        var request = URLRequest(url: Config.baseURL.appendingPathComponent("rack"))
        request.httpMethod = "POST"
        try await request.requireBearerToken()
        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        // The same body as a scan: one `file` part, and no tag.
        request.httpBody = Self.buildMultipart(data: jpegData, boundary: boundary)

        let (data, http) = try await request.sendRetryingAuth(on: session)
        guard (200..<300).contains(http.statusCode) else {
            throw ScanAPIError.from(http, data: data)
        }
        return try JSONDecoder().decode(RackAPIResponse.self, from: data)
    }

    // ── Mock ──────────────────────────────────────────────────────────────────

    #if DEBUG
    /// Add beside `-mock-scans` to make every fifth canned scan a 429 with a
    /// 20-second `Retry-After`.
    ///
    /// Haul mode (#93) pauses on a 429 with a countdown and then probes with
    /// one request before resuming two at a time. Seeing that for real costs
    /// twenty model calls and an hour's lockout on the test device; this shows
    /// it in the Simulator in a minute. DEBUG only, and a launch argument, so
    /// an App Store build can never receive it.
    static let mockRateLimitLaunchArgument = "-mock-scan-429"
    private var mockScanCount = 0
    #endif

    private func mockScan(sharpened: Bool = false) async throws -> ScanAPIResponse {
        // Simulate ~2 second network + AI latency
        try await Task.sleep(for: .seconds(2.2))

        #if DEBUG
        mockScanCount += 1
        if CommandLine.arguments.contains(Self.mockRateLimitLaunchArgument),
           mockScanCount % 5 == 0 {
            throw ScanAPIError.rateLimited(detail: "Rate limit: 20 requests/hour.", retryAfter: 20)
        }
        #endif

        // The enum fields carry the tokens the backend actually sends
        // (`valuation.py`), not prose. Mocks written in prose are what let
        // "Demand high · supply abundant" and `cannot_verify` through: the
        // Simulator flow never showed a token, so nobody saw one printed raw.
        let mocks: [ScanAPIResponse] = [
            ScanAPIResponse(
                itemName: "Patagonia Better Sweater 1/4-Zip, Size M",
                brand: "Patagonia",
                category: "clothing",
                conditionNotes: "Good — light pilling on cuffs, no stains or damage",
                estValueLowUsd: 45,
                estValueHighUsd: 90,
                confidence: "High",
                listingTitle: "Patagonia Better Sweater Fleece 1/4-Zip Medium",
                listingDescription: "Classic Patagonia Better Sweater in great used condition. Light pilling typical of normal wear — no stains, holes, or fading. Retails for $149 new. Ships same day in smoke-free home.",
                confidenceScore: 78,
                confidenceSummary: "The brand and model are clearly legible and the item is common on the secondhand market.",
                confidenceReasons: ["Logo and zip pull visible", "Well-known model with steady demand", "Photo is sharp"],
                quickSalePriceUsd: 45, expectedPriceUsd: 62, bestCasePriceUsd: 90, worstCasePriceUsd: 38,
                valueDrivers: ["Classic neutral colourway", "Patagonia's repair reputation keeps resale strong"],
                assumptions: ["Size M as read from the label", "No hidden damage on the reverse"],
                improveEstimate: ["Photograph the inside care tag", "Show the cuffs where pilling gathers"],
                authenticityAssessment: "no_concerns",
                authenticityReasoning: "Label typography, zip and stitching match the current production run.",
                demand: "medium", supply: "abundant", conditionGrade: "good", size: "M", material: "Fleece"
            ),
            ScanAPIResponse(
                itemName: "Levi's 501 Original Straight Jeans, 32x32",
                brand: "Levi's",
                category: "clothing",
                conditionNotes: "Very Good — minimal wear, no fading",
                estValueLowUsd: 28,
                estValueHighUsd: 55,
                confidence: "High",
                listingTitle: "Levi's 501 Original Straight Jeans 32x32 Vintage",
                listingDescription: "Authentic Levi's 501 in excellent secondhand condition. Minimal wear with original dark wash intact. Classic fit that never goes out of style.",
                confidenceScore: 66,
                confidenceSummary: "The model is unmistakable; the era and origin are not visible from this angle.",
                confidenceReasons: ["Red tab and back patch visible", "Wash and fit read as modern", "Inside label not shown"],
                quickSalePriceUsd: 28, expectedPriceUsd: 38, bestCasePriceUsd: 55, worstCasePriceUsd: 22,
                valueDrivers: ["501 is the most-searched vintage denim model", "Dark, even wash"],
                assumptions: ["Imported, not made in USA", "Measured waist matches the tag"],
                improveEstimate: ["Photograph the inside label — a made-in-USA or big-E tab changes the range", "Lay flat and show the hem"],
                demand: "high", supply: "abundant", conditionGrade: "likeNew", size: "32x32", era: "2010s", material: "Denim"
            ),
            ScanAPIResponse(
                itemName: "Nike Air Max 90 Sneakers, Size 10",
                brand: "Nike",
                category: "shoes",
                conditionNotes: "Good — creasing on toe box, clean soles",
                estValueLowUsd: 55,
                estValueHighUsd: 110,
                confidence: "Medium",
                listingTitle: "Nike Air Max 90 White Size 10 — Clean & Ready",
                listingDescription: "Nike Air Max 90 in good used condition. Some normal creasing on the toe box but soles are clean and cushioning is excellent. Includes original laces.",
                confidenceScore: 54,
                confidenceSummary: "The silhouette is clear, but the colourway and the sole condition drive this price and neither is fully visible.",
                confidenceReasons: ["Air Max 90 silhouette is distinctive", "Colourway partly out of frame", "Sole wear not shown"],
                quickSalePriceUsd: 55, expectedPriceUsd: 72, bestCasePriceUsd: 110, worstCasePriceUsd: 45,
                valueDrivers: ["General-release colourways resell steadily; collaborations far higher"],
                assumptions: ["General release, not a collaboration", "Midsole not yellowed"],
                improveEstimate: ["Photograph the sole and heel tab", "Show the size on the tongue label"],
                authenticityAssessment: "cannot_verify",
                authenticityReasoning: "The tongue label and box label are the usual tells, and neither is in frame.",
                demand: "medium", supply: "abundant", conditionGrade: "good", size: "US 10"
            ),
        ]

        let picked = mocks[Int.random(in: 0..<mocks.count)]
        return sharpened ? Self.sharpened(picked) : picked
    }

    /// What a label close-up buys, for the mock-scans scheme: a tighter range,
    /// higher confidence, and evidence that names the tag. The real thing comes
    /// from the model; this only makes the flow visible in the Simulator.
    private static func sharpened(_ base: ScanAPIResponse) -> ScanAPIResponse {
        let low = base.estValueLowUsd + (base.estValueHighUsd - base.estValueLowUsd) * 0.25
        let high = base.estValueHighUsd - (base.estValueHighUsd - base.estValueLowUsd) * 0.1
        return ScanAPIResponse(
            itemName: base.itemName, brand: base.brand, category: base.category,
            conditionNotes: base.conditionNotes,
            estValueLowUsd: low.rounded(), estValueHighUsd: high.rounded(),
            confidence: "High",
            listingTitle: base.listingTitle, listingDescription: base.listingDescription,
            confidenceScore: min(96, (base.confidenceScore ?? 60) + 17),
            confidenceSummary: "The label confirms the model, size and fabric.",
            confidenceReasons: ["Care tag read: size and composition confirmed",
                                "Style code matches the current production run",
                                "Item photo clear enough to grade condition"],
            quickSalePriceUsd: base.quickSalePriceUsd, expectedPriceUsd: base.expectedPriceUsd,
            bestCasePriceUsd: base.bestCasePriceUsd, worstCasePriceUsd: base.worstCasePriceUsd,
            likelyPriceUsd: base.likelyPriceUsd,
            valueDrivers: base.valueDrivers, assumptions: [],
            uncertaintyFactors: base.uncertaintyFactors,
            improveEstimate: [],
            authenticityAssessment: base.authenticityAssessment,
            authenticityReasoning: base.authenticityReasoning,
            demand: base.demand, supply: base.supply,
            conditionGrade: base.conditionGrade, size: base.size, era: base.era,
            material: base.material)
    }

    // ── Live ──────────────────────────────────────────────────────────────────
    private func liveScan(image: UIImage, tagImage: UIImage? = nil, flawImage: UIImage? = nil,
                          reread: Bool? = nil, identity: String? = nil) async throws -> ScanAPIResponse {
        guard let jpegData = await Self.encodeForUpload(image) else {
            throw ScanAPIError.imageEncodingFailed
        }
        // Same longest edge as the item photo: the label's small print is
        // exactly the detail this feature exists to read, so downscaling it
        // further would defeat the point. A failure to encode it is not fatal —
        // the scan proceeds on the item photo alone.
        let tagData = tagImage == nil ? nil : await Self.encodeForUpload(tagImage!)
        // The same for a flaw: its size against the item is what the model
        // is asked to judge, and that needs the detail.
        let flawData = flawImage == nil ? nil : await Self.encodeForUpload(flawImage!)

        let endpoint = Config.baseURL.appendingPathComponent("scan")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        try await request.requireBearerToken()
        request.setQuotaTimeZone()
        // A free user's first-week fixes (1.13). Each is set only inside
        // `FreeFixRequest`'s scope, so every other scan — a subscriber's
        // included — is the request it was.
        let fixOf = FreeFixRequest.fixOf
        if fixOf == nil && FreeFixRequest.offer {
            request.setValue("1", forHTTPHeaderField: "X-Fix-Offer")
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.buildMultipart(data: jpegData, tagData: tagData, flawData: flawData,
                                               reread: reread, identity: identity,
                                               fixOf: fixOf, boundary: boundary)

        let (data, http) = try await request.sendRetryingAuth(
            on: session, delegate: ScanUploadProgress.report.map(UploadProgressDelegate.init))

        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 402 {
                FreeScanCounter.noteQuotaResponse(http, isFreeAnswer: true)
            }
            throw ScanAPIError.from(http, data: data)
        }

        let decoder = JSONDecoder()
        var decoded = try decoder.decode(ScanAPIResponse.self, from: data)
        FreeScanCounter.noteQuotaResponse(http, isFreeAnswer: decoded.freeScansRemaining != nil)
        decoded.fixRef = http.value(forHTTPHeaderField: "X-Fix-Ref")
        decoded.freeFixApplied = fixOf != nil
            && http.value(forHTTPHeaderField: "X-Free-Fix") == "applied"
        return decoded
    }

    /// Longest edge, in pixels, sent to the backend.
    ///
    /// Vision models downsample their input aggressively, so a full 12 MP
    /// capture (≈3.5 MB at quality 0.82) spends roughly 12× the bytes to deliver
    /// the same information. That upload is the dominant term in scan latency —
    /// users are on in-store cellular, where 3.5 MB is ~19 s before the model
    /// has seen a byte, against a 35 s resource timeout.
    ///
    /// 1568 px preserves label and tag legibility, which is what identification
    /// actually depends on.
    static let maxUploadEdge: CGFloat = 1568

    /// A capture or a library pick, decoded once and straight to upload size.
    ///
    /// `UIImage(data:)` is lazy: it holds the file and decodes on first draw.
    /// For a scan the first draw is the freeze-frame behind the analysing
    /// overlay, full-screen, in `body` — so the whole photo was decoded on the
    /// main thread just as the overlay animated in (29 ms for 12 MP, 113 ms
    /// for a 48 MP library pick, in the Simulator on an M4; not measured on a
    /// phone), and the full-size bitmap — 49 MB at 12 MP, 195 MB at 48 MP —
    /// stayed resident until the scan finished. The same warning is on
    /// `decodedThumbnail` below; the scan path was the one place that had
    /// not heeded it.
    ///
    /// Here the decode happens once, off the main thread, at upload size:
    /// `ShouldCacheImmediately` makes ImageIO decode now rather than at first
    /// draw, the thumbnailer decodes toward the target size instead of
    /// producing the full bitmap first, and `WithTransform` applies the EXIF
    /// orientation so a portrait capture stays upright. A 4:3 photo at 1568 px
    /// is 7 MB decoded.
    /// Every consumer of a capture needs at most `maxUploadEdge`: the upload,
    /// the stored copy, Haul's strip and the tag photo all downscale to it or
    /// below, and the freeze-frame sits under a 72% scrim.
    ///
    /// Nothing from the file's metadata survives — the result is a bare
    /// `CGImage` — so GPS is gone before the image exists; see
    /// `UploadEXIFStrippingTests`. Nil when ImageIO cannot read the data.
    ///
    /// Synchronous and `nonisolated` so the camera can run it on the queue
    /// AVFoundation calls back on; `decodedForScan` is the async form.
    nonisolated static func decodeForScan(_ data: Data,
                                          maxEdge: CGFloat = maxUploadEdge) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            return nil
        }
        let options: [CFString: Any] = [
            // Never the embedded EXIF thumbnail, which is 160 px.
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxEdge),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image)
    }

    /// `decodeForScan` off the main actor, for a library pick.
    static func decodedForScan(_ data: Data) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            decodeForScan(data)
        }.value
    }

    /// `downscale` to upload size off the main actor, for an image that
    /// arrives already decoded — Thrift Flip's `UIImagePickerController`
    /// hands over a `UIImage`, not data, so there is nothing to thumbnail.
    static func preparedForScan(_ image: UIImage) async -> UIImage {
        await Task.detached(priority: .userInitiated) {
            downscale(image, maxEdge: maxUploadEdge)
        }.value
    }

    /// Downscale and JPEG-encode off the main actor.
    ///
    /// `Task.detached` matters: `UIGraphicsImageRenderer` on a 12 MP image costs
    /// 80–150 ms and would drop frames if it ran inline on the main actor while
    /// the analysing overlay animates in.
    static func encodeForUpload(
        _ image: UIImage,
        maxEdge: CGFloat = maxUploadEdge,
        quality: CGFloat = 0.8
    ) async -> Data? {
        await Task.detached(priority: .userInitiated) {
            downscale(image, maxEdge: maxEdge).jpegData(compressionQuality: quality)
        }.value
    }

    /// Longest edge, in pixels, of the copy persisted to SwiftData.
    ///
    /// History shows this image in a 2-column grid card and as a hero on the
    /// result sheet — roughly 340pt at 3× — so anything beyond ~1024px is
    /// storing detail no surface displays. At full resolution each scan was
    /// costing 2–3 MB of disk, which is ~1.5 GB for a user with 500 finds.
    static let maxStoredEdge: CGFloat = 1024

    /// Downscale and encode for local persistence, off the main actor.
    ///
    /// This previously ran inline in `ScanViewModel.startScan`, which is
    /// `@MainActor`: encoding a 12 MP capture is 80–150 ms of main-thread work
    /// happening exactly as the analysing overlay animates out and the result
    /// sheet presents. That is a visible hitch at the single most important
    /// moment in the app.
    static func encodeForStorage(
        _ image: UIImage,
        maxEdge: CGFloat = maxStoredEdge,
        quality: CGFloat = 0.75
    ) async -> Data? {
        await Task.detached(priority: .utility) {
            downscale(image, maxEdge: maxEdge).jpegData(compressionQuality: quality)
        }.value
    }

    /// A small copy sized for a thumbnail, produced off the main actor.
    ///
    /// Thrift Flip retained the picker's untouched original — up to ~98MB
    /// decoded — for the whole session purely to paint a 64pt header image.
    ///
    /// - Parameter side: the displayed side in points; the pixel size is
    ///   `side × 3` so the thumbnail is sharp on every current screen.
    static func thumbnail(_ image: UIImage, side: CGFloat) async -> UIImage {
        await Task.detached(priority: .userInitiated) {
            downscale(image, maxEdge: side * 3)
        }.value
    }

    /// Decode a stored JPEG straight to a display-sized image, off the main
    /// actor.
    ///
    /// `UIImage(data:)` is lazy — it holds the data and decodes on first draw,
    /// which happens on the main thread inside `body`. So a cell that looked
    /// like it had done its work in a detached task was still paying a full
    /// 1024px decode per newly-visible row or grid cell, on every filter tap,
    /// sort change and scroll. Rendering here forces the decode where the work
    /// belongs and keeps only the pixels the cell shows.
    ///
    /// - Parameter side: the longest displayed edge in points.
    ///
    /// Decoded by ImageIO straight at the cell's size (`decodeForScan`), not
    /// as the full 1024 px bitmap first and redrawn: a JPEG decoder can skip
    /// most of the work for a reduced size, and the full bitmap was 4 MB of
    /// transient memory per cell. Kept in `thumbnailCache`, so scrolling back
    /// up My Finds or returning to a tab shows what was already decoded
    /// instead of shimmering and decoding it again.
    static func decodedThumbnail(from data: Data, side: CGFloat) async -> UIImage? {
        let key = ThumbnailKey(data: data, pixels: Int(side * 3))
        if let cached = thumbnailCache.object(forKey: key) { return cached }
        return await Task.detached(priority: .utility) {
            guard let image = decodeForScan(data, maxEdge: CGFloat(key.pixels)) else { return nil }
            let cost = Int(image.size.width * image.size.height * image.scale * image.scale) * 4
            thumbnailCache.setObject(image, forKey: key, cost: cost)
            return image
        }.value
    }

    /// Decoded thumbnails by stored photo and pixel size. `NSCache` is
    /// thread-safe and evicts under memory pressure; 48 MB is a few hundred
    /// grid cells, more than a long scroll shows.
    private static let thumbnailCache: NSCache<ThumbnailKey, UIImage> = {
        let cache = NSCache<ThumbnailKey, UIImage>()
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()

    /// The photo's bytes, not a find's id: a re-read can replace a find's
    /// photo, and the same bytes are the same picture wherever they are drawn.
    /// `NSData`'s hash reads only its length and first bytes, so a lookup does
    /// not hash the whole JPEG; equality compares it in full.
    private final class ThumbnailKey: NSObject {
        let data: NSData
        let pixels: Int
        init(data: Data, pixels: Int) {
            self.data = data as NSData
            self.pixels = pixels
        }
        override var hash: Int { data.hash ^ pixels }
        override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? ThumbnailKey else { return false }
            return pixels == other.pixels && data.isEqual(to: other.data as Data)
        }
    }

    /// Aspect-preserving downscale. Returns the original when already small
    /// enough, so a library pick of a tiny image is never upscaled.
    ///
    /// **EXIF/GPS note.** The early return means a small image is *not*
    /// re-rendered, which looks like it could forward the source photo's EXIF
    /// GPS IFD — the coordinates of wherever the item was photographed, from an
    /// app that never asks for location permission. It does not, and the reason
    /// is upstream of this function: `UIImage(data:)` decodes to a `CGImage`
    /// plus orientation and scale, and does not carry the source's metadata
    /// dictionary at all, so `jpegData(compressionQuality:)` has nothing to
    /// write back. By the time an image reaches here the GPS is already gone.
    ///
    /// This is asserted rather than assumed — `UploadEXIFStrippingTests` builds
    /// a genuine geotagged JPEG with ImageIO and checks both the redraw and the
    /// no-redraw path, with a fixture self-check so the suite cannot pass
    /// vacuously. If a future change ever routes original file `Data` to the
    /// network instead of a re-encoded `UIImage`, those tests are what will
    /// catch it.
    nonisolated static func downscale(_ image: UIImage, maxEdge: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxEdge, longest > 0 else { return image }

        let scale = maxEdge / longest
        let target = CGSize(width: (image.size.width * scale).rounded(),
                            height: (image.size.height * scale).rounded())

        let format = UIGraphicsImageRendererFormat.default()
        // Points == pixels. The default is the screen scale, which would
        // silently render a 3× larger bitmap and undo the downscale.
        format.scale = 1
        // Photos have no alpha; an opaque context skips a channel.
        format.opaque = true

        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// `/scan`'s body. Internal and static so a test can read what is sent.
    static func buildMultipart(data: Data, tagData: Data? = nil, flawData: Data? = nil,
                               reread: Bool? = nil, identity: String? = nil,
                               fixOf: String? = nil,
                               boundary: String) -> Data {
        var body = Data()
        let crlf = "\r\n"
        func part(name: String, filename: String, payload: Data) {
            body.append(Data("--\(boundary)\(crlf)".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\(crlf)".utf8))
            body.append(Data("Content-Type: image/jpeg\(crlf)\(crlf)".utf8))
            body.append(payload)
            body.append(Data(crlf.utf8))
        }
        part(name: "file", filename: "scan.jpg", payload: data)
        // The field names the backend reads for the close-ups, label then
        // flaw. Each is omitted entirely when absent, so a single-photo scan
        // is byte-identical to what every earlier version sent.
        if let tagData { part(name: "tag", filename: "tag.jpg", payload: tagData) }
        if let flawData { part(name: "flaws", filename: "flaws.jpg", payload: flawData) }
        func field(name: String, value: String) {
            body.append(Data("--\(boundary)\(crlf)".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\(crlf)\(crlf)".utf8))
            body.append(Data(value.utf8))
            body.append(Data(crlf.utf8))
        }
        if let reread { field(name: "reread", value: reread ? "1" : "0") }
        // UTF-8 as typed: a brand is as often "Löwe" or "李宁" as "Levi's".
        // A line break would end the part early, so it is folded to a space;
        // the server collapses whitespace anyway.
        if let identity {
            field(name: "identity", value: identity.components(separatedBy: .newlines)
                .joined(separator: " "))
        }
        // The scan a free first-week fix is of (1.13). Absent from every
        // other request, which stays byte-identical to 1.12.1's.
        if let fixOf { field(name: "fix_of", value: fixOf) }
        body.append(Data("--\(boundary)--\(crlf)".utf8))
        return body
    }
}

/// Decodes FastAPI's `detail` field, which is *not* always a string.
///
/// Request-validation failures (422) return `detail` as an array of objects.
/// Decoding straight into `[String: String]` therefore fails on exactly the
/// responses that carry the most diagnostic value, and the user saw the
/// "Unknown error" fallback instead.
enum APIErrorDetail {
    static func parse(_ data: Data) -> String {
        guard !data.isEmpty,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let detail = root["detail"]
        else { return fallback }

        if let text = detail as? String, !text.isEmpty { return text }

        // 422 shape: [{"loc": [...], "msg": "...", "type": "..."}]
        if let items = detail as? [[String: Any]] {
            let messages = items.compactMap { $0["msg"] as? String }
            if !messages.isEmpty { return messages.joined(separator: " ") }
        }
        return fallback
    }

    private static let fallback = "Something went wrong. Please try again."

    /// The body's `code`: a stable token the server sends beside `detail`
    /// (`backend/core/apierrors.py`), which `AppError.from` routes and translates
    /// on. Nil when there is none — a server from before the codes, a body
    /// that is not JSON — and the caller falls back to `detail`.
    static func code(_ data: Data) -> String? {
        guard !data.isEmpty,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let code = root["code"] as? String, !code.isEmpty
        else { return nil }
        return code
    }
}

/// `/barcode`'s answer. `kind` is "book" or "product"; `description` fits
/// `maxDescriptionLength` and goes into the Type it instead field as it is.
struct BarcodeMatch: Decodable, Equatable {
    let code: String
    let kind: String
    let title: String
    let description: String
}

enum ScanAPIError: LocalizedError {
    /// Status, `detail`, and the body's `code` when it had one. Defaulted, so
    /// a `serverError(402, "…")` built by hand is one from a server that sent
    /// no code, which is what every test written before the codes meant.
    case serverError(Int, String, code: String? = nil)
    /// A 429, kept apart from `serverError` because it is the one response
    /// that carries a number in a *header* rather than in `detail`.
    ///
    /// The backend computes the real remaining wait on its sliding window and
    /// sends it as `Retry-After` on every 429 — and the client threw the whole
    /// response away and showed a fixed "Try again in an hour", which is wrong
    /// by up to an hour in the user's disfavour. `sendRetryingAuth` has been
    /// handing the `HTTPURLResponse` to all three call sites all along; the
    /// value was simply never read, because `serverError(Int, String)` had
    /// nowhere to put it.
    case rateLimited(detail: String, retryAfter: TimeInterval?)
    case imageEncodingFailed

    /// `Retry-After` in seconds, or nil when absent or not a plain number.
    ///
    /// Only the delta-seconds form is read. RFC 9110 also permits an
    /// HTTP-date, but this API only ever sends seconds
    /// (`headers={"Retry-After": str(exc.retry_after)}`), and guessing at a
    /// date whose clock we do not share would be worse than saying "unknown".
    static func retryAfter(from response: HTTPURLResponse) -> TimeInterval? {
        guard let raw = response.value(forHTTPHeaderField: "Retry-After")?
            .trimmingCharacters(in: .whitespaces),
              let seconds = Double(raw), seconds.isFinite else { return nil }
        return seconds
    }

    /// `X-Quota-Resets-At` as an instant, or nil when absent or not a plain
    /// number. `auth.reserve_quota` sends it on every quota 402, as Unix
    /// seconds — `contract/errors/scan-402-quota.json` pins the shape — and
    /// since 1.13 on every free scan and mint that sent `X-Time-Zone`.
    static func quotaResetsAt(from response: HTTPURLResponse) -> Date? {
        guard let raw = response.value(forHTTPHeaderField: "X-Quota-Resets-At")?
            .trimmingCharacters(in: .whitespaces),
              let seconds = Double(raw), seconds.isFinite, seconds > 0 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    /// The error for a non-2xx response, reading whatever that status carries.
    ///
    /// A quota 402's reset time is kept here rather than carried on the error:
    /// every request that can be refused for quota comes through this one
    /// function, and the spent state reads the time long after the error that
    /// brought it has been handled. See `FreeScanCounter.nextReset`.
    static func from(_ response: HTTPURLResponse, data: Data) -> ScanAPIError {
        if response.statusCode == 402, let resetsAt = quotaResetsAt(from: response) {
            FreeScanCounter.serverResetsAt = resetsAt
        }
        let detail = APIErrorDetail.parse(data)
        guard response.statusCode == 429 else {
            return .serverError(response.statusCode, detail, code: APIErrorDetail.code(data))
        }
        return .rateLimited(detail: detail, retryAfter: retryAfter(from: response))
    }

    var errorDescription: String? {
        switch self {
        case .serverError(_, let detail, _):
            // The status code is diagnostic noise to a user standing in a shop —
            // `detail` already carries a user-safe message from the backend.
            return detail
        case .rateLimited(let detail, _):
            return detail
        case .imageEncodingFailed:
            return "That photo couldn't be prepared for analysis. Please try taking it again."
        }
    }

    /// The body's `code` (`core/apierrors.py`), when the server sent one.
    var apiCode: String? {
        if case .serverError(_, _, let code) = self { return code }
        return nil
    }

    /// Status code, retained for analytics and paywall routing.
    var statusCode: Int? {
        switch self {
        case .serverError(let status, _, _): return status
        case .rateLimited:              return 429
        case .imageEncodingFailed:      return nil
        }
    }
}

// MARK: - Upload progress (1.11)

/// Told how much of a photo scan's request has gone, 0 to 1. Set with
/// `ScanUploadProgress.$report.withValue` around the one scan whose screen
/// shows it, so Haul's two uploads at a time and every re-read report
/// nothing and need no parameter. A task-local, so it follows the call
/// through `confirmingSubscription` without changing its signature.
enum ScanUploadProgress {
    @TaskLocal static var report: (@Sendable (Double) -> Void)?
}

/// A free user's first-week fixes (1.13), for the scans made in its scope.
/// Task-locals for the reason `ScanUploadProgress` is one: the scan closures
/// the view models hold, and the tests replace, keep their signatures.
enum FreeFixRequest {
    /// Ask for a reference to this scan's free fix (`X-Fix-Offer`). Set by
    /// `ScanViewModel` for a free user's photo scan in the first week.
    @TaskLocal static var offer = false
    /// The reference of the scan this re-read is the free fix of (`fix_of`).
    /// Set by `ResultViewModel` only for a fix shown as free.
    @TaskLocal static var fixOf: String?
}

/// Reports a request body's progress as a fraction, for the analysing
/// overlay. Implements only `didSendBodyData`: a task delegate that answered
/// authentication challenges would take server trust away from the session's
/// `CertificatePinningDelegate`.
final class UploadProgressDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    private let report: @Sendable (Double) -> Void

    init(_ report: @escaping @Sendable (Double) -> Void) {
        self.report = report
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        report(Self.fraction(sent: totalBytesSent, expected: totalBytesExpectedToSend))
    }

    /// 0 to 1, and 0 when the total is unknown, which URLSession reports as
    /// a non-positive expected size.
    static func fraction(sent: Int64, expected: Int64) -> Double {
        guard expected > 0 else { return 0 }
        return min(1, max(0, Double(sent) / Double(expected)))
    }
}

extension URLRequest {
    /// Names the phone's time zone to the server, so the free allowance is
    /// counted on the user's own day rather than UTC's (`quota.py`, "Local
    /// days"). Only on requests that read or reserve the allowance: the two
    /// scan routes here and the two mints in `AttestationService`.
    ///
    /// The server answers with the zone it actually counted in, which is not
    /// always this one (`FreeScanCounter.noteQuotaResponse`).
    ///
    /// `X-Last-Scan` goes with it: when the server moves this install to a
    /// new zone it holds only the new zone's day that scan fell in, rather
    /// than every day the old one overlaps — which east of UTC would cost
    /// the day after a scan (`quota._carry`). `ScanStreak.lastScan`, the
    /// same instant the reminder dates the allowance by.
    mutating func setQuotaTimeZone(_ zone: TimeZone = .current,
                                   lastScan: Date? = ScanStreak.lastScan) {
        setValue(zone.identifier, forHTTPHeaderField: "X-Time-Zone")
        if let lastScan {
            setValue(String(Int(lastScan.timeIntervalSince1970)), forHTTPHeaderField: "X-Last-Scan")
        }
    }
}
