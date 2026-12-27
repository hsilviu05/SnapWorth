import Foundation

// ── Marketplace ───────────────────────────────────────────────────────────────

/// Marketplaces Snap → Sell can tailor a listing for.
/// Declaration order is chip order in the pickers: US platforms lead, because
/// that is where most users are (#54). OLX and Vinted stay for the European
/// third of the user base. Xianyu is last and is the reason the Chinese
/// localization could ship at all — China was 12% of installs with nowhere in
/// this list to sell. The five after Kleinanzeigen are each one country's
/// default secondhand site: France (the largest download country, which had
/// only Vinted here, a clothes site), Spain, Italy, the Netherlands and
/// Japan. `ordered(locale:)` moves the region's own one to the front.
///
/// `mercariJP` is a separate company's separate site from `mercari`, with its
/// own fees, voice and language, so it is its own case rather than a region
/// of the US one.
enum Marketplace: String, CaseIterable, Identifiable {
    case ebay
    case poshmark
    case mercari
    case depop
    case facebook
    case vinted
    case olx
    case xianyu
    case kleinanzeigen
    case leboncoin
    case wallapop
    case subito
    case marktplaats
    case mercariJP = "mercari_jp"

    var id: String { rawValue }

    /// Value the backend expects.
    var apiValue: String { rawValue }

    var displayName: String {
        switch self {
        case .ebay:     return "eBay"
        case .poshmark: return "Poshmark"
        case .mercari:  return "Mercari"
        case .depop:    return "Depop"
        case .vinted:   return "Vinted"
        case .facebook: return "Facebook"
        case .olx:      return "OLX"
        case .xianyu:   return "闲鱼"
        case .kleinanzeigen: return "Kleinanzeigen"
        case .leboncoin:     return "leboncoin"
        case .wallapop:      return "Wallapop"
        case .subito:        return "Subito"
        case .marktplaats:   return "Marktplaats"
        // In katakana, as Xianyu is in hanzi: it is how the app is named on a
        // Japanese phone, and it keeps the two Mercari chips apart.
        case .mercariJP:     return "メルカリ"
        }
    }

    /// SF Symbol stand-in — the marketplaces ship no bundled brand assets.
    var iconName: String {
        switch self {
        case .ebay:     return "tag.fill"
        case .poshmark: return "hanger"
        case .mercari:  return "shippingbox.fill"
        case .depop:    return "sparkles"
        case .vinted:   return "tshirt.fill"
        case .facebook: return "person.2.fill"
        case .olx:      return "cart.fill"
        case .xianyu:   return "fish.fill"
        case .kleinanzeigen: return "newspaper.fill"
        case .leboncoin:     return "house.fill"
        case .wallapop:      return "mappin.and.ellipse"
        case .subito:        return "bolt.fill"
        case .marktplaats:   return "storefront.fill"
        case .mercariJP:     return "shippingbox.circle.fill"
        }
    }

    /// A documented public URL scheme that brings the marketplace's app to the
    /// foreground when installed. Defined only where a real scheme exists; the
    /// others fall back to `webSellURL` (which still opens the app via universal
    /// links when installed). We never fabricate a scheme.
    var appURLScheme: URL? {
        switch self {
        case .ebay:         return URL(string: "ebay://")
        case .facebook:     return URL(string: "fb://")
        // Poshmark, Mercari and Depop publish no URL scheme; universal links
        // via `webSellURL` open their apps when installed.
        // Xianyu publishes no scheme this file can cite, and it does not
        // guess at one.
        // Nor do the five European and Japanese additions.
        case .poshmark, .mercari, .depop, .vinted, .olx, .xianyu, .kleinanzeigen,
             .leboncoin, .wallapop, .subito, .marktplaats, .mercariJP:
            return nil
        }
    }

