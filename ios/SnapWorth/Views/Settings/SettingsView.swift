import SwiftUI
import SwiftData
import StoreKit

struct SettingsView: View {
    let purchaseService: any PurchaseService
    /// The entitlement, as a value.
    ///
    /// Reading `purchaseService.isSubscribed` in the body looked equivalent and
    /// was not: the service is a plain `let`, so SwiftUI had no dependency on
    /// it and this body re-ran only when Settings' own state changed. Buying
    /// Pro on the Scan tab left this card reading "Free Plan · Upgrade" for a
    /// paying subscriber; a lapse left it reading "Pro · Active".
    let isPro: Bool
    @Environment(\.modelContext) private var modelContext
    @Query private var results: [ScanResult]
    @State private var vm = SettingsViewModel()
    @State private var showPaywall = false
    @State private var showDeleteAlert = false
    /// Referrals (#97). `.disabled` until the server says otherwise, so the
    /// row simply does not exist while the feature is off.
    @State private var referral = ReferralStatus.disabled
    @State private var showInvite = false
    /// Apple's own offer-code sheet: creator, promo and win-back codes made
    /// in App Store Connect. Redeeming outside the app works too, but only
    /// from the App Store's account page, which nobody finds.
    @State private var showRedeemCode = false
    /// The Free vs Pro table, and this version's release notes, on request.
    @State private var showComparison = false
    @State private var showWhatsNew = false
    @AppStorage(Analytics.enabledKey) private var analyticsEnabled = true
    @AppStorage(SaleSharing.enabledKey) private var shareSalePrices = false
    @AppStorage(SaleSharing.askedKey) private var askedAboutSales = false
    /// The install's sharing token, which exists once anything has been
    /// shared and goes when it is all deleted. Read through `@AppStorage`
    /// rather than `SaleSharing.shared.hasShared`, a plain computed property
    /// SwiftUI cannot observe: the row stayed hidden after a first share
    /// until something else redrew Settings, and stayed after a delete.
    @AppStorage(SaleSharing.tokenKey) private var sharingToken: String?
    @State private var showDeleteSharedAlert = false
    @State private var sharedSalesMessage: String?
    @State private var showDeleteServerDataAlert = false
    @State private var serverDataMessage: String?
    @State private var isDeletingServerData = false
    @AppStorage(Haptics.preferenceKey) private var hapticsEnabled = true
    @AppStorage(GuessFirst.key) private var guessFirst = GuessFirst.defaultOn
    @AppStorage(TagTip.preferenceKey) private var tagTipsOn = true

    /// Shared sales first, by the install's own token, which the server
    /// cannot find any other way; then everything kept under this device.
    private func deleteServerData() async {
        isDeletingServerData = true
        defer { isDeletingServerData = false }
        do {
            try await SaleSharing.shared.deleteAll()
            let outcome = try await ServerDataClient.shared.deleteAll()
            serverDataMessage = outcome.subscriptionKept
                ? String(localized: "Your server data was deleted. Your subscription's record is kept while it's active, so Pro keeps working.")
                : String(localized: "Your server data was deleted.")
        } catch {
            serverDataMessage = String(localized: "Couldn't delete your server data right now. Try again later.")
        }
    }

