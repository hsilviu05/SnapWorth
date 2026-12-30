import SwiftUI
import SwiftData

struct HistoryView: View {
    let purchaseService: any PurchaseService

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var results: [ScanResult]
    @State private var showPaywall = false
    /// Which locked surface opened the paywall.
    ///
    /// One sheet serves every entry point here, and it used to hard-code a
    /// single trigger — so an impression from any other surface was attributed
    /// to that one, and so was every purchase that followed it. `PaywallView`
    /// already fires `paywallViewed` from its own `onAppear`, so the tracking
    /// call that used to sit in each button was a *second* event for the same
    /// open: the funnel counted every paywall twice.
    @State private var paywallTrigger: PaywallTrigger = .portfolioTrend
    @State private var vm = HistoryViewModel()
    @State private var selectedResult: ScanResult?
    /// The card a result zooms out of (`snapZoomSource`).
    @Namespace private var zoom
    @State private var isEditing = false
    @State private var wrapped: ThriftWrapped?
    @AppStorage("wrappedOpenedYear") private var wrappedOpenedYear = 0
    @State private var isTestBuild = false
    @State private var trends: Trends?
    /// Pending single-item deletion, awaiting confirmation.
    ///
    /// "Delete all" in Settings already confirms. A single find vanishing with
    /// no confirmation and no undo was the inconsistency — deletion is
    /// irreversible here (no soft delete), so it earns the same guard.
    @State private var pendingDelete: ScanResult?
    /// The "what should we add next?" card (`FeatureVote`): offered, thanked
    /// for a vote until the tab is left, or gone.
    @State private var voteCard: FeatureVote.CardState = .hidden
    @State private var showFeedback = false

    var filteredResults: [ScanResult] { vm.filtered(results) }

    private var repository: ScanRepository { ScanRepository(context: modelContext) }

    private let hPad: CGFloat = 16
    private let gridSpacing: CGFloat = 12

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                // Two columns on every iPhone but at the accessibility sizes,
                // where half a phone width cannot hold a two-line item name
                // and a price range at 2-3x the type size — the name wrapped
                // to four lines and the range truncated mid-figure.
                //
                // More only where they fit at a card's minimum width, which
                // takes a window at least 596 pt wide: no iPhone before
                // iPhone Duo, whose inner display is wider than that and
                // reports regular width (#361). A fixed two there drew cards
                // the size of a whole phone screen.
                let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
                let minCardWidth: CGFloat = isAccessibilitySize ? 300 : 180
                let fitting = Int((geo.size.width - hPad * 2 + gridSpacing)
                                  / (minCardWidth + gridSpacing))
                let perRow = max(isAccessibilitySize ? 1 : 2, fitting)
                let cardWidth = (geo.size.width - hPad * 2
                                 - CGFloat(perRow - 1) * gridSpacing) / CGFloat(perRow)
                let fixedColumns = Array(
                    repeating: GridItem(.fixed(cardWidth), spacing: gridSpacing),
                    count: perRow
                )
                // Once per render. It was read twice below — the empty check
                // and the grid — and each read filtered and sorted the whole
                // library again.
                let shown = filteredResults