    /// Public "create a listing" page. Opens the native app via universal links
    /// when installed, otherwise the website.
    ///
    /// IMPORTANT: no marketplace exposes a public deep link that pre-fills the
    /// compose form, so this only lands the user on the new-listing screen where
    /// they paste the copied text. Snap → Sell cannot and does not auto-post.
    var webSellURL: URL {
        switch self {
        case .ebay:     return URL(string: "https://www.ebay.com/sl/sell")!
        case .poshmark: return URL(string: "https://poshmark.com/create-listing")!
        case .mercari:  return URL(string: "https://www.mercari.com/sell/")!
        case .depop:    return URL(string: "https://www.depop.com/products/create/")!
        case .vinted:   return URL(string: "https://www.vinted.com/items/new")!
        case .facebook: return URL(string: "https://www.facebook.com/marketplace/create/item")!
        case .olx:      return URL(string: "https://www.olx.com/")!
        // Xianyu's web front is Goofish. Like OLX above this is the site's
        // own entry point rather than a compose URL — no marketplace here
        // exposes one.
        case .xianyu:   return URL(string: "https://www.goofish.com/")!
        case .kleinanzeigen:
            return URL(string: "https://www.kleinanzeigen.de/")!
        // Each site's own front page, for the reason given for OLX above.
        case .leboncoin:   return URL(string: "https://www.leboncoin.fr/")!
        case .wallapop:    return URL(string: "https://es.wallapop.com/")!
        case .subito:      return URL(string: "https://www.subito.it/")!
        case .marktplaats: return URL(string: "https://www.marktplaats.nl/")!
        case .mercariJP:   return URL(string: "https://jp.mercari.com/")!
        }
    }

    /// Where someone in the phone's region most likely sells: the marketplace
    /// a picker starts on before the user has chosen one. eBay, which every
    /// picker started on, is the answer for the US and anywhere not listed.
    ///
    /// Only regions where one marketplace here is plainly the default for a
    /// private seller. Austria, Switzerland and the UK are left on eBay rather
    /// than guessed: their usual answers (willhaben, Ricardo) are not in
    /// this list, and the UK splits between eBay and Vinted.
    ///
    /// France, Spain, Italy and the Netherlands start on their own general
    /// classifieds site rather than Vinted: SnapWorth values everything
    /// secondhand, not only clothes, and leboncoin, Wallapop, Subito and
    /// Marktplaats are where a private seller there lists a lamp or a
    /// console. Belgium stays on Vinted — its Marktplaats is 2dehands, which
    /// is not in this list.
    static func regionDefault(locale: Locale = .current) -> Marketplace {
        switch locale.region?.identifier {
        case "DE":
            return .kleinanzeigen
        case "FR":
            return .leboncoin
        case "ES":
            return .wallapop
        case "IT":
            return .subito
        case "NL":
            return .marktplaats
        case "JP":
            return .mercariJP
        case "RO", "PL", "PT", "BG", "UA", "KZ":
            return .olx
        case "BE", "LU", "LT", "LV", "CZ", "SK", "HU",
             "HR", "SI", "SE", "DK", "FI", "IE", "GR":
            return .vinted
        case "CN":
            return .xianyu
        default:
            return .ebay
        }
    }

    /// Chip and menu order for the phone's region: `regionDefault` first, then
    /// the rest in declaration order. Fourteen chips scroll, and a picker that
    /// starts selected on leboncoin should not start with it ten chips off
    /// screen. Unchanged from `allCases` wherever the default is eBay.
    static func ordered(locale: Locale = .current) -> [Marketplace] {
        let first = regionDefault(locale: locale)
        return [first] + allCases.filter { $0 != first }
    }
}

// ── Sold listings search ──────────────────────────────────────────────────────

/// eBay's own search, filtered to completed sales, for the item a result
/// names: a way to check the estimate against real sold prices without
/// SnapWorth showing or storing any eBay data. Nothing is fetched; the user
/// reads eBay's page in eBay's app or site. eBay has not granted SnapWorth
/// sold data (`docs/COMPS-ARCHITECTURE.md`), and a link is not that.
///
/// Always ebay.com: the estimate is in US prices ("converted from US
/// prices"), so the US sales are the ones it can be checked against.
enum SoldListingsSearch {
    /// Long enough for brand and model, short enough that eBay does not
    /// search on a sentence and find nothing.
    static let maxQueryLength = 80

    /// What the model writes when it cannot read a brand — the server's own
    /// `UNKNOWN_BRANDS` (backend/scan/confidence.py). Not words to search for.
    static let unknownBrands: Set<String> = ["", "unknown", "unbranded", "generic", "n/a", "none", "null"]

