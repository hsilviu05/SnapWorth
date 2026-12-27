import SwiftUI

// The flip ledger half of the result sheet, out of `ResultView` (#229, stage
// 4). The sheet keeps the text fields' state (it parses them into the result
// in `.onChange`) and the keyboard focus; these cards take bindings to both
// and read nothing else of the sheet's.

/// What the user paid, which the share card prints, and in dollars turns
/// into a find multiple.
struct PaidPriceCard: View {
    @Binding var text: String
    let focus: FocusState<ResultView.Field?>.Binding
    /// The flip's currency (`SaleCurrency.of`, #224): the symbol beside the
    /// field and the currency VoiceOver reads the amount in.
    var currencyCode: String = "USD"

    /// What the caption under the field promises. The share card prints
    /// "Paid X →" in any currency, but a find multiple only between two
    /// dollar figures (`ShareCardView.findBadge`), so every user outside
    /// dollars was promised a multiple that could not appear.
    static func caption(for currencyCode: String) -> String {
        currencyCode == "USD"
            ? String(localized: "Adds your find multiple to the share card")
            : String(localized: "Adds what you paid to the share card")
    }

    /// One row in the Track section since 1.12, where it was a card of its
    /// own. The question stays the field's label for VoiceOver.
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("What did you pay?")
                    .font(.dmSans(14, weight: .medium))
                    .foregroundStyle(Color.snapWarmGray)
                    .accessibilityHidden(true)
                Spacer(minLength: 8)
                Text(SaleCurrency.symbol(currencyCode))
                    .font(.dmSans(15, weight: .medium))
                    .foregroundStyle(Color.snapWarmGray)
                    .accessibilityHidden(true)
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(minWidth: 72, maxWidth: 120)
                    .font(.dmSans(15, weight: .semibold))
                    .foregroundStyle(Color.snapEspresso)
                    .focused(focus, equals: .paid)
                    .accessibilityLabel("What did you pay?")
                    .accessibilityValue(LedgerAmountSpeech.value(text, code: currencyCode))
                    .accessibilityHint(Text(Self.caption(for: currencyCode)))
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.snapBackground,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            // Only until there is an amount: then it has done its job.
            if text.isEmpty {
                Text(Self.caption(for: currencyCode))
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    // Already spoken as the field's hint.
                    .accessibilityHidden(true)
            }
        }
    }
}