                ScrollView {
                    VStack(spacing: 16) {

                        // ── Total ──────────────────────────────────────────────
                        if !results.isEmpty {
                            PortfolioBanner(
                                totalValue: vm.totalValue(from: results),
                                heldCount: LedgerMath.held(results).count,
                                soldCount: LedgerMath.sold(results).count,
                                insightLine: HistoryViewModel.insightLine(
                                    vm.insights(from: results)),
                                trend: vm.trendPoints(from: results),
                                // Same entitlement every other gated feature
                                // reads — StoreKit-verified, refreshed on
                                // launch and on every transaction update.
                                isPro: purchaseService.isSubscribed,
                                onUnlock: {
                                    paywallTrigger = .portfolioTrend
                                    showPaywall = true
                                }
                            )
                            .padding(.horizontal, hPad)
                        }

                        // ── One banner at most: Year in Finds, else the vote ───
                        // Four banners and a survey once stood between the
                        // title and the grid, which started three screens down.
                        // Once that year's Wrapped has been opened the slot
                        // goes to the vote: the banner can't be dismissed, and
                        // TestFlight offers Wrapped all year.
                        if let year = ThriftWrapped.offeredYear(isTestBuild: isTestBuild),
                           wrappedOpenedYear != year || voteCard == .hidden,
                           let card = ThriftWrapped(results: results, year: year) {
                            WrappedBanner(year: year) {
                                wrappedOpenedYear = year
                                wrapped = card
                            }
                            .padding(.horizontal, hPad)
                        } else if voteCard != .hidden {
                            FeatureVoteSlot(state: voteCard, onVote: castVote, onDismiss: dismissVote)
                                .padding(.horizontal, hPad)
                        }

                        // ── First run: the way to a first scan ─────────────────
                        if results.isEmpty {
                            EmptyFindsView()
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, hPad)
                                .padding(.vertical, 12)
                        }

                        // ── Search ─────────────────────────────────────────────
                        if !results.isEmpty {
                            HStack {
                                Image(systemName: "magnifyingglass")
                                    .snapSymbol(15)
                                    .foregroundStyle(Color.snapWarmGray)
                                    .accessibilityHidden(true)
                                TextField("Search finds…", text: $vm.searchText)
                                    .font(.snapBody)
                                    .accessibilityLabel("Search finds")
                                    .accessibilityHint("Filters by item name or brand")
                                if !vm.searchText.isEmpty {
                                    Button {
                                        vm.searchText = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .snapSymbol(15)
                                            .foregroundStyle(Color.snapWarmGray)
                                    }
                                    .snapHitTarget()
                                    .accessibilityLabel("Clear search")
                                }
                            }
                            .padding(12)
                            .background(Color.snapCard)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .padding(.horizontal, hPad)
                        }

                        // ── Grid ───────────────────────────────────────────────
                        if results.isEmpty {
                            // The empty state is above, with the banner.
                            EmptyView()
                        } else if shown.isEmpty {
                            NoSearchResultsView(query: vm.searchText)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 60)
                        } else {
                            LazyVGrid(columns: fixedColumns, spacing: gridSpacing) {
                                ForEach(shown) { result in
                                    Button {
                                        guard !isEditing else { return }
                                        selectedResult = result
                                    } label: {
                                        ScanHistoryCard(result: result, width: cardWidth)
                                            .snapZoomSource(id: result.id, in: zoom)
                                    }
                                    .buttonStyle(.plain)
                                    .snapScrollFade()
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            pendingDelete = result
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                    .overlay(alignment: .topTrailing) {
                                        if isEditing {
                                            Button {
                                                pendingDelete = result
                                            } label: {
                                                Image(systemName: "minus.circle.fill")
                                                    .snapSymbol(22)
                                                    .foregroundStyle(.white, Color.red)
                                                    .background(Color.white.clipShape(Circle()))
                                            }
                                            .snapHitTarget()
                                            .offset(x: 8, y: -8)
                                            .transition(.scale.combined(with: .opacity))
                                            .accessibilityLabel(String(localized: "Delete \(result.itemName)"))
                                        }
                                    }
                                    // The card already carries a combined
                                    // label (DesignSystem.ScanHistoryCard);
                                    // add a rotor action so delete is
                                    // reachable without entering edit mode
                                    // or long-pressing.
                                    .accessibilityHint("Opens this find")
                                    .accessibilityAction(named: "Delete") {
                                        pendingDelete = result
                                    }
                                }
                            }
                            .padding(.horizontal, hPad)
                            .snapAnimation(.spring(duration: 0.25), value: isEditing)
                        }