    /// "Levi's 501 jeans" — the brand once, before the item name, unless the
    /// name already carries it. Whitespace is collapsed; nil when there is
    /// nothing to search for.
    static func query(itemName: String, brand: String) -> String? {
        func collapse(_ text: String) -> String {
            text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let name = collapse(itemName)
        let brand = collapse(brand)
        let unknownBrand = unknownBrands.contains(brand.lowercased())
        let needsBrand = !unknownBrand && name.range(of: brand, options: .caseInsensitive) == nil
        let joined = needsBrand ? "\(brand) \(name)" : name
        let query = String(joined.prefix(maxQueryLength)).trimmingCharacters(in: .whitespaces)
        return query.isEmpty ? nil : query
    }

    static func url(itemName: String, brand: String) -> URL? {
        guard let query = query(itemName: itemName, brand: brand) else { return nil }
        var components = URLComponents(string: "https://www.ebay.com/sch/i.html")
        components?.queryItems = [
            URLQueryItem(name: "_nkw", value: query),
            URLQueryItem(name: "LH_Sold", value: "1"),
            URLQueryItem(name: "LH_Complete", value: "1"),
        ]
        // `URLQueryItem` leaves "+" as it is, and a query string reads it as
        // a space, so "C++" or "Levi's 501+" lost its plus on eBay.
        let encoded = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components?.percentEncodedQuery = encoded
        return components?.url
    }
}

// ── Generated listing (client model) ──────────────────────────────────────────

/// A marketplace-ready listing. Every field is guaranteed non-empty and valid
/// (the backend validates + repairs, and the mock/fallback builds from the
/// valuation) so the UI never renders a blank listing.
struct GeneratedListing: Equatable {
    let title: String
    let description: String
    let listingPrice: Double
    let negotiationFloor: Double
    let category: String
    let marketplace: Marketplace

    /// Ready-to-paste plain text for the clipboard and share sheet.
    var shareText: String {
        let price = NumberFormatter.snapCurrency.string(from: NSNumber(value: listingPrice))
            ?? "$\(Int(listingPrice))"
        return """
        \(title)

        \(description)

        Price: \(price)
        """
    }
}

// ── Listing input (Sendable snapshot) ─────────────────────────────────────────

/// Everything the listing generator needs, read off the model on the MainActor.
///
/// `ListingAPIClient` is an `actor`, so anything handed to it leaves the
/// MainActor and runs on the cooperative pool. `ScanResult` is a
/// `@Model final class` and is not `Sendable`: its stored properties go
/// through `ModelContext`'s snapshot machinery, which is not thread-safe. The
/// object belongs to `sharedModelContainer.mainContext`, so reading
/// `valueLow`, `valueHigh` and `conditionRaw` on a pool thread while the main
/// thread is free to mutate the same object — tapping a condition chip, typing
/// in the Paid field — is an unsynchronised read/write on one context. Swift 5
/// language mode downgrades the `Sendable` violation to a warning, which is why
/// it compiled and shipped.
///
/// The fix is structural rather than a lock: nothing that belongs to a
/// `ModelContext` crosses the boundary at all. Reading these seven values takes
/// microseconds on the caller's side, and after that the actor holds only
/// value types.
struct ListingInput: Sendable, Equatable {
    let itemName: String
    let brand: String
    let category: String
    let condition: Condition
    let low: Decimal
    let likely: Decimal
    let high: Decimal

    /// `@MainActor`, so the compiler places the read where the model lives.
    @MainActor
    init(result: ScanResult, condition: Condition) {
        let range = result.priceRange(for: condition)
        self.itemName = result.itemName
        self.brand = result.brand
        self.category = result.category
        self.condition = condition
        self.low = range.low
        self.likely = range.likely
        self.high = range.high
    }
}

// ── API wire models ───────────────────────────────────────────────────────────

private struct ListingAPIRequest: Encodable {
    let item_name: String
    let brand: String
    let category: String
    let condition: String
    let price_low_usd: Double
    let price_likely_usd: Double
    let price_high_usd: Double
    let marketplace: String
    let currency: String
}

private struct ListingAPIResponse: Decodable {
    let title: String
    let description: String
    let listingPrice: Double
    let negotiationFloor: Double
    let category: String