/// "Track it in My Flips" (1.12), the lower half of the Next step card:
/// scanned → owned → listed → sold, and what was paid. It was two cards,
/// "What did you pay?" and "Flip status", and the second grew by the whole
/// sold form (currency, four amounts, a date, the profit and the sharing
/// ask) on every result marked sold. That form is a sheet now
/// (`SaleDetailsSheet`), opened by choosing Sold and from the sale's summary
/// row; its fields and rules are unchanged.
struct FlipTrackSection: View {
    let result: ScanResult
    @Binding var paidPriceText: String
    @Binding var soldPriceText: String
    @Binding var feesText: String
    @Binding var shippingText: String
    let focus: FocusState<ResultView.Field?>.Binding
    /// The sale's sheet is up. The result sheet holds it, because a sheet
    /// over the result holds back the rating request
    /// (`ResultView.isCoveredByAnotherScreen`).
    @Binding var showsSaleDetails: Bool
    /// Everything that has to follow a change to the ledger figures — the
    /// sheet's `ledgerDidChange`, which refreshes the widget.
    let onLedgerChange: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Track it in My Flips")
                .snapSectionHeader()
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 8) {
                ForEach(FlipStatus.allCases) { status in
                    statusChip(status)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Flip status")
            .accessibilityValue(result.status.label)

            PaidPriceCard(text: $paidPriceText, focus: focus,
                          currencyCode: SaleCurrency.of(result))

            if result.status == .sold {
                saleSummaryRow
            }
        }
        .sheet(isPresented: $showsSaleDetails) {
            SaleDetailsSheet(result: result, soldPriceText: $soldPriceText,
                             feesText: $feesText, shippingText: $shippingText,
                             onLedgerChange: onLedgerChange,
                             onDone: { showsSaleDetails = false })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    /// The typed sold price in its currency, or nil while there is none.
    private var soldAmount: String? {
        guard let amount = MoneyInput.parse(soldPriceText), amount.isFinite else { return nil }
        return SaleCurrency.format(Decimal(amount), code: SaleCurrency.of(result))
    }

    /// The sale at a glance, and the way back into its sheet.
    private var saleSummaryRow: some View {
        Button {
            showsSaleDetails = true
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sold for")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                    Text(verbatim: soldAmount ?? "—")
                        .font(.dmSans(15, weight: .semibold))
                        .foregroundStyle(Color.snapEspresso)
                }
                Spacer(minLength: 8)
                if let profit = result.realizedProfit {
                    Text(SaleCurrency.signed(profit, code: SaleCurrency.of(result)))
                        .font(.dmSans(15, weight: .bold))
                        .foregroundStyle(profit < 0 ? Color.snapTerracottaText : Color.snapSageText)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.snapWarmGray)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(Color.snapBackground,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sold for")
        .accessibilityValue(LedgerAmountSpeech.value(soldPriceText, code: SaleCurrency.of(result)))
        .accessibilityHint(Text("Sale details"))
        .accessibilityAddTraits(.isButton)
    }

    private func statusChip(_ status: FlipStatus) -> some View {
        let selected = result.status == status
        return Button {
            setStatus(status)
            // The sold figures are asked for in their own sheet, every time
            // Sold is chosen, including again on a find already sold.
            if status == .sold { showsSaleDetails = true }
            // `String(localized:)`: `argument` is `Any?`, so a bare literal
            // here is announced verbatim — "Status" in English inside every
            // translated label.
            UIAccessibility.post(notification: .announcement,
                                 argument: String(localized: "Status \(status.label)"))
        } label: {
            Text(status.label)
                .font(.dmSans(13, weight: .semibold))
                .foregroundStyle(selected ? Color.snapOnAccent : Color.snapWarmGray)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(selected ? Color.snapTerracottaFill : Color.clear)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(
                    selected ? Color.snapTerracotta : Color.snapBorder,
                    lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .snapHitTarget()
        .accessibilityLabel(status.label)
        .accessibilityHint(String(localized: "Marks this find as \(status.label.lowercased())"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func setStatus(_ status: FlipStatus) {
        Haptics.selection()
        let previous = result.status
        result.status = status

        switch status {
        case .sold:
            if result.soldDate == nil { result.soldDate = Date() }
            // The Currency menu appears now, showing the default; store it.
            SaleCurrency.pin(result)
            if previous != .sold { Analytics.shared.track(.ledgerItemMarkedSold) }
            // No longer needs a "did it sell?" nudge.
            let id = result.id
            Task { await NotificationManager.shared.cancelLedgerFollowUp(itemID: id) }
        case .listed:
            if previous != .listed { Analytics.shared.track(.ledgerItemMarkedListed) }
            // Coming back to Listed restarts the clock. Keeping the original
            // date puts the fire date 14 days after the *first* listing —
            // already in the past for anything listed over two weeks ago — and
            // a past-dated request is dropped silently, so a relisted item
            // never got the "did it sell?" nudge that is the whole point of
            // the status. Re-tapping Listed while already Listed is left
            // alone; only a real re-entry reseeds the date.
            if previous != .listed || result.listedDate == nil { result.listedDate = Date() }
            let (id, name, listed) = (result.id, result.itemName, result.listedDate ?? Date())
            Task { await NotificationManager.shared.scheduleLedgerFollowUp(itemID: id, itemName: name, from: listed) }
        default:
            // Moved back to scanned/owned — drop any pending follow-up.
            if previous == .listed {
                let id = result.id
                Task { await NotificationManager.shared.cancelLedgerFollowUp(itemID: id) }
            }
        }

        // Outside the switch: every branch moved `status`, and two of them also
        // moved `soldDate`, which is the other half of the widget's month
        // filter.
        onLedgerChange()
    }
}

/// The sold flip's figures (1.12: a sheet, where they grew the Track card
/// by some 450pt): the currency, what it sold for, the fees and shipping,
/// the date, the profit, and the one-time ask to share the sale. Every field
/// writes through the result sheet's bindings, which parse them into the
/// find (`ResultView.withLedgerSync`), exactly as when they sat in the card.
struct SaleDetailsSheet: View {
    let result: ScanResult
    @Binding var soldPriceText: String
    @Binding var feesText: String
    @Binding var shippingText: String
    let onLedgerChange: () -> Void
    let onDone: () -> Void

    /// Its own focus: a sheet is a presentation of its own, and the result
    /// sheet's keyboard toolbar does not reach into it.
    @FocusState private var focused: ResultView.Field?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    soldFields
                    Divider()
                    profitRow
                    SaleSharingConsentCard(result: result)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .snapCard()
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.snapBackground)
            .navigationTitle("Sold")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                        .foregroundStyle(Color.snapTerracottaText)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = nil }
                        .font(.dmSans(15, weight: .semibold))
                        .foregroundStyle(Color.snapTerracottaText)
                }
            }
        }
    }

    @ViewBuilder
    private var soldFields: some View {
        currencyMenu
        moneyRow(title: "Sold for", text: $soldPriceText, field: .sold)
        moneyRow(title: "Fees (optional)", text: $feesText, field: .fees)
        moneyRow(title: "Shipping (optional)", text: $shippingText, field: .shipping)
        DatePicker("Sold date", selection: soldDateBinding, in: ...Date(), displayedComponents: .date)
            .font(.dmSans(14, weight: .medium))
            .foregroundStyle(Color.snapEspresso)
            .tint(Color.snapTerracotta)
    }

    private func moneyRow(title: LocalizedStringKey, text: Binding<String>, field: ResultView.Field) -> some View {
        HStack {
            Text(title)
                .font(.dmSans(14, weight: .medium))
                .foregroundStyle(Color.snapWarmGray)
                // The label is carried by the field below; reading it twice is
                // noise for VoiceOver.
                .accessibilityHidden(true)
            Spacer()
            Text(SaleCurrency.symbol(SaleCurrency.of(result)))
                .foregroundStyle(Color.snapWarmGray)
                .accessibilityHidden(true)
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(minWidth: 90)
                .focused($focused, equals: field)
                .font(.dmSans(15, weight: .semibold))
                .foregroundStyle(Color.snapEspresso)
                .accessibilityLabel(title)
                .accessibilityValue(LedgerAmountSpeech.value(text.wrappedValue,
                                                             code: SaleCurrency.of(result)))
                .modifier(DollarAmountHint(code: SaleCurrency.of(result)))
        }
    }

    private var profitRow: some View {
        HStack {
            Text("Profit")
                .font(.dmSans(15, weight: .semibold))
                .foregroundStyle(Color.snapEspresso)
            Spacer()
            if let profit = result.realizedProfit {
                // Sign and an explicit arrow carry the outcome, so profit/loss
                // is distinguishable without relying on green vs terracotta.
                Label {
                    Text(signedProfit(profit))
                        .contentTransition(.numericText(value: NSDecimalNumber(decimal: profit).doubleValue))
                } icon: {
                    Image(systemName: profit < 0 ? "arrow.down.right" : "arrow.up.right")
                        .snapSymbol(13, weight: .bold)
                        .contentTransition(.symbolEffect(.replace))
                }
                .labelStyle(.titleAndIcon)
                .font(.dmSans(17, weight: .bold))
                .foregroundStyle(profit < 0 ? Color.snapTerracottaText : Color.snapSageText)
            } else {
                // Sold but no cost basis → profit unknown; never guessed.
                Text("—")
                    .font(.dmSans(17, weight: .bold))
                    .foregroundStyle(Color.snapWarmGray)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Profit")
        .accessibilityValue(profitAccessibilityValue)
    }

    private var profitAccessibilityValue: String {
        guard let profit = result.realizedProfit else {
            // Whichever price is missing, the sold price first (the field
            // just above); this asked for the paid price in every case.
            return result.soldPrice == nil
                ? String(localized: "Unknown — add what it sold for to calculate it")
                : String(localized: "Unknown — add what you paid to calculate it")
        }
        let amount = signedProfit(profit)
        return profit < 0
            ? String(localized: "Loss of \(amount)")
            : String(localized: "Profit of \(amount)")
    }

    private var soldDateBinding: Binding<Date> {
        Binding(
            get: { result.soldDate ?? Date() },
            // Half of the widget's month filter, as in `setStatus`. The
            // refresh is debounced, so scrolling the wheel is one write.
            set: {
                result.soldDate = $0
                onLedgerChange()
            }
        )
    }

    /// Which currency this flip's amounts are in (#224). Defaults to the
    /// phone's region, or to dollars on a flip saved with amounts before
    /// currencies existed (`SaleCurrency.of`), and is stored once an amount
    /// or the sale is (`SaleCurrency.pin`); a sale shared from here keeps it.
    private var currencyMenu: some View {
        HStack {
            Text("Currency")
                .font(.dmSans(14, weight: .medium))
                .foregroundStyle(Color.snapWarmGray)
            Spacer()
            Menu {
                ForEach(SaleCurrency.all, id: \.self) { code in
                    Button(code) { result.saleCurrency = code }
                }
            } label: {
                Text(SaleCurrency.of(result))
                    .font(.dmSans(15, weight: .semibold))
                    .foregroundStyle(Color.snapTerracottaText)
                    .frame(minHeight: 44)
            }
            .accessibilityLabel("Currency")
            .accessibilityValue(SaleCurrency.of(result))
        }
    }

    /// The same printer My Flips uses for this flip, so the sheet and the
    /// list cannot spell one profit two ways.
    private func signedProfit(_ d: Decimal) -> String {
        SaleCurrency.signed(d, code: SaleCurrency.of(result))
    }
}

/// What VoiceOver hears for a typed amount: the amount in its currency, "80
/// lei" or "$80". These fields said "80 dollars" whatever the flip's currency
/// (AUDIT-2026-10-07, M1); text that does not parse is read as typed.
enum LedgerAmountSpeech {
    static func value(_ text: String, code: String) -> String {
        guard !text.isEmpty else { return String(localized: "Not set") }
        guard let amount = MoneyInput.parse(text), amount.isFinite else { return text }
        return SaleCurrency.format(Decimal(amount), code: code)
    }
}

/// "Enter an amount in dollars", only where the amount is in dollars. There
/// is no hint for another currency rather than a wrong one: the label says
/// which field it is and the value says the currency.
private struct DollarAmountHint: ViewModifier {
    let code: String

    func body(content: Content) -> some View {
        if code == "USD" {
            content.accessibilityHint("Enter an amount in dollars")
        } else {
            content
        }
    }
}

/// The one-time ask (#224): shown under a sold flip's profit the first time a
/// sold price is saved, while sharing is off and has never been asked about.
/// "Allow" turns sharing on, and the sale is sent when the sheet closes;
/// "Not now" is final — it is never asked again, and Settings is the way in.
struct SaleSharingConsentCard: View {
    let result: ScanResult
    @AppStorage(SaleSharing.enabledKey) private var enabled = false
    @AppStorage(SaleSharing.askedKey) private var asked = false

    var body: some View {
        if !enabled, !asked, (result.soldPrice ?? 0) > 0 {
            VStack(alignment: .leading, spacing: 10) {
                Text("Help improve estimates?")
                    .font(.dmSans(15, weight: .semibold))
                    .foregroundStyle(Color.snapEspresso)
                Text(SaleSharingCopy.explanation)
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button("Not now") { asked = true }
                        .font(.dmSans(14, weight: .semibold))
                        .foregroundStyle(Color.snapWarmGray)
                        .frame(maxWidth: .infinity, minHeight: 44)
                    Button("Allow") {
                        asked = true
                        enabled = true
                    }
                    .font(.dmSans(14, weight: .semibold))
                    .foregroundStyle(Color.snapOnAccent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.snapTerracottaFill)
                    .clipShape(Capsule())
                }
            }
            .padding(14)
            .background(Color.snapBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityElement(children: .contain)
        }
    }
}

/// The words around sharing, in one place, so the card and Settings say
/// the same thing and a test can read them.
enum SaleSharingCopy {
    static var explanation: String {
        String(localized: "When you mark a find sold, SnapWorth can send its sale price, its currency and the estimate you saw, to measure how close estimates are. Never the photo, the item's name, your notes or what you paid. Off unless you allow it, and you can delete what you've shared in Settings.")
    }
}