                        // ── Trending at the thrift: its own screen ─────────────
                        // Community data, not the user's own finds, so it is
                        // one row under the grid rather than a card above it.
                        if let trends, !trends.isEmpty {
                            NavigationLink {
                                TrendingScreen(
                                    trends: trends,
                                    isPro: purchaseService.isSubscribed,
                                    onUnlock: {
                                        paywallTrigger = .trends
                                        showPaywall = true
                                    }
                                )
                            } label: {
                                TrendingRow()
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, hPad)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Color.snapBackground)
            .navigationTitle("My Finds")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if !results.isEmpty {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(isEditing ? String(localized: "Done") : String(localized: "Edit")) {
                            withAnimation(.spring(duration: 0.25)) {
                                isEditing.toggle()
                            }
                        }
                        .font(.dmSans(16, weight: isEditing ? .semibold : .regular,
                                      relativeTo: .body))
                        .foregroundStyle(Color.snapTerracottaText)
                        .accessibilityLabel(isEditing
                            ? String(localized: "Done editing")
                            : String(localized: "Edit finds"))
                        .accessibilityHint(isEditing
                            ? String(localized: "Stops removing finds")
                            : String(localized: "Lets you remove finds from your closet"))
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Menu {
                            ForEach(HistorySortOrder.allCases, id: \.self) { order in
                                Button {
                                    vm.sortOrder = order
                                } label: {
                                    HStack {
                                        Text(order.label)
                                        if vm.sortOrder == order {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                                // Menu rows convey the current choice with a
                                // checkmark glyph; mirror it as a trait so
                                // VoiceOver announces "selected".
                                .accessibilityAddTraits(
                                    vm.sortOrder == order ? [.isButton, .isSelected] : .isButton)
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                                .snapSymbol(16)
                                .foregroundStyle(Color.snapTerracottaText)
                        }
                        .disabled(isEditing)
                        .opacity(isEditing ? 0.4 : 1)
                        .snapHitTarget()
                        .accessibilityLabel("Sort")
                        .accessibilityValue(vm.sortOrder.label)
                        .accessibilityHint("Changes the order of your finds")
                    }
                }
            }
            .onChange(of: results.count) { _, _ in
                guard results.isEmpty else { return }
                isEditing = false
                // And the query, which this handler exists for and did not
                // clear — see `libraryEmptied`.
                vm.libraryEmptied()
            }
            .onAppear { voteCard = FeatureVote.initialState(findCount: results.count) }
            .onDisappear { if voteCard == .thanked { voteCard = .hidden } }
            // Best-effort: a failure leaves the row absent, which is the same
            // as a quiet week. Never an error banner — this is a nice-to-have
            // beside the user's own finds, not something they asked for.
            // `.task(id:)`, so buying from this very card re-fetches. Without
            // the id it ran once per appearance and the paywall sheet
            // dismissing in place is not an appearance, so the Pro sections
            // stayed empty until the user left the tab and came back — or for
            // the cache's full thirty minutes, whichever was longer.
            .task(id: purchaseService.isSubscribed) {
                let isPro = purchaseService.isSubscribed
                // A failed re-fetch keeps the last week rather than clearing
                // it: clearing removes the row, which pops the trending screen
                // out from under someone who just bought Pro on it.
                if let fresh = try? await TrendsAPIClient.shared.fetch(isPro: isPro) {
                    trends = fresh
                }
            }
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(purchaseService: purchaseService, trigger: paywallTrigger)
        }
        .sheet(isPresented: $showFeedback) {
            // Pushed from Settings it has a back button; in a sheet it needs
            // a way out besides the swipe.
            NavigationStack {
                FeedbackView(initialType: .featureRequest)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { showFeedback = false }
                        }
                    }
            }
        }
        .sheet(item: $wrapped) { card in
            WrappedView(wrapped: card, purchaseService: purchaseService)
        }
        .task { isTestBuild = await ThriftWrapped.isTestBuild() }
        .snapResultPresentation(item: $selectedResult) { result in
            Self.resultView(for: result, purchaseService: purchaseService) { selectedResult = nil }
                .presentationDragIndicator(.visible)
                .snapZoomDestination(id: result.id, in: zoom)
        }
        // A deep link to another tab: a sheet left up here would cover it.
        // See `SnapWorthApp.open(_:center:)`.
        .onReceive(NotificationCenter.default.publisher(for: .snapDismissForRoute)) { _ in
            showPaywall = false
            selectedResult = nil
            wrapped = nil
            showFeedback = false
        }
        .confirmationDialog(
            "Delete this find?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { result in
            Button("Delete", role: .destructive) {
                Haptics.light()
                withAnimation(.spring(duration: 0.25)) {
                    vm.delete(result, repository: repository)
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: { result in
            Text(String(localized: "\(result.itemName) will be permanently removed from your finds."))
        }
        .alert("Delete Failed", isPresented: Binding(
            get: { vm.deleteError != nil },
            set: { if !$0 { vm.deleteError = nil } }
        )) {
            Button("OK", role: .cancel) { vm.deleteError = nil }
        } message: {
            Text(vm.deleteError ?? "")
        }
    }

    /// One tap is the whole vote. "Something else" (`nil`) is counted too and
    /// opens the feedback form, so the idea is not lost.
    private func castVote(_ choice: FeatureVote?) {
        FeatureVote.record(choice)
        Haptics.light()
        withAnimation(.easeInOut(duration: 0.2)) { voteCard = .thanked }
        if choice == nil { showFeedback = true }
    }

    private func dismissVote() {
        FeatureVote.recordDismissal()
        withAnimation(.easeInOut(duration: 0.2)) { voteCard = .hidden }
    }

    /// A find reopened from My Finds. Not a scan: it sends no funnel event and
    /// offers no re-read, which would rewrite a number the user has already
    /// acted on (`ResultView.isFreshScan`).
    static func resultView(for result: ScanResult, purchaseService: any PurchaseService,
                           onDismiss: @escaping () -> Void) -> ResultView {
        ResultView(result: result, purchaseService: purchaseService, onDismiss: onDismiss)
    }
}

// MARK: - Recap Banner (notification fallback, shown in My Flips)
struct RecapBanner: View {
    let month: String
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                Image(systemName: "chart.bar.doc.horizontal")
                    .snapSymbol(20, weight: .medium)
                    .foregroundStyle(Color.snapTerracottaText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Your \(month) recap is ready"))
                        .font(.dmSans(15, weight: .semibold))
                        .foregroundStyle(Color.snapEspresso)
                    Text("See your flips for the month")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .snapSymbol(13, weight: .semibold)
                    .foregroundStyle(Color.snapWarmGray)
            }
            .padding(16)
            .background(Color.snapTerracotta.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.snapTerracotta.opacity(0.25), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Your \(month) recap is ready"))
        .accessibilityHint("Opens Insights")
        .accessibilityAddTraits(.isButton)
        // Time-sensitive banner: surface it before the rest of the list.
        .accessibilitySortPriority(100)
    }
}

// MARK: - Portfolio Banner
//
// Free users get the headline total and the item count — that is the hook, and
// gating it would remove the reason to reopen the app at all. The trend over
// time is Pro, shown blurred with an unlock prompt rather than hidden.
private struct PortfolioBanner: View {
    let totalValue: String
    let heldCount: Int
    var soldCount: Int = 0
    var insightLine: String? = nil
    var trend: [HistoryViewModel.TrendPoint] = []
    var isPro: Bool = true
    var onUnlock: () -> Void = {}

    /// "38 finds", or "0 held · 2 sold" once something has sold.
    ///
    /// The total counts only what is held (`LedgerMath.heldValue`), and this
    /// counted every row. With both finds sold the banner read "Your finds are
    /// worth $0 · 2 finds", which looks like two finds summed to nothing. The
    /// split says which finds the figure is of.
    private var countPhrase: String {
        guard soldCount > 0 else { return String(localized: "\(heldCount) finds") }
        return String(localized: "\(heldPhrase) · \(soldPhrase)")
    }

    private var heldPhrase: String {
        String(localized: "\(heldCount) held",
               comment: "Beside the My Finds total: how many finds are not sold. The total is their value.")
    }

    private var soldPhrase: String {
        String(localized: "\(soldCount) sold",
               comment: "Beside the My Finds total, after the held count: how many finds are marked sold.")
    }

    /// The headline stop's value: the total, the count, and the insight line
    /// when there is one — it is drawn inside the headline, so it is read
    /// with it. The split count is read as a list, not with its middle dot.
    private var headlineValue: String {
        let total = soldCount > 0
            ? String(localized: "\(totalValue). \(String(localized: "\(heldPhrase), \(soldPhrase)"))")
            : String(localized: "\(totalValue), from \(countPhrase)")
        guard let insightLine else { return total }
        return String(localized: "\(total). \(insightLine)",
                      comment: "VoiceOver: the portfolio total sentence, then the insight line under it.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Your finds are worth")
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(totalValue)
                        .font(.fraunces(30, weight: .bold))
                        .foregroundStyle(Color.snapSageText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(verbatim: "·")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                    Text(countPhrase)
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                }

                // At most one line, and only when there is something to act on —
                // see HistoryViewModel.insightLine.
                if let insightLine {
                    Text(insightLine)
                        .font(.snapCaption.weight(.medium))
                        .foregroundStyle(Color.snapTerracottaText)
                        .padding(.top, 2)
                }
            }
            // The screen's headline figure: one stop, read before the grid.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your finds are worth")
            .accessibilityValue(headlineValue)
            .accessibilityAddTraits(.isSummaryElement)

            // Extracted: inlining this pushed the banner past what the
            // SwiftUI type-checker will infer in reasonable time.
            //
            // Outside the headline's `.ignore` on purpose. That modifier used
            // to sit on the whole banner — from before the trend and the
            // insight line existed — and swallowed both: the unlock button
            // below is the only way into the `.portfolioTrend` paywall, and
            // under VoiceOver it did not exist.
            TrendStrip(trend: trend, isPro: isPro, onUnlock: onUnlock)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.snapSage.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.snapSage.opacity(0.2), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(90)
    }
}