    enum CodingKeys: String, CodingKey {
        case title, description, category
        case listingPrice     = "listing_price"
        case negotiationFloor = "negotiation_floor"
    }
}

// ── Client ────────────────────────────────────────────────────────────────────

/// Generates marketplace listings via the backend (LLM proxied server-side so
/// the API key never ships in the client). Mirrors `ScanAPIClient`'s shape.
actor ListingAPIClient {
    static let shared = ListingAPIClient()
    private init() {}

    /// App is USD-only today (the shared currency formatter is USD-locked).
    static let currency = "USD"

    /// Shared pinned session — see `ScanAPIClient` for why this must not be a
    /// locally-constructed URLSession.
    private let session: URLSession = .snapWorthAPI

    /// Generates a listing for `input`, tailored to `marketplace`. Throws on
    /// network/server failure so the caller can offer a retry; the backend
    /// guarantees a validated, non-blank body on success.
    ///
    /// Takes a `ListingInput` and not a `ScanResult` — see that type for why a
    /// `PersistentModel` must not reach this actor.
    func generate(_ input: ListingInput,
                  marketplace: Marketplace) async throws -> GeneratedListing {
        if Config.mockScans {
            return mockListing(input, marketplace: marketplace)
        }
        return try await liveGenerate(input, marketplace: marketplace)
    }

    // ── Live ────────────────────────────────────────────────────────────────
    private func liveGenerate(_ input: ListingInput,
                              marketplace: Marketplace) async throws -> GeneratedListing {
        let body = ListingAPIRequest(
            item_name: input.itemName,
            brand: input.brand,
            category: input.category,
            condition: input.condition.rawValue,
            price_low_usd: Self.double(input.low),
            price_likely_usd: Self.double(input.likely),
            price_high_usd: Self.double(input.high),
            marketplace: marketplace.apiValue,
            currency: Self.currency
        )

        let endpoint = Config.baseURL.appendingPathComponent("listing")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        try await request.requireBearerToken()
        request.httpBody = try JSONEncoder().encode(body)

        let (data, http) = try await request.sendRetryingAuth(on: session)
        guard (200..<300).contains(http.statusCode) else {
            throw ScanAPIError.from(http, data: data)
        }

        let decoded = try JSONDecoder().decode(ListingAPIResponse.self, from: data)
        return GeneratedListing(
            title: decoded.title,
            description: decoded.description,
            listingPrice: decoded.listingPrice,
            negotiationFloor: min(decoded.negotiationFloor, decoded.listingPrice),
            category: decoded.category,
            marketplace: marketplace
        )
    }

    // ── Mock ────────────────────────────────────────────────────────────────
    private func mockListing(_ input: ListingInput,
                             marketplace: Marketplace) -> GeneratedListing {
        let ask = (Self.double(input.likely)).rounded()
        let floor = min((Self.double(input.low)).rounded(), ask)
        let phrase = input.condition.listingPhrase

        let title: String
        let description: String
        switch marketplace {
        case .ebay:
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName) in \(phrase). Ships fast from a smoke-free home. "
                + "Please see photos for exact condition — buy with confidence."
        case .vinted:
            title = String(input.itemName.prefix(80))
            description = "Lovely \(input.itemName.lowercased()), \(phrase). Happy to share "
                + "measurements — just ask! Bundle to save. 💛"
        case .facebook:
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName), \(phrase). Local pickup preferred. Price is OBO — "
                + "message me if interested!"
        case .olx:
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName) — \(phrase). Cash on local pickup. Serious buyers only, thanks."
        case .poshmark:
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName) in \(phrase). Measurements on request — bundle for a "
                + "discount! Ships next day from a smoke-free closet."
        case .mercari:
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName), \(phrase). What you see is what you get. "
                + "Ships within 1 business day."
        case .depop:
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName.lowercased()) — \(phrase). dm for measurements, "
                + "open to offers. #vintage #thrift #secondhand"
        case .xianyu:
            // Written in Chinese, because a Xianyu listing in English is one
            // nobody on Xianyu can read. `phrase` is deliberately unused here:
            // it is English by construction — see `Condition.listingPhrase`.
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName)，\(input.condition.xianyuPhrase)。"
                + "详情看图，可小刀，有问题随时问。"
        case .kleinanzeigen:
            // German, for the same reason Xianyu is Chinese: Kleinanzeigen is
            // one country's marketplace and the ad is read by its buyers.
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName), \(input.condition.kleinanzeigenPhrase). "
                + "Abholung bevorzugt, Versand nach Absprache. "
                + "Privatverkauf, keine Rücknahme oder Garantie."
        // The five below are single-country marketplaces too, so each mock ad
        // is in its country's language, like the two above.
        case .leboncoin:
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName), \(input.condition.leboncoinPhrase). "
                + "Remise en main propre de préférence, envoi possible. "
                + "N'hésite pas à me contacter pour plus d'infos."
        case .wallapop:
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName), \(input.condition.wallapopPhrase). "
                + "Entrega en mano o envío por Wallapop. Cualquier duda, pregúntame."
        case .subito:
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName), \(input.condition.subitoPhrase). "
                + "Consegna a mano o spedizione. Per info scrivimi pure."
        case .marktplaats:
            title = String(input.itemName.prefix(80))
            description = "\(input.itemName), \(input.condition.marktplaatsPhrase). "
                + "Ophalen of verzenden in overleg. Vragen? Stuur gerust een bericht."
        case .mercariJP:
            // メルカリ's item name field takes 40 characters at most
            // (help.jp.mercari.com/guide/articles/62/), not eBay's 80.
            title = String(input.itemName.prefix(Self.mercariJPTitleMax))
            description = "\(input.itemName)です。商品の状態：\(input.condition.mercariJPPhrase)。"
                + "詳細は写真をご確認ください。ご質問はお気軽にどうぞ。"
        }

        return GeneratedListing(
            title: title, description: description,
            listingPrice: ask, negotiationFloor: floor,
            category: input.category, marketplace: marketplace
        )
    }

    /// メルカリ's limit on an item name; the backend caps its titles to the same.
    static let mercariJPTitleMax = 40

    private static func double(_ d: Decimal) -> Double {
        NSDecimalNumber(decimal: d).doubleValue
    }
}


