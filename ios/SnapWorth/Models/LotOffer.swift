import Foundation

/// "Offer for the lot" (1.11): the most to pay for a box, a bin or a table of
/// items at once, from a Haul's valued finds.
///
/// Thrift Flip's pay-up-to rule (`FlipMath.maxPurchasePrice`) applied to the
/// whole lot: each item is sold on its own, so each pays its own marketplace
/// fee and its own shipping, and the target profit is for the lot. Arithmetic
/// on scans already made; nothing is sent.
///
/// An item whose estimate came back Low confidence counts at the low end of
/// its range, not its likely price, and is marked. One overconfident number
/// in a lot of ten moves the offer for all ten, so the doubtful ones are the
/// ones held down.
struct LotOffer: Equatable {
    struct Line: Identifiable, Equatable {
        let id: UUID
        let name: String
        /// The price this item is counted at.
        let resale: Decimal
        /// What it leaves after its marketplace fee and its shipping, to the
        /// cent, rounded down. Can be negative: a $3 item that costs $5 to
        /// ship is a loss whatever the lot cost.
        let net: Decimal
        /// Counted at its low estimate, because its confidence was Low.
        let countedAtLow: Bool
    }

    /// Every valued item, included or not, in the order given.
    let lines: [Line]
    /// The ids of `lines` left out of the offer.
    let excluded: Set<UUID>
    let targetProfit: Decimal

    var included: [Line] { lines.filter { !excluded.contains($0.id) } }
    var includedCount: Int { included.count }
    var totalResale: Decimal { included.reduce(0) { $0 + $1.resale } }
    var totalNet: Decimal { included.reduce(0) { $0 + $1.net } }

    /// The most to pay for the included items and still clear
    /// `targetProfit`. Negative when no price does, which the screen says in
    /// words; nil with nothing included.
    var maxOffer: Decimal? {
        guard !included.isEmpty else { return nil }
        return totalNet - max(0, targetProfit)
    }

    /// Builds the offer. `fee` is the chosen marketplace's; nil prices with
    /// no fee, as Thrift Flip does for a marketplace without a fee table.
    static func make(results: [ScanResult], excluded: Set<UUID> = [],
                     fee: MarketplaceFee?, shippingPerItem: Decimal,
                     targetProfit: Decimal) -> LotOffer {
        let lines = results.map { result -> Line in
            let low = countsAtLow(result)
            let range = result.currentPriceRange
            let resale = cents(low ? range.low : range.likely)
            let net = FlipMath.maxPurchasePrice(resalePrice: resale,
                                                shippingCost: shippingPerItem,
                                                targetProfit: 0, fee: fee)
                // No resale price at all: the item adds nothing, and its
                // shipping is not spent because it is not listed.
                ?? 0
            return Line(id: result.id, name: result.itemName, resale: resale,
                        net: net, countedAtLow: low)
        }
        let known = Set(lines.map(\.id))
        return LotOffer(lines: lines, excluded: excluded.intersection(known),
                        targetProfit: max(0, targetProfit))
    }

    /// The confidence band the scan came back with, as `TagTipsCard` reads it.
    static func countsAtLow(_ result: ScanResult) -> Bool {
        result.confidence.trimmingCharacters(in: .whitespaces).lowercased() == "low"
    }

    private static func cents(_ value: Decimal) -> Decimal {
        var exact = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 2, .plain)
        return rounded
    }
}