// MARK: - No search results
private struct NoSearchResultsView: View {
    let query: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .snapSymbol(48, weight: .light)
                .foregroundStyle(Color.snapBorder)
                .accessibilityHidden(true)

            Text(String(localized: "No results for “\(query)”"))
                .font(.fraunces(20, weight: .bold, relativeTo: .title3))
                .foregroundStyle(Color.snapEspresso)

            Text("Try a different item name or brand.")
                .font(.snapBody)
                .foregroundStyle(Color.snapWarmGray)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Empty state
private struct EmptyFindsView: View {
    var body: some View {
        VStack(spacing: 16) {
            TagMascot(mood: .happy, height: 112)

            Text("No finds yet")
                .font(.fraunces(20, weight: .bold, relativeTo: .title3))
                .foregroundStyle(Color.snapEspresso)

            Text("Scan your first thrift item to see its resale value here.")
                .font(.snapBody)
                .foregroundStyle(Color.snapWarmGray)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button("Start scanning") {
                NotificationCenter.default.post(name: .snapSwitchToScan, object: nil)
            }
            .font(.dmSans(15, weight: .semibold, relativeTo: .subheadline))
            .foregroundStyle(Color.snapOnAccent)
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .background(Color.snapTerracottaFill)
            .clipShape(Capsule())
            .buttonStyle(PressableButtonStyle())
            .snapHitTarget()
            .padding(.top, 4)
            .accessibilityHint("Switches to the camera to scan your first item")
        }
    }
}


// MARK: - Trend strip (Pro)
private struct TrendStrip: View {
    let trend: [HistoryViewModel.TrendPoint]
    let isPro: Bool
    let onUnlock: () -> Void