    /// Marketing version read from the bundle so it never goes stale.
    private static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    var body: some View {
        NavigationStack {
            List {
                // ── Subscription card ──────────────────────────────────────
                Section {
                    SubscriptionCard(
                        isSubscribed: isPro,
                        onUpgrade: { showPaywall = true }
                    )
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                // ── Account ────────────────────────────────────────────────
                Section("Account") {
                    if !isPro {
                        SettingsRow(icon: "rectangle.split.2x1", label: "Compare Free and Pro") {
                            showComparison = true
                        }
                    }
                    if isPro {
                        SettingsRow(icon: "creditcard", label: "Manage subscription") {
                            vm.openURL("https://apps.apple.com/account/subscriptions")
                        }
                    }
                    SettingsRow(icon: "arrow.clockwise", label: "Restore purchases",
                                isBusy: vm.isRestoring) {
                        Task { await vm.restorePurchases(service: purchaseService) }
                    }
                    SettingsRow(icon: "ticket", label: "Redeem a code") {
                        Analytics.shared.track(.offerCodeSheetOpened)
                        showRedeemCode = true
                    }
                    if referral.enabled {
                        SettingsRow(icon: "gift", label: "Invite a friend") { showInvite = true }
                    }
                }

                // ── Notifications ──────────────────────────────────────────
                Section("Notifications") {
                    NavigationLink {
                        NotificationSettingsView(isPro: isPro)
                    } label: {
                        SettingsRowLabel(icon: "bell", label: "Notifications")
                    }
                }

                // ── Legal ──────────────────────────────────────────────────
                Section("Legal") {
                    NavigationLink {
                        PrivacyPolicyView()
                    } label: {
                        SettingsRowLabel(icon: "lock.shield", label: "Privacy Policy")
                    }
                    NavigationLink {
                        TermsOfServiceView()
                    } label: {
                        SettingsRowLabel(icon: "doc.text", label: "Terms of Service")
                    }
                }

                // ── Support ────────────────────────────────────────────────
                Section("Support") {
                    if WhatsNew.release(for: WhatsNew.currentVersion) != nil {
                        SettingsRow(icon: "sparkles", label: "What's New") { showWhatsNew = true }
                    }
                    NavigationLink {
                        FeedbackView(initialType: .featureRequest)
                    } label: {
                        SettingsRowLabel(icon: "lightbulb", label: "Suggest a feature")
                    }
                    NavigationLink {
                        FeedbackView(initialType: .bugReport)
                    } label: {
                        SettingsRowLabel(icon: "ant", label: "Report a bug")
                    }
                    SettingsRow(icon: "star", label: "Rate SnapWorth") {
                        // A deep link, not the system review prompt.
                        //
                        // That API asks the system to *maybe* show a prompt: it
                        // is rate-limited to roughly three per year per app and
                        // ignored otherwise, with no error and no callback, and
                        // Apple's own guidance is not to call it from a user
                        // action for exactly this reason. `ReviewPrompt` already
                        // spends the quota automatically, after a revealed
                        // estimate once three scans are in — so for every engaged user,
                        // which is the only kind who goes looking for this row,
                        // tapping it did nothing at all. Twice.
                        vm.rateApp()
                    }
                }

                // ── Data ───────────────────────────────────────────────────
                //
                // Offered only when there is something to clear. On a fresh
                // install the destructive row was still there, reading "This
                // will permanently delete all 0 saved scans." — and confirming
                // it ran a delete of nothing that still cancelled every ledger
                // notification and rewrote the widget and Live Activity blobs.
                if !results.isEmpty {
                    Section("Data") {
                        SettingsRow(icon: "trash", label: "Clear scan history", destructive: true) {
                            showDeleteAlert = true
                        }
                    }
                }

                // ── Feel ───────────────────────────────────────────────────
                Section {
                    if UIApplication.shared.supportsAlternateIcons {
                        NavigationLink {
                            AppIconPickerView(source: "settings")
                        } label: {
                            SettingsRowLabel(icon: "app.badge", label: "App icon")
                        }
                    }

                    Toggle(isOn: $hapticsEnabled) {
                        HStack(spacing: 14) {
                            Image(systemName: "hand.tap")
                                .snapSymbol(16, weight: .medium)
                                .foregroundStyle(Color.snapTerracottaText)
                                .frame(minWidth: 24)
                                .accessibilityHidden(true)
                            Text("Haptic feedback")
                                .font(.snapBody)
                                .foregroundStyle(Color.snapEspresso)
                        }
                        .frame(minHeight: 44)
                    }
                    .tint(Color.snapTerracotta)
                    .accessibilityLabel("Haptic feedback")
                    .accessibilityHint("Turns off the taps you feel when scanning and selecting")
                    .onChange(of: hapticsEnabled) { _, enabled in
                        // Fire once on enable so the change is felt, not just read.
                        if enabled { Haptics.selection() }
                    }

                    Toggle(isOn: $guessFirst) {
                        HStack(spacing: 14) {
                            Image(systemName: "questionmark.circle")
                                .snapSymbol(16, weight: .medium)
                                .foregroundStyle(Color.snapTerracottaText)
                                .frame(minWidth: 24)
                                .accessibilityHidden(true)
                            Text("Guess before the estimate")
                                .font(.snapBody)
                                .foregroundStyle(Color.snapEspresso)
                        }
                        .frame(minHeight: 44)
                    }
                    .tint(Color.snapTerracotta)
                    .accessibilityLabel("Guess before the estimate")
                    .accessibilityHint("When on, each result opens with the price covered until you tap Reveal")

                    Toggle(isOn: $tagTipsOn) {
                        HStack(spacing: 14) {
                            Image(systemName: "lightbulb")
                                .snapSymbol(16, weight: .medium)
                                .foregroundStyle(Color.snapTerracottaText)
                                .frame(minWidth: 24)
                                .accessibilityHidden(true)
                            Text("Tag's tips")
                                .font(.snapBody)
                                .foregroundStyle(Color.snapEspresso)
                        }
                        .frame(minHeight: 44)
                    }
                    .tint(Color.snapTerracotta)
                    .accessibilityLabel("Tag's tips")
                    .accessibilityHint("Shows Tag's pricing and listing advice on each result")
                } header: {
                    Text("Feel")
                } footer: {
                    Text("Guess before the estimate covers the price on every new result until you tap Reveal. Turn it off to see the number straight away.")
                }

                // ── Privacy ────────────────────────────────────────────────
                Section {
                    Toggle(isOn: $analyticsEnabled) {
                        HStack(spacing: 14) {
                            Image(systemName: "chart.bar")
                                .snapSymbol(16, weight: .medium)
                                .foregroundStyle(Color.snapTerracottaText)
                                .frame(minWidth: 24)
                                .accessibilityHidden(true)
                            Text("Share anonymous analytics")
                                .font(.snapBody)
                                .foregroundStyle(Color.snapEspresso)
                        }
                        .frame(minHeight: 44)
                    }
                    .tint(Color.snapTerracotta)
                    // `@AppStorage` writes the key directly, so it never goes
                    // through `Analytics.isEnabled`'s setter and the SDK was
                    // never told to stop. Custom events did stop; the SDK's own
                    // session and install signals, which carry an identifier,
                    // did not — so turning this off left them flowing.
                    .onChange(of: analyticsEnabled) { _, _ in
                        Analytics.shared.syncBackendToPersistedFlag()
                    }
                    .accessibilityLabel("Share anonymous analytics")
                    .accessibilityHint("Anonymous usage only — never your photos, item names, or prices")

                    // Shared sale outcomes (#224): off by default.
                    Toggle(isOn: $shareSalePrices) {
                        HStack(spacing: 14) {
                            Image(systemName: "tag")
                                .snapSymbol(16, weight: .medium)
                                .foregroundStyle(Color.snapTerracottaText)
                                .frame(minWidth: 24)
                                .accessibilityHidden(true)
                            Text("Share sale prices to improve estimates")
                                .font(.snapBody)
                                .foregroundStyle(Color.snapEspresso)
                        }
                        .frame(minHeight: 44)
                    }
                    .tint(Color.snapTerracotta)
                    // Choosing here answers the one-time card too.
                    .onChange(of: shareSalePrices) { _, _ in askedAboutSales = true }
                    .accessibilityLabel("Share sale prices to improve estimates")

                    if sharingToken != nil {
                        SettingsRow(icon: "trash", label: "Delete my shared sales", destructive: true) {
                            showDeleteSharedAlert = true
                        }
                    }

                    SettingsRow(icon: "server.rack", label: "Delete my server data",
                                destructive: true, isBusy: isDeletingServerData) {
                        showDeleteServerDataAlert = true
                    }
                } header: {
                    Text("Privacy")
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Helps us improve SnapWorth. Anonymous usage only — never your photos, item names, or prices.")
                        Text(SaleSharingCopy.explanation)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }

                // App version
                Section {
                    HStack {
                        Spacer()
                        Text("SnapWorth · v\(Self.appVersion)")
                            .font(.snapCaption)
                            .foregroundStyle(Color.snapWarmGray)
                        Spacer()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("SnapWorth version \(Self.appVersion)")
                }
                .listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
            .background(Color.snapBackground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(purchaseService: purchaseService, trigger: .settings)
        }
        // The entitlement arrives through `Transaction.updates` like any purchase;
        // this only saves waiting for it when the sheet closes.
        .offerCodeRedemption(isPresented: $showRedeemCode) { result in
            if case .success = result {
                Task { await purchaseService.refreshEntitlements() }
            }
        }
        .sheet(isPresented: $showComparison) {
            PlanComparisonView(purchaseService: purchaseService, source: .settings)
        }
        .sheet(isPresented: $showWhatsNew) {
            if let release = WhatsNew.release(for: WhatsNew.currentVersion) {
                WhatsNewView(release: release, purchaseService: purchaseService, isPro: isPro)
            }
        }
        .sheet(isPresented: $showInvite) {
            InviteFriendView(status: referral)
        }
        // A deep link to another tab: a sheet left up here would cover it.
        // See `SnapWorthApp.open(_:center:)`.
        .onReceive(NotificationCenter.default.publisher(for: .snapDismissForRoute)) { _ in
            showPaywall = false
            showInvite = false
            showComparison = false
            showWhatsNew = false
        }
        .task { referral = await ReferralAPIClient.shared.status() }
        .alert(vm.noticeTitle, isPresented: $vm.showNotice) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(vm.noticeMessage)
        }
        .alert("Delete your shared sales?", isPresented: $showDeleteSharedAlert) {
            Button("Delete", role: .destructive) {
                Task {
                    do {
                        try await SaleSharing.shared.deleteAll()
                        sharedSalesMessage = String(localized: "Your shared sales were deleted, and sharing is turned off.")
                    } catch {
                        sharedSalesMessage = String(localized: "Couldn't delete them right now. Try again later.")
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every sale price you've shared from this iPhone is deleted from SnapWorth's server, and sharing is turned off.")
        }
        .alert(sharedSalesMessage ?? "", isPresented: Binding(
            get: { sharedSalesMessage != nil },
            set: { if !$0 { sharedSalesMessage = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .alert("Delete your server data?", isPresented: $showDeleteServerDataAlert) {
            Button("Delete", role: .destructive) {
                Task { await deleteServerData() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("SnapWorth's server deletes what it keeps about this iPhone, including any sale prices you shared. Your scan history on this iPhone stays. What stops free scans from being claimed twice is kept, as the Privacy Policy explains.")
        }
        .alert(serverDataMessage ?? "", isPresented: Binding(
            get: { serverDataMessage != nil },
            set: { if !$0 { serverDataMessage = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .alert("Clear history?", isPresented: $showDeleteAlert) {
            Button("Delete all", role: .destructive) {
                do {
                    try ScanRepository(context: modelContext).deleteAll(results)
                } catch {
                    // Titled for what actually failed. This reused the restore
                    // alert's state, so a storage error arrived under the
                    // heading "Restore purchases" — telling the user their
                    // purchases could not be restored when what failed was
                    // deleting their scans.
                    vm.report(String(localized: "Couldn't clear history"),
                              AppError.from(error).errorDescription ?? "")
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(SettingsViewModel.clearHistoryMessage(count: results.count))
        }
    }
}

// MARK: - Subscription Card
private struct SubscriptionCard: View {
    let isSubscribed: Bool

    /// Derived, not typed out. This row read "3 free scans a day" for six weeks
    /// against a compiled-in allowance of 1 — true only on the welcome day the
    /// server grants extra, wrong every day after it.
    static var freeAllowanceText: String {
        String(localized: "\(Config.freeScansAllowed) free scans a day")
    }
    let onUpgrade: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: isSubscribed ? "crown.fill" : "crown")
                .snapSymbol(24)
                .contentTransition(.symbolEffect(.replace))
                .snapBounce(on: isSubscribed)
                .foregroundStyle(Color.snapAmber)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(isSubscribed
                     ? String(localized: "SnapWorth Pro")
                     : String(localized: "Free Plan"))
                    .font(.dmSans(16, weight: .semibold, relativeTo: .body))
                    .foregroundStyle(Color.snapEspresso)
                Text(isSubscribed
                     ? String(localized: "Unlimited scans · Active")
                     : String(localized: "\(Self.freeAllowanceText) · Upgrade for unlimited")
                )
                .font(.snapCaption)
                .foregroundStyle(Color.snapWarmGray)
                .fixedSize(horizontal: false, vertical: true)
            }
            // Status is one stop; the Upgrade button stays separately focusable.
            .accessibilityElement(children: .combine)
            .accessibilityLabel(isSubscribed
                ? String(localized: "SnapWorth Pro")
                : String(localized: "Free Plan"))
            .accessibilityValue(isSubscribed
                ? String(localized: "Unlimited scans, active")
                : Self.freeAllowanceText)

            Spacer()

            if !isSubscribed {
                Button("Upgrade", action: onUpgrade)
                    .font(.dmSans(13, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(Color.snapOnAccent)
                    // Without these the surrounding text squeezes the button
                    // at accessibility sizes and "Upgrade" breaks mid-word.
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.snapTerracottaFill)
                    .clipShape(Capsule())
                    .snapHitTarget()
                    .layoutPriority(1)
                    .accessibilityHint("Opens subscription options for unlimited scans")
            }
        }
        .padding(16)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        // Vertical only. The row already sits inside the list's own side
        // margin, so a horizontal 16 here inset the card 16pt more than every
        // section under it: two left edges on the first screen of Settings.
        .padding(.vertical, 8)
    }
}

// MARK: - Settings Row Label (used inside NavigationLink — no extra chevron)
private struct SettingsRowLabel: View {
    let icon: String
    let label: LocalizedStringKey

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .snapSymbol(16, weight: .medium)
                .foregroundStyle(Color.snapTerracottaText)
                .frame(minWidth: 24)
                // Icon repeats the adjacent text; announcing it adds noise.
                .accessibilityHidden(true)

            Text(label)
                .font(.snapBody)
                .foregroundStyle(Color.snapEspresso)
        }
        .frame(minHeight: 44)
    }
}

// MARK: - Settings Row
private struct SettingsRow: View {
    let icon: String
    let label: LocalizedStringKey
    var destructive: Bool = false
    /// Work is running behind this row. Nothing here had a busy state, so
    /// "Restore purchases" — which can sit on `AppStore.sync()` for seconds
    /// with a system sign-in sheet over it — read as a button that did nothing.
    var isBusy: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .snapSymbol(16, weight: .medium)
                    .foregroundStyle(destructive ? Color.red : Color.snapTerracottaText)
                    .frame(minWidth: 24)
                    .accessibilityHidden(true)

                Text(label)
                    .font(.snapBody)
                    .foregroundStyle(destructive ? Color.red : Color.snapEspresso)

                Spacer()

                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .frame(minHeight: 44)
        }
        .disabled(isBusy)
        // SwiftUI has no destructive accessibility trait (unlike UIKit), and
        // red text conveys nothing to VoiceOver — so the warning goes in the
        // hint, where it is spoken before the user activates the control.
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(destructive ? String(localized: "This cannot be undone") : "")
        // The spinner is `accessibilityHidden` by default and the row is
        // disabled, which VoiceOver announces as "dimmed" — true but not
        // informative. This says which of the two it is.
        .accessibilityValue(isBusy ? String(localized: "In progress") : "")
    }
}
