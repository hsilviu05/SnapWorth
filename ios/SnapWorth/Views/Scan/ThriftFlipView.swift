import SwiftUI
import SwiftData
import UIKit

/// Thrift Flip — decide instantly, while thrifting, whether an item can be
/// resold at a profit. Scan the item (reuses the valuation core), read its shelf
/// price (OCR or manual), pick where you'd sell, and get a green/red verdict.
///
/// Free in full, arithmetic included (#128). The net profit, ROI and fee
/// breakdown used to be blurred for free users, but they come from the same
/// formula as the public calculator on the marketing site, which anyone can use
/// without installing the app. A gate over something given away elsewhere
/// protects nothing. The Pro gate this feature leads to is the ledger: a saved
/// flip lands in My Flips, whose sold-flip cap (`FlipsViewModel.freeTierItems`)
/// is Pro-only.
struct ThriftFlipView: View {
    let purchaseService: any PurchaseService

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var vm = ThriftFlipViewModel()
    @State private var capture: CaptureRequest?
    @State private var showScenarioPaywall = false
    @FocusState private var focusedField: Field?

    /// The marketplace last picked here, restored over the region default.
    /// Empty until the user first picks one.
    @AppStorage("thriftFlip.marketplace") private var savedMarketplace = ""
    /// The target profit last typed for "Pay up to"; a goal, not a per-item
    /// figure, so it carries across items and launches.
    @AppStorage("thriftFlip.targetProfit") private var savedTargetProfit = ""