    var body: some View {
        // Two points minimum: one scan is not a trend.
        if trend.count >= 2 {
            ZStack {
                Sparkline(points: trend)
                    .stroke(Color.snapSage, style: StrokeStyle(
                        lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(height: 28)
                    .blur(radius: isPro ? 0 : 5)
                    // What the line shows, in words: where it starts and where
                    // it ends. A bare shape gives a Pro user nothing for the
                    // feature they pay for.
                    .accessibilityElement()
                    .accessibilityLabel("Value history")
                    .accessibilityValue(HistoryViewModel.trendSummary(trend) ?? "")
                    // Hidden from VoiceOver when blurred: announcing a shape
                    // the user cannot see is noise, and the unlock button
                    // carries the actionable information instead.
                    .accessibilityHidden(!isPro)

                if !isPro { unlockButton }
            }
        }
    }

    private var unlockButton: some View {
        Button(action: onUnlock) {
            Label("Unlock value history", systemImage: "lock.fill")
                .font(.snapCaption.weight(.semibold))
                .foregroundStyle(Color.snapSageText)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.snapCard))
                .overlay(Capsule().strokeBorder(
                    Color.snapSage.opacity(0.35), lineWidth: 1))
        }
        .snapHitTarget()
        .accessibilityLabel("Unlock value history")
        .accessibilityHint("Shows how your portfolio has changed over time. Requires SnapWorth Pro.")
    }
}

// MARK: - Sparkline
//
// Hand-rolled rather than Swift Charts: this is one unlabelled line inside a
// summary card, and Charts brings axes, scales and gesture handling that would
// all have to be turned off again. Fifteen lines of Path is the smaller thing.
private struct Sparkline: Shape {
    let points: [HistoryViewModel.TrendPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard points.count >= 2 else { return path }

        let values = points.map { NSDecimalNumber(decimal: $0.total).doubleValue }
        let minV = values.min() ?? 0
        let maxV = values.max() ?? 0
        // A flat portfolio still deserves a line rather than a divide-by-zero:
        // draw it through the middle.
        let span = maxV - minV
        let normalise: (Double) -> Double = { span > 0 ? ($0 - minV) / span : 0.5 }

        for (i, value) in values.enumerated() {
            let x = rect.minX + rect.width * (Double(i) / Double(values.count - 1))
            let y = rect.maxY - rect.height * normalise(value)
            let point = CGPoint(x: x, y: y)
            i == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        return path
    }
}


// ═══════════════════════════════════════════════════════════════════
// MARK: - Trending at the thrift (#96)
// ═══════════════════════════════════════════════════════════════════

/// What everyone scanned this week. The category and brand rows are
/// aggregates the server floors before sending; the notable finds are single
/// items, held back until three different devices have scanned one, which is
/// why the server sends only their brand, category and range.
///
/// Free sees the counts and which way each moved; Pro also sees the average
/// estimate per category and the week's notable finds. Absent entirely when
/// the week was too quiet to say anything, rather than an empty heading.
struct TrendingCard: View {
    let trends: Trends
    let isPro: Bool
    var onUnlock: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Trending at the thrift")
                    .snapSectionHeader()
                Spacer()
                Text(String(localized: "\(trends.scans) scans this week"))
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
            }

