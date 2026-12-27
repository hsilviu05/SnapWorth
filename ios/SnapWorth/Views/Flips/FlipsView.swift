import SwiftUI
import SwiftData

/// "My Flips" — the reseller's profit ledger. Computed live from the existing
/// scan store. Free tier sees the current month + last N sold; Pro sees all-time
/// totals, full history and CSV export.
struct FlipsView: View {
    let purchaseService: any PurchaseService

    @Query private var allResults: [ScanResult]
    @Environment(\.modelContext) private var modelContext
    @State private var vm = FlipsViewModel()

    @State private var selectedItem: ScanResult?
    /// The row a result zooms out of (`snapZoomSource`).
    @Namespace private var zoom
    @State private var showPaywall = false
    @State private var paywallTrigger: PaywallTrigger = .ledgerHistory
    @State private var shareItems: [Any]?
    @State private var shareOnComplete: ((String?) -> Void)?
    @State private var showShare = false
    @State private var exportingArchive = false
    @State private var archiveFailed = false
    /// Read from StoreKit when Pro is on (`PurchaseService.proPayments`).
    @State private var proPayments: [ProPayment] = []
    @State private var recapLabel: String?
    @State private var path: [Route] = []
    /// The month chart's two fixed columns, grown with the text in them.
    @ScaledMetric(relativeTo: .footnote) private var monthColumn: CGFloat = 40
    @ScaledMetric(relativeTo: .footnote) private var amountColumn: CGFloat = 80

    private enum Route: Hashable { case insights }