    private enum Field { case purchase, resale, shipping, target }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if vm.scanResult != nil {
                        loadedContent
                    } else {
                        emptyState
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.snapBackground)
            .navigationTitle("Thrift Flip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(Color.snapTerracottaText)
                }
                if vm.scanResult != nil {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("New item") { vm.reset() }
                            .foregroundStyle(Color.snapTerracottaText)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                        .font(.dmSans(15, weight: .semibold))
                        .foregroundStyle(Color.snapTerracottaText)
                }
            }
        }
        .sheet(item: $capture) { request in
            CameraImagePicker(sourceType: request.source) { image in
                handleCaptured(image, for: request.target)
            }
            .ignoresSafeArea()
        }
        // Only the shared daily scan cap opens this now (`scanItem`), so it
        // is reported as that. It said `.thriftFlip` while the verdict was
        // gated here too.
        .sheet(isPresented: $vm.showPaywall) {
            PaywallView(purchaseService: purchaseService, trigger: .scanLimit)
        }
        .sheet(isPresented: $showScenarioPaywall) {
            PaywallView(purchaseService: purchaseService, trigger: .flipOutcomes)
        }
        .onAppear {
            if let saved = Marketplace(rawValue: savedMarketplace) {
                vm.selectedMarketplace = saved
            }
            vm.targetProfitText = savedTargetProfit
        }
        .onChange(of: vm.targetProfitText) { _, new in savedTargetProfit = new }
        .subscriptionUnconfirmedAlert(isPresented: $vm.showSubscriptionUnconfirmed,
                                      purchaseService: purchaseService)
    }

    // MARK: - Empty state (scan the item)

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .snapSymbol(40, weight: .light)
                .foregroundStyle(Color.snapTerracottaText)
                .padding(.top, 40)

            Text("Should you flip it?")
                .font(.fraunces(22, weight: .bold))
                .foregroundStyle(Color.snapEspresso)

            Text("Scan the item to get its resale value, add the shop price, and see your profit after fees — before you buy.")
                .font(.snapBody)
                .foregroundStyle(Color.snapWarmGray)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if vm.isScanningItem {
                ProgressView("Identifying…")
                    .tint(Color.snapTerracotta)
                    .padding(.top, 8)
            } else {
                VStack(spacing: 10) {
                    PrimaryButton(title: "Scan item") { present(.item, source: .camera) }
                    Button("Choose from library") { present(.item, source: .photoLibrary) }
                        .font(.dmSans(14, weight: .semibold))
                        .foregroundStyle(Color.snapTerracottaText)
                        // A bare text button is only as tall as its line — ~18pt
                        // here, well under the 44pt minimum, and the only way
                        // into the library.
                        .snapHitTarget()
                }
                .padding(.top, 8)
            }

            if let error = vm.scanError {
                Text(error)
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapTerracottaText)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Loaded content

    @ViewBuilder
    private var loadedContent: some View {
        if let result = vm.scanResult {
            itemHeader(result)
            // Only ever present when the find could not be added to My Finds.
            // The verdict below is unaffected, which is what it says.
            if let warning = vm.libraryWarning {
                Text(warning)
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapTerracottaText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isStaticText)
            }
            marketplacePicker
            inputsCard
            if let maxPrice = vm.maxPurchasePrice {
                payUpToCard(maxPrice)
            }
            verdictSection
            scenariosSection
            // Free as well as Pro: My Flips already takes free users' items
            // from ResultView, and its sold-flip cap is the real gate.
            if let calc = vm.calculation, calc.isProfitable, !vm.didSaveToLedger {
                saveToLedgerButton
            }
            honestNote
        }
    }

    private func itemHeader(_ result: ScanResult) -> some View {
        HStack(spacing: 14) {
            if let image = vm.itemImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(result.itemName)
                    .font(.dmSans(16, weight: .semibold))
                    .foregroundStyle(Color.snapEspresso)
                    .lineLimit(2)
                Text(String(localized: "Resale \(result.formattedRange)"))
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
            }
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var marketplacePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Where you'd sell")
                .snapSectionHeader()
            ScrollView(.horizontal, showsIndicators: false) {
              HStack(spacing: 8) {
                ForEach(Marketplace.ordered()) { marketplace in
                    let selected = vm.selectedMarketplace == marketplace
                    Button {
                        Haptics.selection()
                        vm.selectedMarketplace = marketplace
                        savedMarketplace = marketplace.rawValue
                    } label: {
                        Text(marketplace.displayName)
                            .font(.dmSans(13, weight: .semibold))
                            .foregroundStyle(selected ? Color.snapOnAccent : Color.snapWarmGray)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(selected ? Color.snapTerracottaFill : Color.clear)
                            .clipShape(Capsule())
                            .overlay(Capsule().strokeBorder(Color.snapBorder, lineWidth: selected ? 0 : 1))
                    }
                    .buttonStyle(.plain)
                    // ResultView's equivalent chips already do both of these.
                    // Without the trait VoiceOver cannot tell which marketplace
                    // is active — the state was carried by colour alone — and
                    // the 9pt vertical padding left a ~31pt target.
                    .snapHitTarget()
                    .accessibilityLabel(marketplace.displayName)
                    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityHint(String(localized: "Calculates fees for \(marketplace.displayName)"))
                }
              }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var inputsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Shop price with OCR
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Shop price")
                        .snapSectionHeader()
                    Spacer()
                    Button {
                        present(.tag, source: .camera)
                    } label: {
                        HStack(spacing: 5) {
                            if vm.isReadingTag {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "text.viewfinder")
                            }
                            Text("Scan tag")
                        }
                        .font(.dmSans(13, weight: .semibold))
                        .foregroundStyle(Color.snapTerracottaText)
                    }
                    .disabled(vm.isReadingTag)
                    // 13pt text and a glyph, with no padding: a ~17pt target.
                    .snapHitTarget()
                }
                moneyField($vm.shelfPriceText, field: .purchase, placeholder: "0",
                           label: "Shop price")
                if let note = vm.ocrNote {
                    Text(note)
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                }
            }

            Divider()

            labeledMoneyRow("Expected resale", text: $vm.resalePriceText, field: .resale)
            labeledMoneyRow("Shipping (optional)", text: $vm.shippingText, field: .shipping)
            labeledMoneyRow("Target profit (optional)", text: $vm.targetProfitText, field: .target)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - Pay up to

    /// The most to pay at the rail, from the resale price, the fees, the
    /// shipping and the target profit. Shown before the shop price is typed,
    /// because it is the number that decides whether to pick the item up.
    private func payUpToCard(_ maxPrice: Decimal) -> some View {
        let target = vm.targetProfit
        let line: String
        let reachable = maxPrice >= 0
        if !reachable {
            line = target > 0
                ? String(localized: "Even a free find won't make \(ThriftFlipViewModel.money(target)) at this resale price.")
                : String(localized: "This resale price doesn't cover the fees and shipping.")
        } else if target > 0 {
            line = String(localized: "Pay up to \(ThriftFlipViewModel.money(maxPrice)) to make \(ThriftFlipViewModel.money(target)).")
        } else {
            line = String(localized: "Pay up to \(ThriftFlipViewModel.money(maxPrice)) to break even.")
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Pay up to")
                    .snapSectionHeader()
                Spacer()
                if reachable {
                    Text(ThriftFlipViewModel.money(maxPrice))
                        .font(.dmSans(18, weight: .bold))
                        .foregroundStyle(Color.snapEspresso)
                        .accessibilityHidden(true)
                }
            }
            Text(line)
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        // The sentence carries the amount; the large figure is a repeat.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line)
    }

    // MARK: - Outcomes

    /// Net profit at the floor, expected and best-case prices of the
    /// estimate's ladder. Pro, because the ladder is: a free scan arrives
    /// without it, so a free user sees what it would show and the way in.
    @ViewBuilder
    private var scenariosSection: some View {
        if !vm.scenarios.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Profit by outcome")
                    .snapSectionHeader()
                ForEach(vm.scenarios) { scenario in
                    scenarioRow(scenario)
                }
                Text("At the estimate's price points, with your shop price, fees and shipping.")
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.snapCard)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        } else if !purchaseService.isSubscribed, vm.calculation != nil {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Profit by outcome")
                        .snapSectionHeader()
                    Spacer()
                    ProBadge()
                }
                Text("See your profit at the floor, expected and best-case price.")
                    .font(.snapBody)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
                Button("See Pro plans") { showScenarioPaywall = true }
                    .font(.dmSans(14, weight: .semibold))
                    .foregroundStyle(Color.snapTerracottaText)
                    .snapHitTarget()
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.snapCard)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func scenarioRow(_ scenario: ThriftFlipViewModel.Scenario) -> some View {
        let calc = scenario.calculation
        let resale = ThriftFlipViewModel.money(calc.resalePrice)
        let net = ThriftFlipViewModel.signedMoney(calc.netProfit)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(scenario.label)
                    .font(.dmSans(14, weight: scenario.kind == .expected ? .semibold : .medium))
                    .foregroundStyle(Color.snapEspresso)
                Text(String(localized: "Resale \(resale)"))
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
            }
            Spacer()
            Text(net)
                .font(.dmSans(16, weight: .bold))
                .foregroundStyle(calc.isProfitable ? Color.snapSageText : Color.snapTerracottaText)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(scenario.label): resale \(resale), net profit \(net)"))
    }

    // MARK: - Verdict

    @ViewBuilder
    private var verdictSection: some View {
        if let calc = vm.calculation {
            verdictCard(calc)
        } else {
            // Which input is actually missing — see `missingInputPrompt`. Nil
            // only when `calculation` is non-nil, which this branch already
            // rules out.
            Text(vm.missingInputPrompt ?? "")
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
    }

    private func verdictCard(_ calc: FlipCalculation) -> some View {
        let green = calc.isProfitable
        let accent = green ? Color.snapSageText : Color.snapTerracottaText

        return VStack(spacing: 14) {
            // Headline verdict
            HStack(spacing: 8) {
                Image(systemName: green ? "checkmark.seal.fill" : "xmark.seal.fill")
                    .contentTransition(.symbolEffect(.replace))
                Text(green
                     ? String(localized: "Worth flipping")
                     : String(localized: "Skip it"))
                    .font(.dmSans(17, weight: .bold))
            }
            .foregroundStyle(accent)

            // The money line. Not gated: see the type's doc comment.
            VStack(spacing: 8) {
                Text(verdictLine(calc))
                    .font(.dmSans(16, weight: .semibold))
                    .foregroundStyle(Color.snapEspresso)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 20) {
                    metric("Net profit", ThriftFlipViewModel.signedMoney(calc.netProfit), accent)
                    if let roi = calc.roi {
                        metric("ROI", ThriftFlipViewModel.percent(roi), Color.snapEspresso)
                    } else if let margin = calc.margin {
                        metric("Margin", ThriftFlipViewModel.percent(margin), Color.snapEspresso)
                    }
                }

                feeBreakdown(calc)
            }

            if calc.feesUnknown {
                Text("Fees for this marketplace aren't in the table — this is before fees.")
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(accent.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(accent.opacity(0.35), lineWidth: 1))
        // Every user now sees the verdict, so every verdict is counted. Before
        // #128 this fired for Pro only, so `thrift_flip_calculated` jumps when
        // this ships: that's more people seeing it, not more use.
        .onAppear { vm.trackVerdict() }
    }

    private func verdictLine(_ calc: FlipCalculation) -> String {
        let resale = ThriftFlipViewModel.money(calc.resalePrice)
        let profit = ThriftFlipViewModel.signedMoney(calc.netProfit)
        return calc.isProfitable
            ? String(localized: "Resell at \(resale) → \(profit) profit after fees.")
            : String(localized: "Resell at \(resale) → \(profit) after fees. Not worth it.")
    }

    private func metric(_ label: LocalizedStringKey, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.snapCaption).foregroundStyle(Color.snapWarmGray)
            Text(value).font(.dmSans(18, weight: .bold)).foregroundStyle(color)
        }
    }

    private func feeBreakdown(_ calc: FlipCalculation) -> some View {
        VStack(spacing: 3) {
            breakdownRow("Resale", ThriftFlipViewModel.money(calc.resalePrice))
            breakdownRow("− Fees", ThriftFlipViewModel.money(calc.platformFees))
            if calc.shippingCost > 0 {
                breakdownRow("− Shipping", ThriftFlipViewModel.money(calc.shippingCost))
            }
            breakdownRow("− Paid", ThriftFlipViewModel.money(calc.purchasePrice))
        }
        .padding(.top, 4)
    }

    private func breakdownRow(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(label).font(.snapCaption).foregroundStyle(Color.snapWarmGray)
            Spacer()
            Text(value).font(.dmSans(13, weight: .medium)).foregroundStyle(Color.snapEspresso)
        }
    }

    private var saveToLedgerButton: some View {
        VStack(spacing: 8) {
        Button {
            // Only celebrate a write that happened.
            if vm.saveToLedger(repository: ScanRepository(context: modelContext)) {
                Haptics.success()
            } else {
                Haptics.failure()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "bag.badge.plus")
                Text("Save to My Flips")
            }
            .font(.dmSans(15, weight: .semibold))
            .foregroundStyle(Color.snapEspresso)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(Color.snapCard)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.snapBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)

            if let saveError = vm.saveError {
                Text(saveError)
                    .font(.snapCaption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var honestNote: some View {
        Text("Resale is an AI estimate and fees are approximate — treat the verdict as a guide, not a guarantee.")
            .font(.snapCaption)
            .foregroundStyle(Color.snapWarmGray)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
    }

    // MARK: - Inputs

    // Both rows below mirror `ResultView.moneyRow`: the "$" is decorative and
    // hidden, and the field carries the label, the value and the unit. Without
    // that, VoiceOver read these three fields as "text field" with no way to
    // tell the shop price from the resale price or the shipping cost.
    private func moneyField(_ text: Binding<String>, field: Field,
                            placeholder: String, label: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Text("$")
                .font(.dmSans(17, weight: .medium))
                .foregroundStyle(Color.snapWarmGray)
                .accessibilityHidden(true)
            TextField(placeholder, text: text)
                .keyboardType(.decimalPad)
                .font(.dmSans(17, weight: .medium))
                .foregroundStyle(Color.snapEspresso)
                .focused($focusedField, equals: field)
                .accessibilityLabel(label)
                .accessibilityValue(text.wrappedValue.isEmpty
                    ? String(localized: "Not set")
                    : String(localized: "\(text.wrappedValue) dollars"))
                .accessibilityHint("Enter an amount in dollars")
        }
    }

    private func labeledMoneyRow(_ title: LocalizedStringKey, text: Binding<String>, field: Field) -> some View {
        HStack {
            Text(title)
                .font(.dmSans(14, weight: .medium))
                .foregroundStyle(Color.snapWarmGray)
                // Carried by the field below; reading it twice is noise.
                .accessibilityHidden(true)
            Spacer()
            Text("$")
                .foregroundStyle(Color.snapWarmGray)
                .accessibilityHidden(true)
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                // A floor, not a ceiling, matching ResultView.moneyRow, which
                // the comment above says these rows mirror. `maxWidth` capped
                // the box at 90pt while the font inside scales with Dynamic
                // Type, so at an accessibility size a four-digit resale price
                // scrolled inside the field and the user could not see the
                // number the verdict was computed from. The text is
                // trailing-aligned and the field has no chrome of its own, so
                // at the default size nothing moves.
                .frame(minWidth: 90)
                .focused($focusedField, equals: field)
                .font(.dmSans(15, weight: .semibold))
                .foregroundStyle(Color.snapEspresso)
                .accessibilityLabel(title)
                .accessibilityValue(text.wrappedValue.isEmpty
                    ? String(localized: "Not set")
                    : String(localized: "\(text.wrappedValue) dollars"))
                .accessibilityHint("Enter an amount in dollars")
        }
    }

    // MARK: - Capture routing

    private func present(_ target: CaptureTarget, source: UIImagePickerController.SourceType) {
        let resolved = UIImagePickerController.isSourceTypeAvailable(source) ? source : .photoLibrary
        capture = CaptureRequest(target: target, source: resolved)
    }

    private func handleCaptured(_ image: UIImage, for target: CaptureTarget) {
        capture = nil
        switch target {
        case .item:
            let repository = ScanRepository(context: modelContext)
            Task { await vm.scanItem(image: image, purchaseService: purchaseService,
                                     repository: repository) }
        case .tag:  Task { await vm.readPriceTag(image: image) }
        }
    }

    private enum CaptureTarget { case item, tag }

    private struct CaptureRequest: Identifiable {
        let id = UUID()
        let target: CaptureTarget
        let source: UIImagePickerController.SourceType
    }
}

// ── Camera / library picker ───────────────────────────────────────────────────

/// Thin wrapper over `UIImagePickerController` so Thrift Flip can capture an item
/// photo or a price tag from the camera (or the library on devices without one).
/// Kept here rather than in a shared file — it's used only by this feature.
private struct CameraImagePicker: UIViewControllerRepresentable {
    let sourceType: UIImagePickerController.SourceType
    let onImage: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = sourceType
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onImage: onImage) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImage: (UIImage) -> Void
        init(onImage: @escaping (UIImage) -> Void) { self.onImage = onImage }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            // `onImage` closes the sheet by clearing its binding. Dismissing
            // here as well reached Thrift Flip's own presenter once the sheet
            // was already gone, and closed Thrift Flip before its verdict.
            if let image = info[.originalImage] as? UIImage {
                onImage(image)
            } else {
                picker.presentingViewController?.dismiss(animated: true)
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.presentingViewController?.dismiss(animated: true)
        }
    }
}