            if !trends.categories.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(trends.categories) { row in
                        categoryRow(row)
                    }
                }
            }

            if !trends.brands.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Most-scanned brands")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                    Text(trends.brands.map(\.name).joined(separator: " · "))
                        .font(.dmSans(15, weight: .semibold))
                        .foregroundStyle(Color.snapEspresso)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if isPro {
                // Deduped — see `distinctNotableFinds`. A find's id is its
                // brand and rounded range, so the same brand at the same range
                // is one row however many scans or days it came from.
                let notable = trends.distinctNotableFinds
                if !notable.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Notable finds")
                            .font(.snapCaption)
                            .foregroundStyle(Color.snapWarmGray)
                        ForEach(notable.prefix(3)) { find in
                            HStack(spacing: 8) {
                                Text(ScanCategory(normalizing: find.category).emoji)
                                    .accessibilityHidden(true)
                                Text(find.name)
                                    .font(.snapBody)
                                    .foregroundStyle(Color.snapEspresso)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(Self.money(find.low))–\(Self.money(find.high))")
                                    .font(.dmSans(14, weight: .semibold))
                                    .foregroundStyle(Color.snapSageText)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            } else {
                Button(action: onUnlock) {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill")
                            .snapSymbol(13, weight: .semibold)
                            .accessibilityHidden(true)
                        Text("See average prices and the week's best finds")
                            .font(.dmSans(14, weight: .semibold))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(Color.snapTerracottaText)
                }
                .buttonStyle(.plain)
                .snapHitTarget()
                .accessibilityHint("Opens subscription options")
            }

            Text("Anonymous data from everyone using SnapWorth. AI estimates.")
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func categoryRow(_ row: TrendRow) -> some View {
        HStack(spacing: 10) {
            // The server's token, worded — it used to be printed capitalised,
            // so "Clothing" sat in English under a translated heading.
            let category = ScanCategory(normalizing: row.name)
            Text(category.emoji)
                .accessibilityHidden(true)
            Text(category.label)
                .font(.snapBody)
                .foregroundStyle(Color.snapEspresso)
            if let average = row.averageEstimate, isPro {
                Text(String(localized: "avg \(Self.money(average))"))
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
            }
            Spacer(minLength: 4)
            Text("\(row.count)")
                .font(.dmSans(15, weight: .semibold))
                .foregroundStyle(Color.snapEspresso)
            if let change = row.changePct {
                // An arrow and a number, so not localized text: verbatim, with the
                // percentage from the system. Hand-built "\(change)%" drops the
                // non-breaking space ro, es and de put before the sign ("12 %").
                Text(verbatim: change > 0 ? "▲" + change.formatted(.percent)
                     : change < 0 ? "▼" + (-change).formatted(.percent) : "＝")
                    .font(.snapCaption.bold())
                    .foregroundStyle(change > 0 ? Color.snapSageText
                                     : change < 0 ? Color.snapTerracottaText : Color.snapWarmGray)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.rowLabel(row, isPro: isPro))
    }

    /// One spoken sentence per row — "clothing, 54 scans, up 18 percent" —
    /// rather than five fragments VoiceOver reads out of context.
    static func rowLabel(_ row: TrendRow, isPro: Bool) -> String {
        // The count is inflected on its own and then placed in the sentence: a
        // plural key agrees with one number, and this sentence has a category
        // name beside it.
        let scans = String(localized: "\(row.count) scans")
        let category = ScanCategory(normalizing: row.name).label
        var parts = [String(localized: "\(category), \(scans)")]
        if let average = row.averageEstimate, isPro {
            parts.append(String(localized: "average estimate \(money(average))"))
        }
        if let change = row.changePct {
            parts.append(change > 0 ? String(localized: "up \(change) percent")
                         : change < 0 ? String(localized: "down \(-change) percent")
                         : String(localized: "unchanged"))
        }
        return parts.joined(separator: ", ")
    }

    static func money(_ value: Double) -> String {
        NumberFormatter.snapCurrency.string(from: NSNumber(value: value)) ?? "$\(Int(value))"
    }
}

/// The My Finds row that opens the trending screen.
private struct TrendingRow: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .snapSymbol(16, weight: .medium)
                .foregroundStyle(Color.snapTerracottaText)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text("Trending at the thrift this week")
                .font(.snapBody)
                .foregroundStyle(Color.snapEspresso)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .snapSymbol(13, weight: .semibold)
                .foregroundStyle(Color.snapWarmGray)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows what everyone scanned this week")
    }
}