// ═══════════════════════════════════════════════════════════════════
// MARK: - Trends (#96)
// ═══════════════════════════════════════════════════════════════════

/// One row of the weekly trend: a category or a brand, how many scans it drew,
/// and — when both weeks had enough of them — which way it moved.
struct TrendRow: Decodable, Identifiable, Equatable {
    let name: String
    let count: Int
    let changePct: Int?
    /// Pro only, and only once enough finds support it.
    let averageEstimate: Double?

    var id: String { name }

    enum CodingKeys: String, CodingKey {
        case name, count
        case changePct = "change_pct"
        case averageEstimate = "average_estimate"
    }
}

/// One of the week's highest-value scans. `name` is the brand, never the item
/// name: the server holds a find back until three different devices have
/// scanned that item, but it is still one item rather than a total, so it
/// sends only brand, category and range (`notify.trends`).
struct NotableFind: Decodable, Identifiable, Equatable {
    let name: String
    let category: String
    let low: Double
    let high: Double

    var id: String { "\(name)-\(low)-\(high)" }
}

/// What the app shows on My Finds. The category and brand rows are aggregates
/// the server floors before sending. `notableFinds` are not aggregates — each
/// is one item, floored only by how many devices scanned it — which is why
/// they arrive as brand, category and range only.
struct Trends: Decodable, Equatable {
    let days: Int
    let scans: Int
    let categories: [TrendRow]
    let brands: [TrendRow]
    let notableFinds: [NotableFind]

    /// `notableFinds` with the repeats removed, first occurrence kept.
    ///
    /// `NotableFind.id` is `name-low-high`, where `name` is the brand and the
    /// bounds are *rounded*. So one item that topped the chart on two days, or
    /// two different scans of one brand at the same rounded range, share an
    /// id, and this merges them. The server skips such repeats now
    /// (`notify.trends`), but it appended the seven day-documents' finds with
    /// no dedup before that, and an ID-keyed `ForEach` over a repeat is
    /// undefined: SwiftUI logs "the ID … occurs multiple times within the
    /// collection" and renders the row unreliably, so a Pro user sees the same
    /// find twice or one that flickers.
    ///
    /// Deduped rather than index-keyed, because "Notable finds" listing the
    /// same item twice is not a rendering artefact the user should have to
    /// interpret — the section means three different things worth seeing, and
    /// the first three *distinct* entries are what the list already meant.
    var distinctNotableFinds: [NotableFind] {
        var seen = Set<String>()
        return notableFinds.filter { seen.insert($0.id).inserted }
    }