    private var isPro: Bool { purchaseService.isSubscribed }
    private var scope: FlipsViewModel.Scope { isPro ? .allTime : .month }
    private var tracked: [ScanResult] { vm.trackedItems(allResults) }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if tracked.isEmpty {
                    emptyState
                } else {
                    ledger
                }
            }
            .background(Color.snapBackground)
            .navigationTitle("My Flips")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbarContent }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .insights: insights
                }
            }
        }
        .onAppear { Analytics.shared.track(.ledgerDashboardViewed) }
        .task { recapLabel = NotificationManager.shared.readyRecapLabel() }
        .task(id: isPro) {
            proPayments = isPro ? await purchaseService.proPayments() : []
        }
        .snapResultPresentation(item: $selectedItem) { item in
            Self.resultView(for: item, purchaseService: purchaseService) { selectedItem = nil }
                .snapZoomDestination(id: item.id, in: zoom)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(purchaseService: purchaseService, trigger: paywallTrigger)
        }
        .sheet(isPresented: $showShare) {
            if let items = shareItems {
                ActivityShareSheet(items: items, onComplete: shareOnComplete)
            }
        }
        // A deep link to another tab: a sheet left up here would cover it.
        // See `SnapWorthApp.open(_:center:)`.
        .onReceive(NotificationCenter.default.publisher(for: .snapDismissForRoute)) { _ in
            selectedItem = nil
            showPaywall = false
            showShare = false
        }
        .overlay {
            if exportingArchive {
                ProgressView("Preparing your export…")
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .alert("Couldn't create the export", isPresented: $archiveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Nothing was shared. Try again in a moment.")
        }
    }

    // MARK: - Ledger

    private var ledger: some View {
        let summary = vm.summary(allResults, scope: scope)
        let items = vm.visibleItems(allResults)
        let gated: (rows: [ScanResult], hiddenSold: Int) =
            isPro ? (rows: items, hiddenSold: 0) : vm.freeTierItems(items)

        return ScrollView {
            VStack(spacing: 16) {
                if let recapLabel {
                    // The recap is last month's result; Insights holds the
                    // month chart it is about.
                    RecapBanner(month: recapLabel) {
                        NotificationManager.shared.markRecapViewed()
                        self.recapLabel = nil
                        path = [.insights]
                    }
                }
                summaryHeader(summary)
                insightsRow
                filterChips

                LazyVStack(spacing: 10) {
                    ForEach(gated.rows) { itemRow($0) }
                }

                if gated.hiddenSold > 0 {
                    unlockRow(hidden: gated.hiddenSold)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - Summary header

    private func summaryHeader(_ s: FlipsViewModel.Summary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(isPro
                 ? String(localized: "All-time profit")
                 : String(localized: "Profit this month"))
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)

            Text(vm.signedMoney(s.realizedProfit))
                .font(.fraunces(38, weight: .bold))
                .foregroundStyle(s.realizedProfit.isLoss ? Color.snapTerracottaText : Color.snapSageText)
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            // Built on `soldLabel`, not a raw count: the profit above drops
            // sales with no paid price, and pairing it with a count of *every*
            // sale rendered one uncosted sale as "+$0" above "1 item sold".
            Text(s.headerLine)
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color.snapSage.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.snapSage.opacity(0.2), lineWidth: 1)
        )
    }

    // MARK: - Insights

    private var insightsRow: some View {
        NavigationLink(value: Route.insights) {
            HStack(spacing: 14) {
                Image(systemName: "chart.bar.xaxis")
                    .snapSymbol(18, weight: .medium)
                    .foregroundStyle(Color.snapTerracottaText)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Insights")
                        .font(.dmSans(15, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(Color.snapEspresso)
                    Text("Avg ROI, best flip, last 6 months")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .snapSymbol(13, weight: .semibold, relativeTo: .footnote)
                    .foregroundStyle(Color.snapWarmGray)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .background(Color.snapCard)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var insights: some View {
        let summary = vm.summary(allResults, scope: scope)
        return ScrollView {
            VStack(spacing: 16) {
                if isPro, let payback = ProPayback(payments: proPayments, results: allResults) {
                    ProPaybackCard(payback: payback)
                }
                statsGrid(summary)
                monthlyCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(Color.snapBackground)
        .navigationTitle("Insights")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Stats grid

    private func statsGrid(_ s: FlipsViewModel.Summary) -> some View {
        let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: cols, spacing: 12) {
            // "(all-time)" because `totalInvested` is, and a free user's
            // headline is "Profit this month". Sell three
            // items in August and nothing in September and the card read
            // "Profit this month +$0 / 0 items sold" beside "Invested $150":
            // cost basis attributed to sales the same card said had not
            // happened. Stating the window is the honest fix; scoping the
            // figure would make "Invested" mean one thing for a free user and
            // another for a subscriber on the same card.
            statCard(title: "Invested (all-time)", value: vm.money(s.totalInvested))
            // These two are scoped like the header: this month for a free
            // user. Unlabelled, they read as all-time beside the tile above.
            statCard(title: isPro ? "Avg ROI" : "Avg ROI this month",
                     value: s.averageROI.map { vm.roiPercent($0) } ?? "—")
            statCard(
                title: isPro ? "Best flip" : "Best flip this month",
                value: s.bestFlip.flatMap { flip in
                    flip.realizedProfit.map { vm.signedMoney($0, code: SaleCurrency.of(flip)) }
                } ?? "—",
                caption: s.bestFlip?.itemName
            )
            statCard(
                title: "Not sold yet",
                value: "\(s.unrealizedCount)",
                caption: s.unrealizedCount > 0
                    ? String(localized: "\(vm.money(s.unrealizedInvested)) in")
                    : nil
            )
        }
    }

    private func statCard(title: LocalizedStringKey, value: String, caption: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
                // The longest title is now "Invested (all-time)", which fits
                // the card at the default size with room to spare — this is so
                // that it cannot wrap and change the card's height when it
                // does not.
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(value)
                .font(.fraunces(22, weight: .bold))
                .foregroundStyle(Color.snapEspresso)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            if let caption {
                Text(caption)
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
        .padding(14)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Monthly bars

    private var monthlyCard: some View {
        let buckets = vm.monthlyBuckets(allResults)
        // One currency sets the bar lengths; each label prints them all.
        let code = vm.chartCurrency(buckets)
        let maxVal = buckets
            .map { NSDecimalNumber(decimal: $0.profit.amount(in: code)).doubleValue }
            .map { Swift.max($0, 0) }
            .max() ?? 0

        return VStack(alignment: .leading, spacing: 12) {
            Text("Last 6 months")
                .snapSectionHeader()

            VStack(spacing: 10) {
                ForEach(buckets) { bucket in
                    monthRow(bucket, maxVal: maxVal, code: code)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func monthRow(_ bucket: FlipsViewModel.MonthBucket, maxVal: Double,
                          code: String) -> some View {
        let val = NSDecimalNumber(decimal: bucket.profit.amount(in: code)).doubleValue
        let frac = maxVal > 0 ? Swift.max(0, val) / maxVal : 0
        return HStack(spacing: 12) {
            Text(bucket.label)
                .font(.dmSans(13, weight: .medium, relativeTo: .footnote))
                .foregroundStyle(Color.snapWarmGray)
                // Both columns are fixed widths that grow with Dynamic Type,
                // but a long currency or month name can still outgrow them.
                // `statCard` above scales for the same reason — without it the
                // month truncates to "Se…" and the amount wraps under its bar.
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .frame(width: monthColumn, alignment: .leading)

            GeometryReader { geo in
                Capsule()
                    .fill(val < 0 ? Color.snapTerracotta.opacity(0.55) : Color.snapSage)
                    .frame(width: Swift.max(4, geo.size.width * frac))
                    .frame(maxHeight: .infinity, alignment: .leading)
            }
            .frame(height: 12)

            Text(vm.signedMoney(bucket.profit))
                .font(.dmSans(13, weight: .semibold, relativeTo: .footnote))
                .foregroundStyle(val < 0 ? Color.snapTerracottaText : Color.snapEspresso)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .frame(width: amountColumn, alignment: .trailing)
        }
        // One stop per month, not three. VoiceOver stopped separately on the
        // month and the amount, with an unlabelled `Capsule` between them
        // contributing the magnitude to nobody — twelve stops across six
        // months, and no way to tell which figure went with which label if a
        // month's row happened to be empty. Every other row in the app is
        // combined and spoken as one sentence; this is that convention.
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "\(bucket.label), \(vm.signedMoney(bucket.profit))"))
    }

    // MARK: - Filter chips

    private var filterChips: some View {
        HStack(spacing: 8) {
            ForEach(FlipsViewModel.StatusFilter.allCases) { f in
                let selected = vm.filter == f
                Button { vm.filter = f } label: {
                    Text(f.label)
                        .font(.dmSans(13, weight: .semibold, relativeTo: .footnote))
                        // Both tokens adapt together, so the pairing stays
                        // legible in either theme (dark chip + cream text in
                        // light; cream chip + dark text in dark).
                        .foregroundStyle(selected ? Color.snapBackground : Color.snapWarmGray)
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(selected ? Color.snapEspresso : Color.clear)
                        .clipShape(Capsule())
                        // Selection carried by border weight as well as fill,
                        // for Differentiate Without Color.
                        .overlay(Capsule().strokeBorder(
                            selected ? Color.snapEspresso : Color.snapBorder,
                            lineWidth: selected ? 2 : 1))
                }
                .buttonStyle(.plain)
                .snapHitTarget()
                .accessibilityLabel(f.label)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
            Spacer()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Filter")
        .accessibilityValue(vm.filter.label)
    }

    // MARK: - Item row

    private func itemRow(_ item: ScanResult) -> some View {
        Button { selectedItem = item } label: {
            HStack(spacing: 12) {
                thumbnail(item)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.itemName)
                        .font(.dmSans(14, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(Color.snapEspresso)
                        .lineLimit(1)
                    statusBadge(item.status)
                }

                Spacer()

                trailingValue(item)
            }
            .padding(12)
            .background(Color.snapCard)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .snapZoomSource(id: item.id, in: zoom, cornerRadius: 14)
        }
        .buttonStyle(.plain)
        // One stop per row: name, status, and the money figure — rather than a
        // thumbnail plus three fragments.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.itemName)
        .accessibilityValue(rowAccessibilityValue(item))
        .accessibilityHint("Opens this flip")
        .accessibilityAddTraits(.isButton)
    }

    /// Status plus the trailing figure, phrased so profit and loss are
    /// distinguishable without relying on sage vs terracotta.
    private func rowAccessibilityValue(_ item: ScanResult) -> String {
        var parts = [item.status.label]
        let code = SaleCurrency.of(item)
        if item.status == .sold {
            if let profit = item.realizedProfit {
                let money = vm.signedMoney(profit, code: code)
                parts.append(profit < 0
                             ? String(localized: "Loss of \(money)")
                             : String(localized: "Profit of \(money)"))
            } else if item.soldPrice == nil {
                // Asked first when both are missing: it is the field beside
                // the status. This said "add what you paid" when the paid
                // price was already there.
                parts.append(String(localized: "Profit unknown — add what it sold for"))
            } else {
                parts.append(String(localized: "Profit unknown — add what you paid"))
            }
        } else if let paid = item.paidPrice {
            parts.append(String(localized: "Paid \(vm.money(Decimal(paid), code: code))"))
        }
        return parts.joined(separator: ". ")
    }

    @ViewBuilder
    private func thumbnail(_ item: ScanResult) -> some View {
        // This used to fault the externalStorage blob and decode it inline in
        // `body` — ~3MB of main-thread work per newly-visible row, repaid on
        // every filter and sort tap. `FlipThumbnail` moves both off the main
        // actor and keeps only the 46pt the row draws.
        FlipThumbnail(imageData: item.imageData)
    }

    private func statusBadge(_ status: FlipStatus) -> some View {
        HStack(spacing: 4) {
            // Status is already carried by a distinct glyph per case, so it
            // does not depend on colour.
            Image(systemName: status.systemImage).snapSymbol(11, weight: .semibold, relativeTo: .caption)
            Text(status.label).font(.dmSans(12, weight: .semibold, relativeTo: .caption))
        }
        .foregroundStyle(Color.snapWarmGray)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.snapBackground)
        .clipShape(Capsule())
        // Spoken as part of the row's combined label.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(status.label)
    }

    @ViewBuilder
    private func trailingValue(_ item: ScanResult) -> some View {
        if item.status == .sold {
            if let profit = item.realizedProfit {
                Text(vm.signedMoney(profit, code: SaleCurrency.of(item)))
                    .font(.dmSans(15, weight: .bold, relativeTo: .subheadline))
                    .foregroundStyle(profit < 0 ? Color.snapTerracottaText : Color.snapSageText)
            } else {
                Text("—")
                    .font(.dmSans(15, weight: .bold, relativeTo: .subheadline))
                    .foregroundStyle(Color.snapWarmGray)
            }
        } else if let paid = item.paidPrice {
            VStack(alignment: .trailing, spacing: 1) {
                Text(vm.money(Decimal(paid), code: SaleCurrency.of(item)))
                    .font(.dmSans(14, weight: .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Color.snapEspresso)
                Text("paid").font(.dmSans(12, relativeTo: .caption)).foregroundStyle(Color.snapWarmGray)
            }
        }
    }

    // MARK: - Free-tier unlock

    private func unlockRow(hidden: Int) -> some View {
        Button { routeToPaywall(.ledgerHistory) } label: {
            HStack(spacing: 10) {
                Image(systemName: "lock.fill").snapSymbol(14, weight: .semibold)
                Text(String(localized: "Unlock \(hidden) more + all-time totals"))
                    .font(.dmSans(14, weight: .semibold, relativeTo: .subheadline))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Image(systemName: "chevron.right").snapSymbol(12, weight: .semibold)
            }
            .foregroundStyle(Color.snapOnAccent)
            .padding(16)
            .background(Color.snapTerracottaFill)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Unlock \(hidden) more flips and all-time totals"))
        .accessibilityHint("Opens subscription options")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 16) {
            TagMascot(mood: .happy, height: 112)
            Text("No flips yet")
                .font(.fraunces(20, weight: .bold, relativeTo: .title3))
                .foregroundStyle(Color.snapEspresso)
            Text("Scan an item, then mark it Owned or Sold to start tracking your profit here.")
                .font(.snapBody)
                .foregroundStyle(Color.snapWarmGray)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Start scanning") {
                NotificationCenter.default.post(name: .snapSwitchToScan, object: nil)
            }
            .font(.dmSans(15, weight: .semibold, relativeTo: .subheadline))
            .foregroundStyle(Color.snapOnAccent)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .background(Color.snapTerracottaFill)
            .clipShape(Capsule())
            .snapHitTarget()
            .padding(.top, 4)
            .accessibilityHint("Switches to the camera to scan an item")
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if !tracked.isEmpty {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker("Sort", selection: $vm.sort) {
                        ForEach(FlipsViewModel.SortOrder.allCases) { Text($0.label).tag($0) }
                    }
                    if vm.canShareMonth(allResults) {
                        Button { shareMonth() } label: {
                            Label("Share this month", systemImage: "square.and.arrow.up")
                        }
                    }
                    Button { exportCSV() } label: {
                        Label("Export CSV", systemImage: "tablecells")
                    }
                    Button { exportArchive() } label: {
                        Label("Export photos and estimates (ZIP)", systemImage: "doc.zipper")
                    }
                    .disabled(exportingArchive || !vm.hasSoldItems(allResults))
                } label: {
                    Image(systemName: "ellipsis.circle").foregroundStyle(Color.snapTerracottaText)
                }
                // VoiceOver fell back to the symbol name — "ellipsis circle,
                // button" — for the only route in the app to CSV export, the
                // month share card and the sort order. `HistoryView` labels the
                // identical control properly one file away.
                .accessibilityLabel("Flip options")
                .accessibilityValue(vm.sort.label)
                .accessibilityHint("Sort, share the month, or export your flips")
            }
        }
    }

    // MARK: - Actions

    private func exportCSV() {
        Analytics.shared.track(.ledgerExportTapped)
        guard isPro else { routeToPaywall(.ledgerExport); return }
        guard let url = vm.csvFileURL(allResults) else { return }
        shareOnComplete = nil
        shareItems = [url]
        showShare = true
    }

    /// Sold flips with their photos and scan-time estimates (#214), for the
    /// gold set. Pro, like the CSV it sits beside.
    private func exportArchive() {
        guard isPro else { routeToPaywall(.ledgerExport); return }
        exportingArchive = true
        // The archive reads a background context, which sees only what is
        // saved; a sale marked a moment ago may still be waiting on autosave.
        try? modelContext.save()
        let container = modelContext.container
        Task {
            let url = await FlipsArchive.makeArchive(container: container)
            exportingArchive = false
            guard let url else { archiveFailed = true; return }
            shareOnComplete = nil
            shareItems = [url]
            showShare = true
        }
    }

    private func shareMonth() {
        guard let card = vm.renderMonthCard(allResults) else { return }
        shareOnComplete = { _ in Analytics.shared.track(.ledgerMonthShared) }
        shareItems = ShareCardLink.items([card], kind: .month)
        showShare = true
    }

    private func routeToPaywall(_ trigger: PaywallTrigger) {
        Analytics.shared.track(.ledgerPaywallHit(trigger: trigger))
        paywallTrigger = trigger
        showPaywall = true
    }

    /// A flip reopened from the ledger, as `HistoryView.resultView`.
    static func resultView(for result: ScanResult, purchaseService: any PurchaseService,
                           onDismiss: @escaping () -> Void) -> ResultView {
        ResultView(result: result, purchaseService: purchaseService, onDismiss: onDismiss)
    }
}

// MARK: - Previews

@MainActor
private func previewContainer(_ build: (ModelContext) -> Void) -> ModelContainer {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    // swiftlint:disable:next force_try — preview-only in-memory container, never ships
    let container = try! ModelContainer(for: ScanResult.self, configurations: config)
    build(container.mainContext)
    return container
}

private func sample(
    _ name: String, category: String = "clothing",
    paid: Double?, sold: Double? = nil, fees: Double? = nil,
    status: FlipStatus, soldDaysAgo: Int? = nil
) -> ScanResult {
    let r = ScanResult(
        itemName: name, brand: "Brand", category: category,
        conditionNotes: "Good", valueLow: 40, valueHigh: 90,
        confidence: "high", soldListingsCount: 0,
        listingTitle: "", listingDescription: "",
        paidPrice: paid, statusRaw: status.rawValue,
        soldPrice: sold, feesEstimate: fees
    )
    if let soldDaysAgo { r.soldDate = Calendar.current.date(byAdding: .day, value: -soldDaysAgo, to: Date()) }
    return r
}

#Preview("Rich seller (Pro)") {
    FlipsView(purchaseService: MockPurchaseService(forcedSubscribed: true))
        .modelContainer(previewContainer { ctx in
            ctx.insert(sample("Patagonia Better Sweater", paid: 8, sold: 65, fees: 9, status: .sold, soldDaysAgo: 3))
            ctx.insert(sample("Nike Air Max 90", category: "shoes", paid: 20, sold: 110, fees: 14, status: .sold, soldDaysAgo: 20))
            ctx.insert(sample("Coach Crossbody Bag", category: "bags", paid: 15, sold: 95, fees: 12, status: .sold, soldDaysAgo: 48))
            ctx.insert(sample("Levi's 501", paid: 6, sold: 42, fees: 6, status: .sold, soldDaysAgo: 75))
            ctx.insert(sample("Vintage Denim Jacket", paid: 12, status: .listed))
            ctx.insert(sample("Le Creuset Dutch Oven", category: "home", paid: 25, status: .owned))
        })
}

#Preview("One sold item (Free)") {
    FlipsView(purchaseService: MockPurchaseService(forcedSubscribed: false))
        .modelContainer(previewContainer { ctx in
            ctx.insert(sample("Patagonia Better Sweater", paid: 8, sold: 65, fees: 9, status: .sold, soldDaysAgo: 2))
        })
}

#Preview("All owned, none sold") {
    FlipsView(purchaseService: MockPurchaseService(forcedSubscribed: true))
        .modelContainer(previewContainer { ctx in
            ctx.insert(sample("Vintage Denim Jacket", paid: 12, status: .owned))
            ctx.insert(sample("Nike Windbreaker", paid: 18, status: .listed))
            ctx.insert(sample("Ceramic Vase", category: "home", paid: 9, status: .owned))
        })
}

#Preview("Loss-making flip") {
    FlipsView(purchaseService: MockPurchaseService(forcedSubscribed: true))
        .modelContainer(previewContainer { ctx in
            ctx.insert(sample("Overpaid Sneakers", category: "shoes", paid: 120, sold: 80, fees: 12, status: .sold, soldDaysAgo: 5))
            ctx.insert(sample("Mystery Sold (no cost basis)", paid: nil, sold: 40, status: .sold, soldDaysAgo: 10))
        })
}

#Preview("Empty state") {
    FlipsView(purchaseService: MockPurchaseService(forcedSubscribed: false))
        .modelContainer(previewContainer { _ in })
}

/// A 46pt ledger-row thumbnail, decoded off the main actor. Also the search
/// tab's row thumbnail (`FindsSearchView`).
struct FlipThumbnail: View {
    let imageData: Data?
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.snapBorder)
                    .overlay(Image(systemName: "bag").foregroundStyle(Color.snapWarmGray))
            }
        }
        .frame(width: 46, height: 46)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .task(id: imageData?.count) {
            guard let imageData else { return }
            image = await ScanAPIClient.decodedThumbnail(from: imageData, side: 46)
        }
    }
}

/// "Since you went Pro": the flip profit made since the first Pro payment,
/// beside what Pro has cost. Two figures, no claim that one caused the other.
struct ProPaybackCard: View {
    let payback: ProPayback

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: payback.hasPaidForItself ? "checkmark.seal.fill" : "crown.fill")
                .snapSymbol(20, weight: .medium)
                .foregroundStyle(payback.hasPaidForItself ? Color.snapSageText : Color.snapTerracottaText)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(payback.hasPaidForItself
                     ? String(localized: "Pro has paid for itself")
                     : String(localized: "Since you went Pro"))
                    .font(.dmSans(15, weight: .semibold))
                    .foregroundStyle(Color.snapEspresso)
                Text(String(localized: "\(SaleCurrency.signed(payback.profit, code: payback.currency)) from flips · Pro so far \(SaleCurrency.format(payback.spent, code: payback.currency))"))
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.snapSage.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