/// `TrendingCard`, pushed from My Finds.
private struct TrendingScreen: View {
    let trends: Trends
    let isPro: Bool
    let onUnlock: () -> Void

    var body: some View {
        ScrollView {
            TrendingCard(trends: trends, isPro: isPro, onUnlock: onUnlock)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
        .background(Color.snapBackground)
        .navigationTitle("Trending at the thrift")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Search tab (iOS 26)

/// The tab bar's search tab on iOS 26, where the field sits at the bottom of
/// the screen as it does in Apple's own apps. Searches the same fields as the
/// My Finds filter (`HistoryViewModel.filtered`), and opens a find the same
/// way, so the two cannot disagree about what matches.
@available(iOS 26, *)
struct FindsSearchView: View {
    let purchaseService: any PurchaseService

    @Query(sort: \ScanResult.timestamp, order: .reverse) private var results: [ScanResult]
    @State private var vm = HistoryViewModel()
    @State private var selectedResult: ScanResult?
    @Namespace private var zoom

    var body: some View {
        NavigationStack {
            let shown = vm.filtered(results)
            List(shown) { result in
                Button { selectedResult = result } label: {
                    HStack(spacing: 12) {
                        FlipThumbnail(imageData: result.imageData)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.itemName)
                                .font(.dmSans(15, weight: .semibold))
                                .foregroundStyle(Color.snapEspresso)
                                .lineLimit(2)
                            if !result.brand.isEmpty {
                                Text(result.brand)
                                    .font(.snapCaption)
                                    .foregroundStyle(Color.snapWarmGray)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 8)
                        Text(result.formattedRange)
                            .font(.fraunces(15, weight: .bold))
                            .foregroundStyle(Color.snapSageText)
                            .lineLimit(1)
                    }
                    .contentShape(Rectangle())
                    .snapZoomSource(id: result.id, in: zoom, cornerRadius: 12)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(String(localized:
                    "\(result.itemName), estimated \(result.formattedRange)"))
                .accessibilityHint("Opens this find")
                .accessibilityAddTraits(.isButton)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.snapBackground)
            .overlay {
                if results.isEmpty {
                    EmptyFindsView()
                } else if shown.isEmpty {
                    NoSearchResultsView(query: vm.searchText)
                }
            }
            .navigationTitle("Search finds")
            .searchable(text: $vm.searchText, prompt: "Search finds…")
        }
        .snapResultPresentation(item: $selectedResult) { result in
            HistoryView.resultView(for: result, purchaseService: purchaseService) {
                selectedResult = nil
            }
            .presentationDragIndicator(.visible)
            .snapZoomDestination(id: result.id, in: zoom)
        }
        // A deep link to another tab: a sheet left up here would cover it.
        .onReceive(NotificationCenter.default.publisher(for: .snapDismissForRoute)) { _ in
            selectedResult = nil
        }
    }
}

// MARK: - Feature vote

/// "What should SnapWorth add next?" — one card in My Finds, one tap to answer.
///
/// Asked here and not over a scan: My Finds is where someone already using
/// the app looks back at what they have, nothing is interrupted, and the
/// result screen stays as it is while 1.8.3's first-result card is measured.
/// Offered once per round, from the first find, and gone for good after an
/// answer or the close button.
///
/// It was the third find. The free tier is one scan a day and day-7
/// retention is a few percent, so almost nobody ever reached three: two
/// weeks after 1.8.3 the round held one vote, the owner's test.
enum FeatureVote: String, CaseIterable, Identifiable {
    case soldPrices = "sold_prices"
    case shipping
    case ebayPost = "ebay_post"
    case barcode

    var id: String { rawValue }

    /// Bump to ask again with new options; each round is counted apart on
    /// the server (`opsstats.FEATURE_VOTE_ROUND`), and the two must match.
    static let round = "2026-11"
    /// The wire value for "Something else".
    static let otherChoice = "other"
    static let minimumFinds = 1
    static var answeredKey: String { "feature_vote_\(round)_answered" }

    enum CardState: Equatable { case offered, thanked, hidden }

    /// What the card offers. Barcode scanning (1.10) and shipping in profit
    /// (1.10) shipped during this round, so asking for them again counted
    /// votes for features people already had. They stay cases so the round's
    /// wire values are unchanged; the next round drops them.
    static let offered: [FeatureVote] = [.soldPrices, .ebayPost]

    static func initialState(findCount: Int, defaults: UserDefaults = .standard) -> CardState {
        guard findCount >= minimumFinds, !defaults.bool(forKey: answeredKey) else { return .hidden }
        return .offered
    }

    static func record(_ choice: FeatureVote?, defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: answeredKey)
        let wire = choice?.rawValue ?? otherChoice
        Analytics.shared.track(.featureVoted(choice: wire))
        FeatureVoteClient.report(choice: wire, round: round)
    }

    static func recordDismissal(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: answeredKey)
        Analytics.shared.track(.featureVoteDismissed)
    }

    var label: String {
        switch self {
        case .soldPrices: return String(localized: "Real sold prices next to my estimate")
        case .shipping:   return String(localized: "Shipping costs in my profit")
        case .ebayPost:   return String(localized: "Post my listing straight to eBay")
        case .barcode:    return String(localized: "Scan barcodes on books, games and DVDs")
        }
    }

    var icon: String {
        switch self {
        case .soldPrices: return "chart.line.uptrend.xyaxis"
        case .shipping:   return "shippingbox"
        case .ebayPost:   return "paperplane"
        case .barcode:    return "barcode.viewfinder"
        }
    }
}

/// The card, its thank-you line, or nothing.
private struct FeatureVoteSlot: View {
    let state: FeatureVote.CardState
    let onVote: (FeatureVote?) -> Void
    let onDismiss: () -> Void