    enum CodingKeys: String, CodingKey {
        case days, scans, categories, brands
        case notableFinds = "notable_finds"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = try c.decodeIfPresent(Int.self, forKey: .days) ?? 7
        scans = try c.decodeIfPresent(Int.self, forKey: .scans) ?? 0
        categories = try c.decodeIfPresent([TrendRow].self, forKey: .categories) ?? []
        brands = try c.decodeIfPresent([TrendRow].self, forKey: .brands) ?? []
        notableFinds = try c.decodeIfPresent([NotableFind].self, forKey: .notableFinds) ?? []
    }

    init(days: Int = 7, scans: Int = 0, categories: [TrendRow] = [],
         brands: [TrendRow] = [], notableFinds: [NotableFind] = []) {
        self.days = days
        self.scans = scans
        self.categories = categories
        self.brands = brands
        self.notableFinds = notableFinds
    }

    /// Nothing cleared the server's floor this week — show nothing rather than
    /// an empty heading.
    var isEmpty: Bool { categories.isEmpty && brands.isEmpty }
}

/// Reads `GET /trends`. Same session and same auth retry as every other call;
/// the free/Pro shape is decided by the server.
actor TrendsAPIClient {
    static let shared = TrendsAPIClient()
    private init() {}

    private let session: URLSession = .snapWorthAPI

    /// How long a fetched payload stays good.
    ///
    /// `/trends` is a 7-day rollup — it barely moves within an hour — but the
    /// My Finds tab re-fetched it on *every* appearance, and `/trends` shared
    /// the 20-requests-per-hour device rate limiter with `/scan`, with no Pro
    /// exemption. So idly switching tabs spent the user's actual scan budget on
    /// a card that hadn't changed. The server has since given `/trends` a
    /// device bucket of its own, but every fetch still spends a slot of the
    /// per-address one that scans share, so the cache stays.
    private static let ttl: TimeInterval = 30 * 60

    /// Keyed on the tier it was fetched under, because `/trends` returns a
    /// different *shape* per tier: free gets counts and direction, Pro also
    /// gets `average_estimate` per category and `notable_finds`. The backend
    /// caches per tier for exactly this reason
    /// (`f"{TRENDS_CACHE_KEY}:{tier}"`); the client did not.
    ///
    /// So a free user whose payload was cached, who then tapped that same
    /// card's "See average prices and the week's best finds", bought, and came
    /// back, got the free-shaped payload served to them as Pro for up to
    /// thirty minutes: `notableFinds` empty so the section is absent, every
    /// `averageEstimate` nil so no row shows one. They paid and the thing they
    /// paid for was missing, on the screen they bought it from.
    private var cached: (value: Trends, at: Date, isPro: Bool)?

    /// Drops the cached payload. Called on every entitlement transition, so a
    /// restore or an expiry is reflected without waiting out the TTL — the
    /// tier key below handles the common case, this handles the rest.
    func invalidate() {
        cached = nil
    }

    func fetch(isPro: Bool) async throws -> Trends {
        if Config.mockScans { return Self.mock }

        if let cached, cached.isPro == isPro,
           Date().timeIntervalSince(cached.at) < Self.ttl {
            return cached.value
        }

        var request = URLRequest(url: Config.baseURL.appendingPathComponent("trends"))
        request.httpMethod = "GET"
        try await request.requireBearerToken()

        let (data, http) = try await request.sendRetryingAuth(on: session)
        guard (200..<300).contains(http.statusCode) else {
            throw ScanAPIError.from(http, data: data)
        }
        let trends = try JSONDecoder().decode(Trends.self, from: data)
        cached = (trends, Date(), isPro)
        return trends
    }

    /// For the Simulator's mock-scans scheme.
    static let mock = Trends(
        days: 7, scans: 128,
        categories: [TrendRow(name: "clothing", count: 54, changePct: 18, averageEstimate: 46),
                     TrendRow(name: "shoes", count: 31, changePct: -7, averageEstimate: 72),
                     TrendRow(name: "home", count: 22, changePct: nil, averageEstimate: 58)],
        brands: [TrendRow(name: "Carhartt", count: 14, changePct: 40, averageEstimate: nil),
                 TrendRow(name: "Nike", count: 11, changePct: 5, averageEstimate: nil),
                 TrendRow(name: "Le Creuset", count: 7, changePct: nil, averageEstimate: nil)],
        notableFinds: [NotableFind(name: "Le Creuset", category: "home", low: 120, high: 220),
                       NotableFind(name: "The North Face", category: "clothing", low: 110, high: 200)])
}