    var body: some View {
        switch state {
        case .hidden:
            EmptyView()
        case .thanked:
            Label("Thanks — your vote is in.", systemImage: "checkmark.circle.fill")
                .font(.snapCaption)
                .foregroundStyle(Color.snapSageText)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .offered:
            FeatureVoteCard(onVote: onVote, onDismiss: onDismiss)
        }
    }
}

private struct FeatureVoteCard: View {
    let onVote: (FeatureVote?) -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("What should SnapWorth add next?")
                        .font(.dmSans(15, weight: .semibold))
                        .foregroundStyle(Color.snapEspresso)
                        .accessibilityAddTraits(.isHeader)
                    Text("One tap. It decides what gets built.")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .snapSymbol(13, weight: .semibold)
                        .foregroundStyle(Color.snapWarmGray)
                }
                .buttonStyle(.plain)
                .snapHitTarget()
                .accessibilityLabel("Not now")
                .accessibilityHint("Hides this question for good")
            }

            ForEach(FeatureVote.offered) { choice in
                optionRow(choice.label, icon: choice.icon) { onVote(choice) }
            }
            optionRow(String(localized: "Something else…"), icon: "ellipsis.bubble") { onVote(nil) }
        }
        .padding(12)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.snapBorder, lineWidth: 1)
        )
    }

    private func optionRow(_ label: String, icon: String,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .snapSymbol(15, weight: .medium)
                    .foregroundStyle(Color.snapTerracottaText)
                    .frame(width: 22)
                Text(label)
                    .font(.snapBody)
                    .foregroundStyle(Color.snapEspresso)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Color.snapTerracotta.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Votes for this, once")
    }
}
