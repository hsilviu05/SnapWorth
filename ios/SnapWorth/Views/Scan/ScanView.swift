import SwiftUI
import PhotosUI
import SwiftData
import AVFoundation
import Vision
import VisionKit
import os

struct ScanView: View {
    let purchaseService: any PurchaseService

    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var hSizeClass
    @StateObject private var cameraManager = CameraManager()
    @State private var vm = ScanViewModel()
    @State private var showResult = false
    @State private var showNotifPriming = false
    @State private var showThriftFlip = false
    /// The result sheet was closed by a deep link to another tab — see the
    /// `.snapDismissForRoute` handler.
    @State private var dismissedForRoute = false

    /// Haul mode (#93). The session is the process's one — see
    /// `HaulSession.live` — created on first appearance and held here so the
    /// mode switcher can show what is still waiting from an earlier haul.
    @State private var haul: HaulSession?
    @State private var showHaul = false
    /// Rack scan (#89), and the item its "Scan this one" sent the user to.
    @State private var showRack = false
    /// The daily guess-the-price game (#411).
    @State private var showDailyGuess = false
    @State private var rackTarget: RackCandidate?
    /// "Type it instead", and what has been typed. The text is kept here, not
    /// in the sheet, so a paywall in between does not make anyone type it again.
    @State private var showTypeIt = false
    @State private var typedDescription = ""
    /// Sent from the sheet, scanned once it has finished closing: a paywall
    /// raised while a sheet is still going away is dropped by SwiftUI.
    @State private var typedAwaitingScan: String?
    /// A photo picked in the Type it sheet, scanned once the sheet is gone.
    @State private var photoAwaitingScan: PhotosPickerItem?
    /// Set by onboarding's "Type it instead" (#408) and cleared here on first
    /// appearance, so the sheet opens once and never on a later launch.
    static let opensTypeItKey = "opensTypeItAfterOnboarding"
    @AppStorage(ScanView.opensTypeItKey) private var opensTypeItAfterOnboarding = false
    /// The camera permission request held back while that sheet is up, so the
    /// system alert does not land on top of someone typing. Made once it closes.
    @State private var cameraSetupDeferred = false

    /// The Extra photos switch (1.9.2), in More ways to scan since 1.12.0 —
    /// see `ScanMoreSheet.extraPhotosRow`.
    static let extraPhotosKey = "scanExtraPhotosOn"
    @AppStorage(ScanView.extraPhotosKey) private var extraPhotosOn = false
    /// The front photo waiting in `ExtraPhotosSheet` for its close-ups. The
    /// shutter stays claimed (`captureInFlight`) until the tray answers.
    @State private var frontAwaitingExtras: UIImage?
    @State private var showExtraPhotos = false

    /// Whether a photo from the shutter or the library goes to the tray
    /// first. Pro only: the server reads close-ups for no one else.
    private var usesExtraPhotos: Bool { extraPhotosOn && purchaseService.isSubscribed }

    @Environment(\.scenePhase) private var scenePhase

    /// The camera's mode switcher (1.12.0). Photo is the only mode that stays
    /// on this screen: Haul, Rack and Flip open their own flows, and the
    /// switcher goes back to Photo as soon as one covers the camera.
    @State private var scanMode: ScanMode = .photo
    /// "More ways to scan" (the ••• beside the shutter) and the status
    /// capsule's details, both 1.12.0.
    @State private var showMore = false
    @State private var showStatus = false
    /// The trial checklist (1.13), nil while it is not to be shown. Re-read
    /// whenever the camera comes back into view, which is when a step just
    /// tried elsewhere should show its tick.
    @State private var trialChecklist: TrialChecklist?
    /// Whether there is a find for the checklist's listing and Ask Tag rows
    /// to open. Read with the checklist, and only while there is one.
    @State private var hasFinds = false
    /// The checklist the status sheet was opened on, or nil for the free
    /// user's details. Kept apart from `trialChecklist` so that hiding the
    /// list does not swap the sheet's content while it is going away.
    @State private var openTrialChecklist: TrialChecklist?
    /// A trial with auto-renew off (`TrialEnding`), nil otherwise. The
    /// capsule shows for it whether or not the checklist was hidden.
    @State private var trialEnding: TrialEnding?
    /// The same for the open sheet, as `openTrialChecklist` is, and the
    /// recap line and how it was opened, read when it opened.
    @State private var openTrialEnding: TrialEnding?
    @State private var openTrialRecap: String?
    @State private var trialSheetOpenedByItself = false
    /// Between this tab's `onAppear` and `onDisappear`: another tab hides it
    /// without covering it, so `isCameraObscured` cannot say.
    @State private var isOnScreen = false
    /// What one of those two sheets was closed to open. Presented from the
    /// sheet's `onDismiss`, never while it is still going away: a second
    /// presentation raised from this view during the dismissal is dropped.
    @State private var pendingAction: ScanPendingAction?
    /// `.snapDismissForRoute` closed one of those sheets, and the route that
    /// follows it in the same turn has to wait for `onDismiss` too.
    @State private var closingSheetForRoute = false

    /// Mirrors whether a run is live. `Activity.activities` is the truth — this
    /// only exists so the button re-renders, and is re-read on appear because a
    /// run can end while the app is backgrounded (the eight-hour cap) or from
    /// the Lock Screen itself.
    ///
    /// `onAppear` alone was not enough: this view does not disappear when the
    /// app is backgrounded, so the eight-hour cap or an End tapped on the Lock
    /// Screen left the control still reading "End run" for a run that was over.
    /// Re-read on every return to `.active` as well.
    @State private var isRunOn = ThriftRunController.isRunning

    /// Whether Live Activities are switched on for the app, sampled rather than
    /// read inside `body`.
    ///
    /// `ThriftRunController.isAvailable` builds a fresh
    /// `ActivityAuthorizationInfo()` on every call, and nothing published it —
    /// so the control's visibility was only ever right by accident. A user who
    /// turned Live Activities off in Settings and came back still saw the
    /// button, and `Activity.request` throws in exactly that case; one who
    /// turned them *on* did not get the button until something else happened
    /// to re-render this view.
    @State private var isRunAvailable = ThriftRunController.isAvailable

    /// A capture has been asked for and its scan has not finished.
    ///
    /// `vm.isAnalyzing` cannot carry this: it is set inside the async
    /// `startScan`, several hops after the tap, and the shutter's `.disabled`
    /// read it — so two taps inside that window both reached
    /// `capturePhoto()`. Two photos were then delivered, each spawning its own
    /// `triggerScan` task, and the first to finish cleared `vm.capturedImage`
    /// for both: the freeze-frame vanished mid-analysis, leaving the overlay
    /// over a live viewfinder. On the free tier the second scan could also
    /// spend the day's remaining allowance on a photo nobody asked for.
    ///
    /// Set synchronously in the button action, so the guard and the claim are
    /// the same run-loop turn and there is no window at all.
    @State private var captureInFlight = false

    /// A visual intelligence picture a free user tapped, kept while the
    /// paywall it opened is up, to value if they subscribe (#412).
    @State private var heldVisualImage: UIImage?

    /// A restricted camera has been counted for this screen — see the
    /// `authStatus` handler.
    @State private var restrictedCounted = false

    /// The library and ••• buttons beside the shutter: glass on iOS 26.
    private let sideControlShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    /// Anything presented on top of the camera. See the `onChange` below.
    private var isCameraObscured: Bool {
        showResult || showThriftFlip || showNotifPriming || vm.showPaywall || showHaul || showRack
            || showTypeIt || showDailyGuess || showExtraPhotos
    }

    var body: some View {
        cameraScreenWithSheets
        .snapResultPresentation(isPresented: $showResult, onDismiss: {
            // Runs whether the user taps "Done" or swipes down
            vm.reset()
            cameraManager.capturedImage = nil

            // Closed by a deep link to another tab: nothing more to show here.
            if dismissedForRoute {
                dismissedForRoute = false
                return
            }

            // The first result offers Pro on a card inside it
            // (`ProOfferCard`). The full-screen paywall that opened here as
            // the sheet closed had 100 views and no trial or purchase in the
            // 28 days to 17 Nov 2026, and was removed in 1.8.2. It is back
            // only as the operator's experiment, off unless a token says
            // otherwise, and only for an account that can take the trial,
            // which the paywall now lays out by date (`AfterFirstResultPaywall`).
            // Paced first, so the notification prompt below waits for the
            // next result instead of stacking on it.
            if AfterFirstResultPaywall.isDue(
                lever: AfterFirstResultPaywall.current,
                isPro: purchaseService.isSubscribed,
                completedScans: ScanTally.completedCount(),
                trialEligible: AfterFirstResultPaywall.trialEligible(purchaseService.pricing),
                alreadyShown: UserDefaults.standard.bool(forKey: AfterFirstResultPaywall.shownKey),
                paywallViewed: UserDefaults.standard.bool(forKey: AfterFirstResultPaywall.paywallViewedKey)),
               AskPacing.claim(.paywall) {
                UserDefaults.standard.set(true, forKey: AfterFirstResultPaywall.shownKey)
                vm.paywallTrigger = .afterFirstResult
                vm.showPaywall = true
                return
            }

            // A moment of demonstrated value — prime for notifications once,
            // only if never decided.
            Task {
                if await NotificationManager.shared.shouldPrimeAfterScan(),
                   AskPacing.claim(.notifications) {
                    showNotifPriming = true
                }
            }
        }) {
            resultSheet
        }
        .sheet(isPresented: $showTypeIt, onDismiss: {
            // "Add a photo instead": handed to the library path only now, for
            // the reason the typed scan waits — a paywall the scan raises
            // while the sheet is still going away is dropped by SwiftUI.
            if let item = photoAwaitingScan {
                photoAwaitingScan = nil
                vm.selectedPhotoItem = item
                return
            }
            guard let description = typedAwaitingScan else { return }
            typedAwaitingScan = nil
            Task { await triggerTextScan(description) }
        }) {
            TypeItSheet(text: $typedDescription, photoItem: $photoAwaitingScan,
                        isPro: purchaseService.isSubscribed) { description in
                typedAwaitingScan = description
                showTypeIt = false
            }
        }
        .sheet(isPresented: $vm.showPaywall, onDismiss: paywallDismissed) {
            PaywallView(purchaseService: purchaseService, trigger: vm.paywallTrigger)
        }
        .subscriptionUnconfirmedAlert(isPresented: $vm.showSubscriptionUnconfirmed,
                                      purchaseService: purchaseService)
        .fullScreenCover(isPresented: $showThriftFlip) {
            ThriftFlipView(purchaseService: purchaseService)
        }
        .modifier(ExtraPhotosPresentation(isPresented: $showExtraPhotos,
                                          front: frontAwaitingExtras,
                                          onFinish: extrasChosen))
        .modifier(RackPresentation(isPresented: $showRack,
                                   onScanThis: { rackTarget = $0 }))
        .sheet(isPresented: $showDailyGuess) { DailyGuessView() }
        // The Daily guess widget. `SnapWorthApp.open` has already posted
        // `.snapDismissForRoute`, which cleared whatever was over this tab.
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenDailyGuess)) { _ in
            presentAfterSheets(.dailyGuess)
        }
        // The trial tip (`TrialTip`), the same way: the tab is already
        // selected and whatever was over it cleared.
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenHaul)) { _ in
            presentAfterSheets(.haul)
        }
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenRack)) { _ in
            presentAfterSheets(.rack)
        }
        // `snapworth://pro`, from the App Store. A subscriber already has
        // what the page was selling, and lands on the camera.
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenPaywall)) { _ in
            presentAfterSheets(.storeLinkPaywall)
        }
        // Every way in, the mode switcher's, a purchase's and the tip's: a
        // feature that has been opened gets no tip.
        .onChange(of: showHaul) { _, open in
            if open {
                TrialTip.markOpened(.haul)
                TrialActivation.reportUse(.haul)
            }
        }
        // What's New and the Free vs Pro table wait for a scan to finish:
        // presented from above this tab, either would drop its result sheet.
        .onChange(of: vm.isAnalyzing || captureInFlight) { _, busy in
            LaunchAnnouncement.isScanInFlight = busy
        }
        .onChange(of: showRack) { _, open in
            if open { TrialTip.markOpened(.rack) }
        }
        .modifier(HaulPresentation(isPresented: $showHaul, session: $haul,
                                   purchaseService: purchaseService,
                                   makeRepository: { ScanRepository(context: modelContext) }))
        .modifier(NotificationPrimingAlert(isPresented: $showNotifPriming,
                                           purchaseService: purchaseService))
        .alert("Scan Failed", isPresented: Binding(
            get: { vm.errorMessage != nil },
            set: { if !$0 { vm.errorMessage = nil } }
        )) {
            // The server no longer serves this build. The message says to
            // update; this is the way there, rather than a search.
            if vm.errorOffersUpdate, let store = URL(string: Config.appStoreURL) {
                Button("Open App Store") {
                    vm.errorMessage = nil
                    UIApplication.shared.open(store)
                }
            }
            // A dropped connection or a busy server: the same photo or
            // description, sent again (`AppError.isTransient`).
            if vm.canRetry {
                Button("Try again") { retryFailedScan() }
            }
            Button("OK", role: .cancel) {
                vm.dropRetry()
                vm.errorMessage = nil
            }
        } message: {
            Text(vm.errorMessage ?? "")
        }
        .alert("Camera Error", isPresented: Binding(
            get: { cameraManager.error != nil },
            set: { if !$0 { cameraManager.error = nil } }
        )) {
            Button("OK", role: .cancel) { cameraManager.error = nil }
        } message: {
            Text(cameraManager.error?.errorDescription ?? "")
        }
    }

    /// The camera screen and what it reacts to; `body` adds what is presented
    /// over it. Split for the reason `resultSheet` is: one expression this long
    /// runs the type checker out of time, and each half solves on its own.
    @ViewBuilder
    private var cameraScreen: some View {
        let isAnalyzing = vm.isAnalyzing
        // Read here because PhotosPicker's label closure is @Sendable.
        let selectedPhotoItem = vm.selectedPhotoItem
        ZStack {
            // ── Camera background (warm charcoal) ─────────────────────────
            Color.snapCharcoal.ignoresSafeArea()

            // Three states, not two. `authStatus != .authorized` used to send
            // `.notDetermined` and `.restricted` to the same "access denied /
            // Open Settings" screen as a real refusal.
            //
            // `.notDetermined` is the first launch: the system prompt is on
            // screen, over this. Accusing a user of denying access in the
            // half-second before they have been asked is both wrong and the
            // first thing they see of the app — and "Open Settings" under it
            // is advice that would take them out of the prompt.
            //
            // `.restricted` is Screen Time or an MDM profile. Settings is
            // still where it is changed, so the button stays, but the copy no
            // longer says the user denied something they never chose.
            switch cameraManager.authStatus {
            case .authorized:
                CameraPreview(session: cameraManager.session, adjustable: true)
                    .ignoresSafeArea()
            case .notDetermined:
                // The charcoal ground behind this ZStack is the whole screen.
                EmptyView()
            default:
                // Refused or restricted: the placeholder is drawn inside the
                // viewfinder frame below, not centred here. Centred on the
                // screen it ignored where the overlay's spacers put the frame,
                // and "Open Settings" landed on the frame's bottom edge.
                EmptyView()
            }

            // ── Camera UI overlay ─────────────────────────────────────────
            VStack {
                // Top bar: the wordmark, and one status capsule (1.12.0)
                // where scans left, the free scan's return, the streak and
                // the run used to stack up to five capsules down the right.
                topBar

                Spacer()

                // Viewfinder frame guide — compact = phone, regular = iPad.
                // The largest square up to that side that the screen has room
                // for, not a fixed one. iPhone Duo's outer display (466 x 678 pt,
                // iOS 27.1) is too short for a 300 pt square plus the chrome
                // above and below it: the column overflowed, was centred, and
                // the wordmark and free-scan counter went off the top with the
                // run button cut in half. The priority gives the square its
                // full size wherever there is room, so the spacers only take
                // what is left over, as before; where there is not, the square
                // is what gives way.
                let viewfinderSide: CGFloat = hSizeClass == .regular ? 320 : 300
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.snapOnCharcoal.opacity(0.5), lineWidth: 2)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(CornerAccents())
                    // Framing guide is purely visual; the instruction below
                    // carries the same information for VoiceOver.
                    .accessibilityHidden(true)
                    // After the accessibilityHidden, so Open Settings stays
                    // reachable with VoiceOver.
                    .overlay {
                        switch cameraManager.authStatus {
                        case .authorized, .notDetermined:
                            EmptyView()
                        case .restricted:
                            CameraPermissionPlaceholder(restricted: true)
                        default:
                            CameraPermissionPlaceholder(restricted: false)
                        }
                    }
                    .frame(maxWidth: viewfinderSide, maxHeight: viewfinderSide)
                    .layoutPriority(1)

                // Over the video, so on the shared scrim like every other
                // label in this chrome: straight onto a white shelf, cream at
                // 0.7 measured 1.05:1. `snapCameraScrim` has the numbers.
                if let rackTarget {
                    RackTargetBanner(candidate: rackTarget) { self.rackTarget = nil }
                        .padding(.top, 12)
                }

                Text("Center the item — tags & logos help")
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapOnCharcoal.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.snapCameraScrim)
                    .clipShape(Capsule())
                    .padding(.horizontal, 20)
                    .padding(.top, 16)

                Spacer()

                // Photo · Haul · Rack · Flip, where the system Camera keeps its
                // modes. "Type it instead", Extra photos, Daily guess and the
                // thrift run moved behind the ••• beside the shutter.
                modeSwitcher
                    .padding(.bottom, 12)

                // Bottom controls
                HStack(alignment: .center) {
                    // Photo library picker
                    PhotosPicker(selection: $vm.selectedPhotoItem, matching: .images) {
                        Image(systemName: "photo.on.rectangle")
                            .snapSymbol(22, weight: .light)
                            .snapBounce(on: selectedPhotoItem)
                            .foregroundStyle(Color.snapOnCharcoal.opacity(isAnalyzing ? 0.4 : 1))
                            .frame(width: 52, height: 52)
                            .snapGlass(in: sideControlShape,
                                       fallback: Color.snapOnCharcoal.opacity(isAnalyzing ? 0.1 : 0.2))
                    }
                    .disabled(vm.isAnalyzing)
                    .snapHitTarget()
                    .accessibilityLabel("Choose photo from library")
                    .accessibilityHint("Values an item from a photo you already have")
                    .onChange(of: vm.selectedPhotoItem) { _, newItem in
                        guard newItem != nil else { return }
                        vm.capturedImage = nil
                        Task {
                            await vm.loadSelectedPhoto()
                            if let img = vm.capturedImage {
                                if usesExtraPhotos {
                                    askForExtras(front: img)
                                } else {
                                    await triggerScan(image: img)
                                }
                            }
                        }
                    }

                    Spacer()

                    // Shutter button
                    Button {
                        // Claimed here, synchronously, before anything async:
                        // see `captureInFlight`. The `.disabled` below reads it
                        // too, but a disabled Button still has a window while
                        // SwiftUI re-renders, and this closes it.
                        guard !captureInFlight else { return }
                        captureInFlight = true
                        Haptics.capture()
                        cameraManager.capturePhoto()
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Color.snapOnCharcoal)
                                .frame(width: 80, height: 80)
                            Circle()
                                .strokeBorder(Color.snapOnCharcoal.opacity(0.4), lineWidth: 3)
                                .frame(width: 94, height: 94)
                        }
                    }
                    // A deeper press than other buttons: the shutter is the
                    // one control people press hard and watch.
                    .buttonStyle(PressableButtonStyle(scale: 0.9))
                    .disabled(vm.isAnalyzing || captureInFlight
                              || cameraManager.authStatus != .authorized)
                    .accessibilityLabel(vm.isAnalyzing
                        ? String(localized: "Analyzing item")
                        : String(localized: "Take photo to scan"))
                    .accessibilityHint(vm.isAnalyzing
                        ? String(localized: "Please wait for the current scan to finish")
                        : String(localized: "Captures the item and estimates its resale value"))
                    // The primary action: reachable first under VoiceOver.
                    .accessibilitySortPriority(100)

                    Spacer()

                    // More ways to scan (1.12.0): Type it, Extra photos, Daily
                    // guess and the thrift run, in a sheet. Thrift Flip, which
                    // stood here, is the switcher's Flip.
                    Button {
                        Haptics.selection()
                        showMore = true
                    } label: {
                        Image(systemName: "ellipsis")
                            .snapSymbol(22, weight: .regular)
                            .foregroundStyle(Color.snapOnCharcoal.opacity(isAnalyzing ? 0.4 : 1))
                            .frame(width: 52, height: 52)
                            .snapGlass(in: sideControlShape,
                                       fallback: Color.snapOnCharcoal.opacity(isAnalyzing ? 0.1 : 0.2))
                    }
                    .disabled(vm.isAnalyzing || captureInFlight)
                    .snapHitTarget()
                    .accessibilityLabel("More ways to scan")
                }
                .padding(.horizontal, 36)
                .padding(.bottom, 48)
            }

            // ── Analyzing overlay ─────────────────────────────────────────
            // Freeze the captured frame behind the overlay so it's obvious the
            // photo is already taken — the user can lower the phone.
            if vm.isAnalyzing {
                if let shot = vm.capturedImage {
                    Image(uiImage: shot)
                        .resizable()
                        .scaledToFill()
                        .ignoresSafeArea()
                        .transition(.opacity)
                }
                analyzingOverlay
            }
        }
        .snapAnimation(.easeInOut(duration: 0.3), value: vm.isAnalyzing)
        .snapAnimation(.easeInOut(duration: 0.3), value: vm.rareFindAppraisal != nil)
        .onChange(of: cameraManager.capturedImage) { _, image in
            guard let image else { return }
            vm.capturedImage = image
            if usesExtraPhotos {
                askForExtras(front: image)
            } else {
                Task { await triggerScan(image: image) }
            }
        }
        // The capture never arrived: the session was not running, or the
        // delegate could not turn the photo into an image. Without this the
        // shutter would stay claimed and dead for the life of the screen,
        // which is a worse failure than the one being reported.
        .onChange(of: cameraManager.error) { _, error in
            if error != nil { captureInFlight = false }
        }
        // The deferred request waits out a scan sent from that sheet, so the
        // system alert does not land on the analysing overlay. A scan that
        // fails without presenting anything ends here.
        .onChange(of: captureInFlight) { _, inFlight in
            if !inFlight { requestDeferredCameraIfIdle() }
        }
        .onChange(of: vm.isAnalyzing) { _, analyzing in
            if !analyzing { requestDeferredCameraIfIdle() }
        }
        .onAppear {
            // Not unconditional. A sheet or cover presented over this view does
            // not fire `onDisappear`, but it *does* fire `onAppear` again when
            // the user switches tabs and comes back — so this started the full
            // photo-preset pipeline behind the result sheet, the paywall and
            // Thrift Flip, which is exactly the battery leak the
            // `isCameraObscured` handler below exists to stop. That handler
            // starts the session when the obstruction goes away, so there is
            // nothing to do here while one is up.
            if opensTypeItAfterOnboarding {
                opensTypeItAfterOnboarding = false
                showTypeIt = true
                cameraSetupDeferred = true
            } else if !isCameraObscured {
                cameraSetupDeferred = false
                cameraManager.requestPermissionAndSetup()
            }
            // Warm the Taptic Engine while the camera starts. The shutter tap
            // is the one haptic a user would notice missing, and it fires when
            // the main thread is busiest.
            Haptics.prepare()
            isOnScreen = true
            refreshTrialChecklist()
            presentTrialEndingIfDue()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            // Both of these can change while the app is not running: a run can
            // end from the Lock Screen, and Live Activities can be switched
            // off for the app in Settings. This view never disappeared, so
            // nothing else would re-read them.
            isRunOn = ThriftRunController.isRunning
            isRunAvailable = ThriftRunController.isAvailable
            // The trial can end, or be renewed into a subscription, while the
            // app is in the background.
            refreshTrialChecklist()
            presentTrialEndingIfDue()
            // The eight-hour cap, which this comment used to claim happened by
            // itself. It did not: the cap lived only inside
            // `ThriftRunController.update`, reachable only when a scan is
            // written — so the abandoned run it exists for never met it.
            //
            // And a run still inside the cap is re-published. Ninety minutes
            // without a scan turns the Activity stale, and the stale banner's
            // one instruction is "open SnapWorth to refresh" — but its stale
            // date moves only in `update(results:)`, reached from a scan
            // mutation, so opening the app changed nothing and the banner
            // stayed grey until the next scan. `refreshWidget` is the same
            // debounced path a scan takes, run with nothing changed.
            Task {
                if await ThriftRunController.endIfExpired() {
                    isRunOn = false
                } else if ThriftRunController.isRunning {
                    ScanRepository(context: modelContext).refreshWidget()
                }
            }
        }
        // A refusal is counted when it happens. `.restricted` never happens
        // on screen — it is already the status when the manager is built, so
        // there is no change to observe — and it used to be counted only
        // because `CameraManager` rewrote it to `.denied`. `initial: true`
        // sees it at first appearance instead, once per screen.
        .onChange(of: cameraManager.authStatus, initial: true) { old, status in
            switch status {
            case .denied where old != .denied:
                Analytics.shared.track(.scanFailed(reason: .permission, isFirst: ScanTally.isFirstScan()))
            case .restricted where !restrictedCounted:
                restrictedCounted = true
                Analytics.shared.track(.scanFailed(reason: .permission, isFirst: ScanTally.isFirstScan()))
            default:
                break
            }
        }
        .onDisappear {
            isOnScreen = false
            cameraManager.stopSession()
        }
        // A sheet or cover presented *over* this view does not fire its
        // `onDisappear`, so the full photo-preset capture pipeline — sensor,
        // ISP and a 30fps preview — kept running behind the result sheet, the
        // paywall and Thrift Flip, for however long the user spent reading or
        // typing. Thrift Flip then started a second session on top of it.
        .onChange(of: isCameraObscured) { _, obscured in
            // Haul, Rack or Flip has covered the camera, or closed: either way
            // the switcher is back on Photo, which is what this screen does.
            scanMode = .photo
            // Back from Haul, or from a result where a listing was written or
            // Tag asked: the step just tried gets its tick.
            if !obscured {
                refreshTrialChecklist()
                presentTrialEndingIfDue()
            }
            if obscured {
                cameraManager.stopSession()
            } else if cameraSetupDeferred {
                requestDeferredCameraIfIdle()
            } else if cameraManager.authStatus == .authorized {
                cameraManager.startSession()
            }
        }
        // A scan request means "give me a live camera", not "select tab 0".
        //
        // The only observer of this used to be `MainTabView`, which sets
        // `selectedTab = 0` and nothing else. Every presentation over this
        // view is private `@State` here, so when the Scan tab was *already*
        // selected and obscured — the result sheet still up, the intro
        // paywall, the Thrift Flip cover — the drained press changed nothing
        // at all, while `takePendingAction` had already consumed it. The user
        // pressed the Control Centre button, the app came forward, and the
        // sheet they pressed it to get past was still there.
        //
        // Clearing these also re-fires `isCameraObscured` above, which is what
        // restarts the capture session.
        .onReceive(NotificationCenter.default.publisher(for: .snapWidgetOpenScan)) { _ in
            showResult = false
            showThriftFlip = false
            showNotifPriming = false
            vm.showPaywall = false
            showDailyGuess = false
            pendingAction = nil
            showMore = false
            showStatus = false
            // Answered here, not on the next view update, so the shutter is
            // free before `.snapScanSharedImage` arrives right after this.
            if showExtraPhotos { extrasChosen(nil) }
            // `showHaul` is left alone: the Haul cover is already a live
            // camera, and HaulView answers the same notification by going
            // back to its own viewfinder. Closing it would stop a queue of
            // photos to open a camera that values one at a time.
            vm.reset()
            cameraManager.capturedImage = nil
        }
        // A photo shared from another app (#410), posted just after the scan
        // route above has cleared the screen. Valued like a capture, holding
        // the shutter; one already in flight wins, and the share is dropped
        // rather than queued behind it.
        //
        // Visual intelligence is Pro (#412): a free user gets the paywall, and
        // the picture is valued if they subscribe from it.
        .onReceive(NotificationCenter.default.publisher(for: .snapScanSharedImage)) { note in
            guard let image = note.object as? UIImage, !captureInFlight, !vm.isAnalyzing else { return }
            let origin = note.userInfo?[SharedImageOrigin.userInfoKey] as? SharedImageOrigin
            if origin == .visualIntelligence, !purchaseService.isSubscribed {
                heldVisualImage = image
                vm.paywallTrigger = .visualIntelligence
                vm.showPaywall = true
                return
            }
            captureInFlight = true
            vm.capturedImage = image
            Task { await triggerScan(image: image) }
        }
        // A deep link to another tab — a notification, or the Profit, Haul or
        // Recent finds widget. `MainTabView` only changes the selection, and a
        // sheet or cover presented here stays in front of whatever tab is
        // selected underneath, so the user landed on the result sheet, the
        // paywall or Thrift Flip with My Flips or Settings invisible behind it.
        .onReceive(NotificationCenter.default.publisher(for: .snapDismissForRoute)) { _ in
            // The result sheet's `onDismiss` would otherwise follow the user to
            // the new tab with the first-result paywall or the notification
            // prompt. Only when the sheet is up: otherwise `onDismiss` never
            // runs to clear the flag.
            if showResult { dismissedForRoute = true }
            // The route posted right after this (Haul, Rack, Daily guess, the
            // paywall) waits for the sheet's `onDismiss` — see
            // `presentAfterSheets`.
            if showMore || showStatus { closingSheetForRoute = true }
            pendingAction = nil
            showMore = false
            showStatus = false
            showResult = false
            showThriftFlip = false
            showNotifPriming = false
            vm.showPaywall = false
            showDailyGuess = false
            if showExtraPhotos { extrasChosen(nil) }
            // `showHaul` is left alone. Closing the Haul cover either ends the
            // haul (`finishHaul`, which drops its drafts) or stops its camera
            // under a capture still being processed; neither is something a
            // notification tap should do to a running haul.
        }
    }

    // MARK: - Camera chrome (1.12.0)

    /// The camera screen with the two small sheets its own controls open.
    /// A property of its own for the reason `resultSheet` is one.
    private var cameraScreenWithSheets: some View {
        cameraScreen
            .sheet(isPresented: $showStatus, onDismiss: runPendingAction) { statusSheet }
            .sheet(isPresented: $showMore, onDismiss: runPendingAction) { moreSheet }
            // An entitlement refresh that starts or ends a trial while the
            // camera is already showing: the same refresh stores the end date
            // the checklist reads.
            .onChange(of: purchaseService.trialEndDate) { _, _ in refreshTrialChecklist() }
    }

    /// The wordmark, the run indicator while a run is on, and the status
    /// capsule.
    private var topBar: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("SnapWorth")
                .font(.fraunces(20, weight: .bold, relativeTo: .title3))
                .foregroundStyle(Color.snapOnCharcoal)
                // Wordmark: must never break mid-word, and the counter
                // beside it must not squeeze it into doing so.
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            // Started from More ways to scan; ended here or there. Shown
            // whenever one is live, even with Live Activities since switched
            // off, so a run can always be seen and stopped.
            if isRunOn {
                ThriftRunIndicator(isRunning: $isRunOn)
            }

            statusCapsule
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    /// Free: scans left, or when the next one is back, opening the details.
    /// Pro: the streak alone, from two days on — one day is not a streak, and
    /// a "1-day streak" badge reads as a taunt.
    @ViewBuilder
    private var statusCapsule: some View {
        if !purchaseService.isSubscribed {
            // Server's figure when it has told us; local estimate otherwise.
            // Reading the compiled-in limit alone showed "3 free scans left
            // today" against a server enforcing 1.
            ScanStatusCapsule(remaining: vm.freeScansRemaining,
                              resetsAt: FreeScanCounter.nextReset()) {
                openTrialChecklist = nil
                openTrialEnding = nil
                showStatus = true
            }
        } else if trialChecklist != nil || trialEnding != nil {
            // In the streak's place for the trial's days; the sheet carries
            // the streak while the two overlap.
            TrialChecklistCapsule(checklist: trialChecklist, ending: trialEnding) {
                openTrialChecklistSheet()
            }
        } else if vm.streak >= 2 {
            Text("🔥 \(vm.streak)-day streak")
                .font(.snapCaption.bold())
                .foregroundStyle(Color.snapOnCharcoal.opacity(0.9))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.snapCameraScrim)
                .clipShape(Capsule())
                .accessibilityLabel(String(localized: "\(vm.streak) day scanning streak"))
        }
    }

    private var modeSwitcher: some View {
        ScanModeSwitcher(selection: scanMode,
                         isPro: purchaseService.isSubscribed,
                         haulWaiting: (haul?.pendingCount ?? 0) + (haul?.failedCount ?? 0),
                         isDisabled: vm.isAnalyzing || captureInFlight,
                         onSelect: selectMode)
    }

    @ViewBuilder
    private var statusSheet: some View {
        if openTrialChecklist != nil || openTrialEnding != nil {
            TrialChecklistSheet(checklist: openTrialChecklist, ending: openTrialEnding,
                                recap: openTrialRecap, hasFinds: hasFinds,
                                streak: vm.streak) { destination in
                switch destination {
                case .haul: pendingAction = .haul
                case .myFinds: pendingAction = .myFinds
                }
                showStatus = false
            } onHide: {
                if let openTrialChecklist { TrialChecklist.dismiss(openTrialChecklist) }
                trialChecklist = nil
                showStatus = false
            } onKeepPro: {
                Analytics.shared.track(.keepProTapped(auto: trialSheetOpenedByItself))
            } onManageClosed: {
                rereadAfterManagingSubscription()
            }
        } else {
            ScanStatusSheet(remaining: vm.freeScansRemaining,
                            resetsAt: FreeScanCounter.nextReset(),
                            streak: vm.streak,
                            purchaseService: purchaseService) {
                pendingAction = .upgrade
                showStatus = false
            }
        }
    }

    /// Read again on the tap, so a sheet never opens on a trial that has
    /// just ended or a tick that is out of date.
    private func openTrialChecklistSheet(byItself: Bool = false) {
        refreshTrialChecklist()
        guard trialChecklist != nil || trialEnding != nil else { return }
        openTrialChecklist = trialChecklist
        openTrialEnding = trialEnding
        openTrialRecap = trialEnding != nil ? trialRecapLine() : nil
        trialSheetOpenedByItself = byItself
        showStatus = true
        // A tap on the capsule; the sheet opening by itself is not one.
        if let trialChecklist, !byItself {
            Analytics.shared.track(.trialChecklistOpened(tried: trialChecklist.triedCount))
        }
    }

    private func refreshTrialChecklist() {
        let isSubscribed = purchaseService.isSubscribed
        trialChecklist = isSubscribed ? TrialChecklist.current() : nil
        trialEnding = isSubscribed ? TrialEnding.current() : nil
        if trialChecklist != nil {
            hasFinds = ((try? modelContext.fetchCount(FetchDescriptor<ScanResult>())) ?? 0) > 0
        }
    }

    /// The trial's finds so far, in the recap notification's words, or nil:
    /// none yet, or a trial begun on a build that did not store its start.
    private func trialRecapLine() -> String? {
        guard let start = TrialActivation.trialStart() else { return nil }
        let results = (try? modelContext.fetch(FetchDescriptor<ScanResult>())) ?? []
        return NotificationManager.trialRecap(for: results, since: start).body
    }

    /// Apple's subscription sheet has closed over the trial sheet. Whatever
    /// was changed there produces no transaction, so StoreKit is asked again
    /// here rather than waiting for the next foreground; with auto-renew
    /// back on the ending section goes, and with nothing left the sheet.
    private func rereadAfterManagingSubscription() {
        Task {
            await purchaseService.refreshEntitlements()
            refreshTrialChecklist()
            guard showStatus, openTrialChecklist != nil || openTrialEnding != nil else { return }
            openTrialEnding = trialEnding
            if openTrialEnding == nil, openTrialChecklist == nil { showStatus = false }
        }
    }

    /// Opens the trial sheet by itself, once per trial, when auto-renew is
    /// off and the end is within two days (`TrialEnding.isAutoPresentDue`).
    ///
    /// Never over anything: only with this tab on screen and the camera
    /// uncovered, nothing valuing, none of the camera's sheets up and nothing
    /// presented anywhere, and not when a route brought the user in. It
    /// claims the visit's launch pop-up (`AskPacing`), so it and What's New
    /// or the Free vs Pro table never meet: whichever asks second waits for
    /// a later visit, and this one stays due until it is actually shown.
    /// After the same wait as those, so a route posted on the way in lands
    /// first.
    private func presentTrialEndingIfDue() {
        guard isClearForTrialSheet, TrialEnding.isAutoPresentDue() else { return }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            // The stored setting can be a visit old: someone who turned
            // auto-renew back on in Settings must never be told they won't be
            // charged. Read StoreKit again before the copy is chosen.
            await purchaseService.refreshEntitlements()
            refreshTrialChecklist()
            // Asked of UIKit, not `scenePhase`, which this task holds as it
            // was when it started: the app may have left in the meantime.
            guard isClearForTrialSheet, UIApplication.shared.applicationState == .active,
                  purchaseService.isSubscribed,
                  !LaunchAnnouncement.routeArrivedThisForeground,
                  !LaunchAnnouncement.isScanInFlight,
                  !LaunchAnnouncement.isAnythingPresented,
                  let ending = TrialEnding.current(),
                  TrialEnding.isAutoPresentDue(),
                  AskPacing.claim(.launch) else { return }
            TrialEnding.markAutoPresented(ending)
            openTrialChecklistSheet(byItself: true)
        }
    }

    private var isClearForTrialSheet: Bool {
        isOnScreen && !isCameraObscured && !showStatus && !showMore
            && !captureInFlight && !vm.isAnalyzing && !closingSheetForRoute
    }

    private var moreSheet: some View {
        ScanMoreSheet(isPro: purchaseService.isSubscribed,
                      isBusy: vm.isAnalyzing || captureInFlight,
                      extraPhotosOn: $extraPhotosOn,
                      showsThriftRun: isRunAvailable || isRunOn,
                      isRunOn: $isRunOn) { action in
            pendingAction = action
            showMore = false
        }
    }

    /// A tap or swipe on the switcher. Haul's fallback-store check is the
    /// switcher's own, before this.
    private func selectMode(_ mode: ScanMode) {
        scanMode = mode
        switch mode {
        case .photo:
            break
        case .haul:
            openHaul()
        case .rack:
            openRack()
        case .flip:
            showThriftFlip = true
        }
    }

    /// A route or tip asking for something to be presented: now, or once one
    /// of the camera's own sheets has finished closing.
    private func presentAfterSheets(_ action: ScanPendingAction) {
        if showMore || showStatus || closingSheetForRoute {
            pendingAction = action
            showMore = false
            showStatus = false
        } else {
            performPending(action)
        }
    }

    /// Both sheets' `onDismiss`.
    private func runPendingAction() {
        closingSheetForRoute = false
        guard let action = pendingAction else { return }
        pendingAction = nil
        performPending(action)
    }

    private func performPending(_ action: ScanPendingAction) {
        switch action {
        case .typeIt:
            guard !vm.isAnalyzing, !captureInFlight else { return }
            showTypeIt = true
        case .extraPhotosPaywall:
            openExtraPhotosPaywall()
        case .dailyGuess:
            showDailyGuess = true
        case .upgrade:
            vm.paywallTrigger = .upgradeButton
            vm.showPaywall = true
        case .haul:
            openHaul()
        case .rack:
            openRack()
        case .myFinds:
            // Posted directly rather than through `SnapWorthApp.open`: the
            // sheet over this tab has already closed, and nothing here is a
            // deep link arriving from outside the app.
            NotificationCenter.default.post(name: .snapWidgetOpenHistory, object: nil)
        case .storeLinkPaywall:
            // Not over a Haul: the paywall hangs off this view, which is
            // already presenting the Haul cover, so SwiftUI would drop it.
            guard !purchaseService.isSubscribed, !showHaul else { return }
            vm.paywallTrigger = .storeLink
            vm.showPaywall = true
        }
    }

    // MARK: - Result Sheet

    /// Extracted from `body` deliberately: `body` is a single large expression,
    /// and adding one more inference site inside the sheet closure pushed the
    /// type-checker past its budget ("unable to type-check in reasonable
    /// time"). Splitting it lets each part solve independently.
    @ViewBuilder
    private var resultSheet: some View {
        if let result = vm.scanResult {
            Group {
                // The rare-find easter egg opens the sheet on its reveal, which
                // hands on to the ordinary result — see `RareFind`.
                if let reveal = vm.rareFindReveal, !vm.rareFindRevealDone {
                    RareFindRevealView(reveal: reveal, result: result) {
                        withAnimation(.easeInOut(duration: 0.3)) { vm.rareFindRevealDone = true }
                    }
                } else {
                    // After a reveal, the estimate has already been on screen,
                    // and that changes two things and only two, both through
                    // `priceAlreadyShown`. There is no guess — it would be a
                    // game with the answer showing — so the cover starts
                    // lifted. And the reveal has already sent
                    // `scan_result_shown` for this valuation, so this sheet
                    // does not send it twice. `coverPrice` and `isFreshScan`
                    // stay true: it is still a fresh result, with "Sharpen this
                    // estimate", the tag re-read and the full breakdown on
                    // offer, and the rating request after the number.
                    Self.resultView(for: result, purchaseService: purchaseService,
                                    saved: !vm.saveFailed, revealed: vm.rareFindReveal != nil,
                                    hasPhoto: vm.lastScanHadPhoto) {
                        showResult = false
                    }
                }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    /// The sheet for a scan just made: a fresh result, which plays the guess
    /// cover, offers both re-reads and asks for a rating after the number.
    /// `revealed`: a rare find's reveal has already shown the estimate and
    /// reported it (`priceAlreadyShown`).
    /// `hasPhoto`: false for a typed item, which offers neither re-read.
    static func resultView(for result: ScanResult, purchaseService: any PurchaseService,
                           saved: Bool, revealed: Bool, hasPhoto: Bool = true,
                           onDismiss: @escaping () -> Void) -> ResultView {
        ResultView(result: result, purchaseService: purchaseService, onDismiss: onDismiss,
                   didSave: saved, coverPrice: true, priceAlreadyShown: revealed,
                   isFreshScan: true, hasPhoto: hasPhoto)
    }

    /// The analysing overlay, or the rare-find appraisal that stands in for it
    /// while one plays.
    @ViewBuilder
    private var analyzingOverlay: some View {
        if let appraisal = vm.rareFindAppraisal {
            RareFindAppraisalView(lines: appraisal.statusLines)
                .transition(.opacity)
        } else {
            AnalyzingOverlay(uploadFraction: vm.uploadFraction)
                .transition(.opacity)
        }
    }

    /// A purchase made from the Haul entry lands in Haul, which is what the
    /// user was trying to open, and one from a visual intelligence result
    /// values the picture they tapped.
    ///
    /// Otherwise, a purchase from the scan-limit paywall finishes the scan it
    /// interrupted, rather than leaving a new subscriber in front of an empty
    /// viewfinder to shoot the same item again.
    /// Haul for a subscriber, its paywall for anyone else.
    private func openHaul() {
        if purchaseService.isSubscribed {
            showHaul = true
        } else {
            vm.paywallTrigger = .haul
            vm.showPaywall = true
        }
    }

    /// Rack scan for a subscriber, its paywall for anyone else.
    private func openRack() {
        if purchaseService.isSubscribed {
            showRack = true
        } else {
            vm.paywallTrigger = .rackScan
            vm.showPaywall = true
        }
    }

    private func paywallDismissed() {
        if vm.paywallTrigger == .visualIntelligence {
            let held = heldVisualImage
            heldVisualImage = nil
            guard purchaseService.isSubscribed, let held, !captureInFlight, !vm.isAnalyzing else { return }
            captureInFlight = true
            vm.capturedImage = held
            Task { await triggerScan(image: held, afterPurchase: true) }
            return
        }
        if vm.paywallTrigger == .haul {
            if purchaseService.isSubscribed { showHaul = true }
            return
        }
        if vm.paywallTrigger == .rackScan {
            if purchaseService.isSubscribed { showRack = true }
            return
        }
        // Bought from the switch: switch it on, which is what was tapped.
        if vm.paywallTrigger == .extraPhotos {
            if purchaseService.isSubscribed { extraPhotosOn = true }
            return
        }
        guard let photo = vm.takePhotoForResume(purchaseService: purchaseService),
              !captureInFlight else { return }
        captureInFlight = true
        vm.capturedImage = photo
        Task { await triggerScan(image: photo, afterPurchase: true) }
    }

    /// "Try again" on a failed scan. Claims the shutter as a capture does, so
    /// a photo cannot start beside it.
    private func retryFailedScan() {
        let input = vm.takeInputForRetry()
        vm.errorMessage = nil
        guard !captureInFlight, !vm.isAnalyzing else { return }
        if let photo = input.photo {
            captureInFlight = true
            vm.capturedImage = photo
            Task { await triggerScan(image: photo, extras: input.extras) }
        } else if let description = input.description {
            Task { await triggerTextScan(description) }
        }
    }

    /// The camera permission request held back by onboarding's "Type it
    /// instead", made once nothing covers the camera and no scan is queued or
    /// running. The sheet's send closes it before `onDismiss` starts the scan,
    /// so the queued description or photo is what marks that gap.
    private func requestDeferredCameraIfIdle() {
        guard cameraSetupDeferred, !isCameraObscured, !captureInFlight, !vm.isAnalyzing,
              typedAwaitingScan == nil, photoAwaitingScan == nil,
              vm.selectedPhotoItem == nil else { return }
        cameraSetupDeferred = false
        cameraManager.requestPermissionAndSetup()
    }

    /// "Type it instead": the scan, from words. Holds the shutter like a
    /// capture does, so a photo cannot start beside it.
    private func triggerTextScan(_ description: String) async {
        guard !captureInFlight else { return }
        captureInFlight = true
        defer { captureInFlight = false }
        rackTarget = nil
        let repository = ScanRepository(context: modelContext)
        await vm.startTextScan(description: description, purchaseService: purchaseService,
                               repository: repository)
        if vm.scanResult != nil {
            typedDescription = ""
            showResult = true
        }
    }

    /// The tray, for a photo that would otherwise be scanned now. Holds the
    /// shutter like a scan does, so nothing else starts while it is up.
    private func askForExtras(front: UIImage) {
        captureInFlight = true
        frontAwaitingExtras = front
        showExtraPhotos = true
    }

    /// The tray answered: value the photo with its close-ups, or, after
    /// Cancel, hand the shutter back with nothing spent.
    private func extrasChosen(_ extras: ScanExtraPhotos?) {
        showExtraPhotos = false
        let front = frontAwaitingExtras
        frontAwaitingExtras = nil
        guard let extras, let front else {
            captureInFlight = false
            vm.capturedImage = nil
            cameraManager.capturedImage = nil
            return
        }
        Task { await triggerScan(image: front, extras: extras) }
    }

    /// The Extra photos switch, tapped by a free user.
    private func openExtraPhotosPaywall() {
        vm.paywallTrigger = .extraPhotos
        vm.showPaywall = true
    }

    private func triggerScan(image: UIImage, extras: ScanExtraPhotos = .none,
                             afterPurchase: Bool = false) async {
        // Released on every exit, success or failure, so the shutter comes
        // back exactly once per capture.
        defer { captureInFlight = false }
        // The item the rack pointed at is the one being scanned now.
        rackTarget = nil
        let repository = ScanRepository(context: modelContext)
        await vm.startScan(image: image, extras: extras, purchaseService: purchaseService,
                           repository: repository, afterPurchase: afterPurchase)
        // Release the capture the moment it stops being needed. Both the
        // upload (1568px) and the stored copy (1024px) are already encoded by
        // now, and the only view that reads this image is the freeze-frame
        // behind the analysing overlay, which has just gone.
        // These references used to be cleared in `sheet(onDismiss:)`, so a
        // 12MP capture — 48.8MB decoded, and up to 195MB on a 48MP HEIF —
        // stayed resident for the whole time the result sheet was open.
        vm.capturedImage = nil
        cameraManager.capturedImage = nil
        if vm.scanResult != nil {
            showResult = true
        }
    }

}

// MARK: - Type it instead

/// A description in place of a photo. Sends nothing itself: `onSubmit` hands
/// the text to the scan screen, and a picked photo goes through the scan
/// screen's own library path (`photoItem`), so both end on the same result.
struct TypeItSheet: View {
    @Binding var text: String
    @Binding var photoItem: PhotosPickerItem?
    let isPro: Bool
    let onSubmit: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var showBarcodeScanner = false
    @State private var barcode: BarcodeLookup = .idle

    private var canSend: Bool { ScanAPIClient.isSendableDescription(text) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Describe the item")
                        .font(.snapTitle)
                        .foregroundStyle(Color.snapEspresso)
                        .accessibilityAddTraits(.isHeader)
                    Text("Include the brand, model, size and condition if you know them.")
                        .font(.snapBody)
                        .foregroundStyle(Color.snapWarmGray)
                        .fixedSize(horizontal: false, vertical: true)

                    TextField("e.g. Levi's 501 jeans, size 32, good condition",
                              text: $text, axis: .vertical)
                        .lineLimit(3...6)
                        .font(.snapBody)
                        .foregroundStyle(Color.snapEspresso)
                        .focused($focused)
                        .submitLabel(.go)
                        .padding(12)
                        .background(Color.snapCard)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.snapControlBorder, lineWidth: 1))
                        .accessibilityLabel("Describe the item")
                        .onChange(of: text) { old, new in
                            // Return sends: a vertical field would otherwise
                            // put a line break in a one-line description. Only
                            // Return, though: pasted text with line breaks is
                            // flattened and left to be read, since sending it
                            // spends a free scan nobody confirmed.
                            if new.contains("\n") {
                                let pressedReturn =
                                    new.replacingOccurrences(of: "\n", with: "") == old
                                text = new.replacingOccurrences(of: "\n", with: " ")
                                if pressedReturn { submit() }
                            } else if new.count > ScanAPIClient.maxDescriptionLength {
                                text = String(new.prefix(ScanAPIClient.maxDescriptionLength))
                            }
                        }

                    if BarcodeScannerView.isSupported {
                        barcodeRow
                    }

                    PrimaryButton(title: "Get the value") { submit() }
                        .disabled(!canSend || barcode == .lookingUp)

                    if !isPro {
                        Text("Uses today's free scan.")
                            .font(.snapCaption)
                            .foregroundStyle(Color.snapWarmGray)
                            .frame(maxWidth: .infinity)
                    }

                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Add a photo instead", systemImage: "photo.on.rectangle")
                            .font(.snapBodyMedium)
                            .foregroundStyle(Color.snapTerracottaText)
                            .frame(maxWidth: .infinity)
                    }
                    .snapHitTarget()
                    .accessibilityHint("Values the item from a photo you already have")

                    Text("A typed item is never rated High confidence. A photo can be.")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapWarmGray)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
            }
            .background(Color.snapBackground)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { focused = true }
        // The scan screen's library path takes it from here.
        .onChange(of: photoItem) { _, item in
            if item != nil { dismiss() }
        }
        .fullScreenCover(isPresented: $showBarcodeScanner) {
            BarcodeScannerSheet { read in
                showBarcodeScanner = false
                if let read { lookUp(read) }
            }
        }
    }

    /// "Scan a barcode" (1.10.0): a book, game or DVD read into the field
    /// above, for the user to check before it is priced. The lookup is free;
    /// only "Get the value" spends a scan.
    @ViewBuilder
    private var barcodeRow: some View {
        Button {
            focused = false
            showBarcodeScanner = true
        } label: {
            Label("Scan a barcode", systemImage: "barcode.viewfinder")
                .font(.snapBodyMedium)
                .foregroundStyle(Color.snapTerracottaText)
                .frame(maxWidth: .infinity)
        }
        .disabled(barcode == .lookingUp)
        .snapHitTarget()
        .accessibilityHint("Reads the barcode on a book, game or DVD and fills in what it is")

        switch barcode {
        case .idle:
            EmptyView()
        case .lookingUp:
            HStack(spacing: 8) {
                ProgressView()
                Text("Looking up the barcode…")
            }
            .font(.snapCaption)
            .foregroundStyle(Color.snapWarmGray)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        case .found:
            Text("Found it. Check the description, then tap Get the value.")
                .font(.snapCaption)
                .foregroundStyle(Color.snapSageText)
                .fixedSize(horizontal: false, vertical: true)
        case .failed(let message):
            Text(message)
                .font(.snapCaption)
                .foregroundStyle(Color.snapTerracottaText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func lookUp(_ read: BarcodeRead) {
        barcode = .lookingUp
        Task {
            do {
                let match = try await ScanAPIClient.shared.lookupBarcode(
                    code: read.payload, symbology: read.symbology)
                text = String(match.description.prefix(ScanAPIClient.maxDescriptionLength))
                barcode = .found
                Haptics.success()
                UIAccessibility.post(notification: .announcement, argument: match.description)
            } catch {
                barcode = .failed(BarcodeLookup.message(for: error))
                UIAccessibility.post(notification: .announcement,
                                     argument: BarcodeLookup.message(for: error))
            }
        }
    }

    private func submit() {
        guard canSend else { return }
        onSubmit(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

// MARK: - Barcode

/// Where the Type it sheet's barcode lookup stands.
enum BarcodeLookup: Equatable {
    case idle, lookingUp, found
    case failed(String)

    /// The server's codes, worded here: its `detail` is English, and a
    /// translated app would show it as written.
    static func message(for error: Error) -> String {
        switch (error as? ScanAPIError)?.apiCode {
        case "barcode_not_found":
            return String(localized: "No match for that barcode. Type the title instead.")
        case "barcode_invalid":
            return String(localized: "That isn't a barcode SnapWorth can look up.")
        default:
            return String(localized: "Barcode lookup isn't available right now. Type the title instead.")
        }
    }
}

/// What VisionKit read: the digits, and its name for the symbology.
struct BarcodeRead: Equatable {
    let payload: String
    let symbology: String
}

/// The camera, full screen, until one barcode is read or Cancel.
struct BarcodeScannerSheet: View {
    let onFinish: (BarcodeRead?) -> Void
    /// Set once the cover is on screen: `startScanning()` throws when called
    /// before the scanner's view is in a window, and `try?` would swallow it.
    @State private var onScreen = false
    @State private var available = BarcodeScannerView.isAvailable
    /// "Type it instead" skips the camera prompt on purpose, so this can be
    /// the first use of the camera. Ask here rather than showing "Open
    /// Settings" for an app Settings has no Camera switch for yet.
    @State private var asking = AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                if available {
                    BarcodeScannerView(shouldScan: onScreen) { read in onFinish(read) }
                        .ignoresSafeArea()
                        .onAppear { onScreen = true }
                    Text("Point the camera at the barcode")
                        .font(.snapCaption.bold())
                        .foregroundStyle(Color.snapOnCharcoal)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.snapCameraScrim)
                        .clipShape(Capsule())
                        .padding(.bottom, 40)
                } else if asking {
                    Color.snapCharcoal.ignoresSafeArea()
                } else {
                    // Supported hardware with the camera refused or restricted.
                    Color.snapCharcoal.ignoresSafeArea()
                    CameraPermissionPlaceholder(
                        restricted: AVCaptureDevice.authorizationStatus(for: .video) == .restricted)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onFinish(nil) }
                        .foregroundStyle(Color.snapOnCharcoal)
                }
            }
        }
        .task {
            guard asking else { return }
            _ = await AVCaptureDevice.requestAccess(for: .video)
            available = BarcodeScannerView.isAvailable
            asking = false
        }
    }
}

/// VisionKit's live scanner, set to the retail barcodes books, games and
/// discs carry. Reports the first one it recognises, once.
struct BarcodeScannerView: UIViewControllerRepresentable {
    /// Starts the camera once true; see `BarcodeScannerSheet.onScreen`.
    let shouldScan: Bool
    let onRead: (BarcodeRead) -> Void

    /// The hardware can run it at all (A12 and later).
    static var isSupported: Bool { DataScannerViewController.isSupported }
    /// And may right now: camera allowed, not restricted.
    static var isAvailable: Bool { DataScannerViewController.isAvailable }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        guard shouldScan, !scanner.isScanning, !context.coordinator.reported else { return }
        do {
            try scanner.startScanning()
        } catch {
            Logger(subsystem: "eu.snapworth.app", category: "barcode")
                .error("scanner did not start: \(String(describing: error), privacy: .public)")
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController,
                                          coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onRead: onRead) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onRead: (BarcodeRead) -> Void
        /// One code per presentation: VisionKit keeps reporting what it sees.
        private(set) var reported = false

        init(onRead: @escaping (BarcodeRead) -> Void) { self.onRead = onRead }

        func dataScanner(_ scanner: DataScannerViewController,
                         didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !reported else { return }
            for item in addedItems {
                guard case .barcode(let code) = item,
                      let payload = code.payloadStringValue, !payload.isEmpty else { continue }
                reported = true
                scanner.stopScanning()
                Haptics.selection()
                onRead(BarcodeRead(payload: payload,
                                   symbology: Self.name(of: code.observation.symbology)))
                return
            }
        }

        /// The server's names (`scan/barcode.py`): only UPC-E changes how
        /// the digits are read.
        static func name(of symbology: VNBarcodeSymbology) -> String {
            switch symbology {
            case .upce: return "upce"
            case .ean8: return "ean8"
            default:    return "ean13"
            }
        }
    }
}

// MARK: - Permission placeholder

/// What stands in for the viewfinder when the camera cannot be used. Shared by
/// the scan screen and the tag camera (`TagCameraSheet`), so a refused or
/// restricted camera reads the same wherever the user meets it.
struct CameraPermissionPlaceholder: View {
    let restricted: Bool

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "video.slash")
                .snapSymbol(48, weight: .light)
                .foregroundStyle(Color.snapOnCharcoal.opacity(0.5))
                .accessibilityHidden(true)

            // Under Screen Time or an MDM profile the camera is not something
            // the user turned down, and telling them it is makes the app look
            // broken rather than restricted.
            Text(restricted
                 ? String(localized: "Camera access is restricted on this device")
                 : String(localized: "Camera access needed to scan items"))
                .font(.snapBody)
                .foregroundStyle(Color.snapOnCharcoal.opacity(0.8))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 40)
                .accessibilityAddTraits(.isHeader)

            PrimaryButton(title: "Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .frame(maxWidth: 200)
            .accessibilityHint(restricted
                               ? String(localized: "Opens iOS Settings, where Screen Time restrictions are changed")
                               : String(localized: "Opens iOS Settings so you can allow camera access"))
        }
    }

}

// MARK: - Corner accents for viewfinder
private struct CornerAccents: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let len: CGFloat = 24
            let thick: CGFloat = 3

            ZStack {
                // Top-left
                corner(at: CGPoint(x: 0, y: 0), hLen: len, vLen: len, thick: thick, angle: 0)
                // Top-right
                corner(at: CGPoint(x: w, y: 0), hLen: -len, vLen: len, thick: thick, angle: 0)
                // Bottom-left
                corner(at: CGPoint(x: 0, y: h), hLen: len, vLen: -len, thick: thick, angle: 0)
                // Bottom-right
                corner(at: CGPoint(x: w, y: h), hLen: -len, vLen: -len, thick: thick, angle: 0)
            }
        }
    }

    private func corner(at origin: CGPoint, hLen: CGFloat, vLen: CGFloat, thick: CGFloat, angle: CGFloat) -> some View {
        Path { path in
            path.move(to: CGPoint(x: origin.x + hLen, y: origin.y))
            path.addLine(to: origin)
            path.addLine(to: CGPoint(x: origin.x, y: origin.y + vLen))
        }
        .stroke(Color.snapOnCharcoal, lineWidth: thick)
    }
}

// MARK: - Camera chrome types (1.12.0)

/// What a sheet over the camera was closed to open, presented from its
/// `onDismiss`. See `ScanView.pendingAction`.
private enum ScanPendingAction: Equatable {
    case typeIt, extraPhotosPaywall, dailyGuess, upgrade, haul, rack, myFinds, storeLinkPaywall
}

/// The switcher's modes, in the order the system Camera would show them.
/// Only Photo stays on the scan screen; the others open their own flows.
private enum ScanMode: CaseIterable, Hashable {
    case photo, haul, rack, flip

    var title: Text {
        switch self {
        case .photo: return Text("Photo")
        case .haul: return Text("Haul")
        case .rack: return Text("Rack")
        case .flip: return Text("Flip")
        }
    }

    /// Flip is Thrift Flip, the profit check, and says so to VoiceOver: on
    /// its own, "Flip" is also the name of a tab.
    var accessibilityTitle: Text {
        switch self {
        case .flip: return Text("Thrift Flip")
        default: return title
        }
    }

    var accessibilityHint: Text? {
        switch self {
        case .photo: return nil
        case .haul: return Text("Scan a pile of items one after another, with a running total")
        case .rack: return Text("One photo of a rail or shelf, and the items most worth a closer look")
        case .flip: return Text("Check resale profit after fees before you buy")
        }
    }

    var isProOnly: Bool { self == .haul || self == .rack }
}

/// Photo · Haul · Rack · Flip, under the viewfinder like the system Camera's
/// mode labels: tap one, or swipe along the row. Photo is the screen itself,
/// so choosing another opens it — Haul and Rack behind their paywall for a
/// free user, as the entry pills they replace did — and the screen puts the
/// selection back on Photo once that flow covers the camera.
private struct ScanModeSwitcher: View {
    let selection: ScanMode
    let isPro: Bool
    /// Photos an earlier haul left waiting, valued or failed.
    let haulWaiting: Int
    let isDisabled: Bool
    let onSelect: (ScanMode) -> Void

    @State private var showStorageAlert = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row
            // Accessibility text sizes on a narrow phone.
            ScrollView(.horizontal, showsIndicators: false) { row }
        }
        .padding(.horizontal, 16)
        .simultaneousGesture(swipe)
        .snapAnimation(.easeInOut(duration: 0.2), value: selection)
        .alert("Haul", isPresented: $showStorageAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(AppError.storageUnavailable.errorDescription ?? "")
        }
    }

    private var row: some View {
        HStack(spacing: 6) {
            ForEach(ScanMode.allCases, id: \.self) { mode in
                modeButton(mode)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func modeButton(_ mode: ScanMode) -> some View {
        let selected = mode == selection
        return Button {
            choose(mode)
        } label: {
            HStack(spacing: 5) {
                mode.title
                if mode.isProOnly && !isPro {
                    EntryProBadge(compact: true)
                }
                if mode == .haul && haulWaiting > 0 {
                    Text(haulWaiting, format: .number)
                        .font(.dmSans(11, weight: .bold, relativeTo: .caption2))
                        .foregroundStyle(Color.snapOnAmber)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(Color.snapAmber, in: Capsule())
                }
            }
            .lineLimit(1)
            .font(.dmSans(14, weight: .semibold, relativeTo: .subheadline))
            .foregroundStyle(selected ? Color.snapCharcoal
                                      : Color.snapOnCharcoal.opacity(isDisabled ? 0.4 : 0.95))
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(selected ? Color.snapOnCharcoal : Color.snapCameraScrim, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .snapHitTarget()
        // One element per mode, read like a segment: "Haul, PRO, 3 waiting,
        // button", and "selected" on the current one.
        .accessibilityElement(children: .combine)
        .accessibilityLabel(mode.accessibilityTitle)
        .accessibilityValue(accessibilityValue(for: mode))
        .accessibilityHint(mode.accessibilityHint ?? Text(verbatim: ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func accessibilityValue(for mode: ScanMode) -> String {
        var parts: [String] = []
        if mode.isProOnly && !isPro { parts.append(String(localized: "PRO")) }
        if mode == .haul && haulWaiting > 0 { parts.append(String(localized: "\(haulWaiting) waiting")) }
        return parts.joined(separator: ", ")
    }

    private func choose(_ mode: ScanMode) {
        guard !isDisabled, mode != selection else { return }
        Haptics.selection()
        // On a fallback-store launch nothing Haul values could be kept, and
        // a dozen photos is a lot to lose at once.
        if mode == .haul && AppLaunchState.isRunningOnFallbackStore {
            showStorageAlert = true
            return
        }
        onSelect(mode)
    }

    /// A swipe along the row moves one mode, as in the Camera app. Only on
    /// the row: on the viewfinder it would fight the camera's own pinch and
    /// focus gestures.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > 40, abs(dx) > abs(value.translation.height) else { return }
                let modes = ScanMode.allCases
                guard let index = modes.firstIndex(of: selection) else { return }
                let next = dx < 0 ? index + 1 : index - 1
                guard modes.indices.contains(next) else { return }
                choose(modes[next])
            }
    }
}

/// The free tier's one capsule in the top bar: scans left today, or once
/// they are spent, when the next one is back. Tapping it opens
/// `ScanStatusSheet`, where the reminder, the streak and Upgrade to Pro are.
private struct ScanStatusCapsule: View {
    let remaining: Int
    let resetsAt: Date
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 5) {
                label
                Image(systemName: "chevron.down")
                    .snapSymbol(9, weight: .bold, relativeTo: .caption2)
                    .opacity(0.7)
                    .accessibilityHidden(true)
            }
            .font(.snapCaption.bold())
            .foregroundStyle(Color.snapOnCharcoal.opacity(0.9))
            .multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.snapCameraScrim)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .snapHitTarget()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(remaining == 0
            ? String(localized: "Next free scan at \(FreeScanCounter.resetClockTime(resetsAt))")
            : String(localized: "\(remaining) free scans left today"))
        .accessibilityHint("Shows your free scan details and Pro options")
    }

    @ViewBuilder
    private var label: some View {
        if remaining == 0 {
            Text("Next free scan at \(FreeScanCounter.resetClockTime(resetsAt))")
        } else {
            Text("\(remaining) free scans left today")
        }
    }
}

/// The status capsule's details, in a sheet sized to what it holds: the
/// free scan's return and its reminder, the streak, and Upgrade to Pro.
private struct ScanStatusSheet: View {
    let remaining: Int
    let resetsAt: Date
    let streak: Int
    let purchaseService: any PurchaseService
    let onUpgrade: () -> Void

    /// The content's measured height, which the detent follows. Grows with
    /// Dynamic Type; past the screen, the scroll view takes over.
    @State private var contentHeight: CGFloat = 260

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                    .font(.snapTitle)
                    .foregroundStyle(Color.snapEspresso)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                // The spent state's way back to tomorrow — see the control.
                if remaining == 0 {
                    FreeScanReminderControl(purchaseService: purchaseService)
                }

                // From two days on: one day is not a streak.
                if streak >= 2 {
                    Text("🔥 \(streak)-day streak")
                        .font(.snapBodyMedium)
                        .foregroundStyle(Color.snapEspresso)
                        .accessibilityLabel(String(localized: "\(streak) day scanning streak"))
                }

                PrimaryButton(title: "Upgrade to Pro", action: onUpgrade)
                    .accessibilityHint(remaining == 0
                        ? Text("You've used today's free scans. Opens subscription options.")
                        : Text(verbatim: ""))
            }
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GeometryReader { proxy in
                Color.clear
                    .onAppear { contentHeight = proxy.size.height }
                    .onChange(of: proxy.size.height) { _, height in contentHeight = height }
            })
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.snapBackground.ignoresSafeArea())
        .presentationDetents([.height(contentHeight)])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private var header: some View {
        if remaining == 0 {
            Text("Next free scan at \(FreeScanCounter.resetClockTime(resetsAt))")
        } else {
            Text("\(remaining) free scans left today")
        }
    }
}

/// One tap to be reminded when the free scan is back, in the status sheet.
///
/// A new free user spends the day's one scan, closes the intro paywall, and
/// used to be left with "Upgrade to Pro" alone — no time, no reminder (it is
/// opt-in and lived only in Settings → Notifications), and the one prompt
/// that asks for notification permission skipped because the paywall had
/// just been shown. One scan a day is a bet on day two, and nothing here
/// asked for it.
///
/// Shown only to free users, so the reminder it switches on is never Pro's.
private struct FreeScanReminderControl: View {
    /// With the model context, what the opt-in schedules everything else
    /// from, so the reminder it reads back is one the daily cap leaves.
    let purchaseService: any PurchaseService

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @State private var reminder: Reminder = .unknown

    enum Reminder: Equatable {
        /// Not read yet. Nothing is drawn rather than a guess.
        case unknown
        /// Off, or on while iOS has never been asked — a tap settles both.
        case offer
        case asking
        /// On and deliverable, with the next fire iOS actually holds.
        case set(Date?)
        /// On, and iOS refuses notifications: only Settings can change that,
        /// and saying "reminder set" would be a promise nothing keeps.
        case blocked
    }

    var body: some View {
        // A frame that is always there, so the task below runs while the
        // state is still unknown and nothing is drawn.
        VStack(alignment: .leading, spacing: 0) {
            control
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Re-read on every return to the app: permission and the toggle both
        // change in Settings, away from this screen. Not mid-tap, where the
        // system alert itself moves the scene phase.
        .task(id: scenePhase) {
            guard scenePhase == .active, reminder != .asking else { return }
            reminder = await Self.currentState()
        }
    }

    @ViewBuilder
    private var control: some View {
        switch reminder {
        case .unknown:
            EmptyView()
        case .offer, .asking:
            Button {
                Haptics.selection()
                Task { await remindMe() }
            } label: {
                Label("Remind me", systemImage: "bell")
                    .font(.snapBodyMedium)
                    .foregroundStyle(Color.snapTerracottaText)
            }
            .disabled(reminder == .asking)
            .snapHitTarget()
            .accessibilityHint("Turns on a reminder for when your free scan is back")
        case .set(let next):
            Label(next.map { String(localized: "Reminder set for \(Self.fireTime($0))") }
                      ?? String(localized: "Reminder on"),
                  systemImage: "bell.fill")
                .font(.snapBodyMedium)
                .foregroundStyle(Color.snapSageText)
        case .blocked:
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Label("Allow notifications in Settings", systemImage: "bell.slash")
                    .font(.snapBodyMedium)
                    .foregroundStyle(Color.snapTerracottaText)
            }
            .snapHitTarget()
            .accessibilityHint("Opens iOS Settings, where notifications are allowed")
        }
    }

    /// "Tue 6:00 PM". The reminder fires at the user's hour on the first day
    /// the scan is back, which can be the day after next (UTC days on an old
    /// backend, or a zone the server has yet to move to) — so the
    /// day is named, where the reset above it needs only a time.
    private static func fireTime(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    private static func currentState() async -> Reminder {
        let manager = NotificationManager.shared
        guard manager.isEnabled(.freeScan) else { return .offer }
        switch await manager.authorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            return .set(await manager.pendingFreeScanReminder())
        case .denied:
            return .blocked
        case .notDetermined:
            return .offer
        @unknown default:
            return .offer
        }
    }

    private func remindMe() async {
        reminder = .asking
        let manager = NotificationManager.shared
        let allowed = await manager.optInToFreeScanReminder(source: .scanSpent, context: modelContext,
                                                            purchaseService: purchaseService)
        reminder = allowed ? .set(await manager.pendingFreeScanReminder()) : .blocked
    }
}

// MARK: - More ways to scan

/// The alert as a result closes, once, before iOS asks for notifications.
///
/// A free user is offered the one reminder they have a use for today: when
/// the free scan is back. It used to offer everyone a monthly recap and
/// ledger nudges, to someone who had valued one item and listed none.
private struct NotificationPrimingAlert: ViewModifier {
    @Binding var isPresented: Bool
    let purchaseService: any PurchaseService
    @Environment(\.modelContext) private var modelContext

    private var isPro: Bool { purchaseService.isSubscribed }

    func body(content: Content) -> some View {
        content.alert(
            isPro ? Text("Stay on top of your flips")
                  : Text("Want a reminder when your free scan is back?"),
            isPresented: $isPresented
        ) {
            Button {
                // Read at the tap, before the Task: what was offered is what
                // is switched on.
                let freeScan = !isPro
                Task {
                    await NotificationManager.shared.enableFromPriming(
                        freeScan: freeScan, context: modelContext, purchaseService: purchaseService)
                }
            } label: {
                isPro ? Text("Enable notifications") : Text("Remind me")
            }
            Button("Not now", role: .cancel) {
                NotificationManager.shared.declinePriming()
            }
        } message: {
            if isPro {
                Text("We'll let you know when your monthly recap is ready and remind you to update your ledger. Functional only — no spam, and you can turn these off anytime in Settings.")
            } else {
                Text("One notification a day at most. You'll also get your finds' total on Sundays. Change the time or turn it off in Settings.")
            }
        }
    }
}

/// The ••• beside the shutter: the ways to scan that are not the camera's
/// Photo, Haul, Rack or Flip. Presents nothing itself — `onChoose` closes the
/// sheet and the scan screen presents the choice from its `onDismiss`.
private struct ScanMoreSheet: View {
    let isPro: Bool
    /// A scan is being captured or valued.
    let isBusy: Bool
    @Binding var extraPhotosOn: Bool
    /// Live Activities are on for the app, or a run is live to be ended.
    let showsThriftRun: Bool
    @Binding var isRunOn: Bool
    let onChoose: (ScanPendingAction) -> Void

    @Environment(\.dismiss) private var dismiss
    /// True until read, so the badge does not flash on for someone who has
    /// already played.
    @State private var playedToday = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    typeItRow
                    extraPhotosRow
                    dailyGuessRow
                }
                if showsThriftRun {
                    Section {
                        ThriftRunRow(isRunning: $isRunOn)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.snapBackground.ignoresSafeArea())
            .navigationTitle("More ways to scan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear(perform: refreshPlayed)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            refreshPlayed()
        }
    }

    private func refreshPlayed() {
        playedToday = DailyGuessRecord.load().hasPlayed(day: DailyGuess.dayNumber(for: Date()))
    }

    /// No photo needed: for a find already at home, an item behind glass, or
    /// a camera the user has not allowed.
    private var typeItRow: some View {
        Button {
            onChoose(.typeIt)
        } label: {
            ScanMoreRowLabel(
                title: Text("Type it instead"),
                subtitle: BarcodeScannerView.isSupported
                    ? Text("Describe the item, or scan a barcode")
                    : Text("Values an item from a description instead of a photo"),
                systemImage: "keyboard")
        }
        .disabled(isBusy)
        .listRowBackground(Color.snapCard)
    }

    /// A switch for Pro, kept between launches (`ScanView.extraPhotosKey`);
    /// for anyone else, the way to the paywall — the server reads close-ups
    /// for Pro only. `ExtraPhotosToggle` keeps the same rule.
    @ViewBuilder
    private var extraPhotosRow: some View {
        let label = ScanMoreRowLabel(
            title: Text("Extra photos"),
            subtitle: Text("When on, you can add a tag or label photo and a flaw photo before each scan"),
            systemImage: "plus.square.on.square")
        if isPro {
            Toggle(isOn: $extraPhotosOn) { label }
                .tint(Color.snapTerracottaFill)
                .disabled(isBusy)
                .onChange(of: extraPhotosOn) { _, _ in Haptics.selection() }
                .listRowBackground(Color.snapCard)
        } else {
            Button {
                onChoose(.extraPhotosPaywall)
            } label: {
                HStack(spacing: 8) {
                    label
                    EntryProBadge()
                }
            }
            .disabled(isBusy)
            .accessibilityHint("A Pro feature. Opens subscription options.")
            .listRowBackground(Color.snapCard)
        }
    }

    /// Marked with words until today is played, not only with a colour.
    private var dailyGuessRow: some View {
        Button {
            onChoose(.dailyGuess)
        } label: {
            HStack(spacing: 8) {
                ScanMoreRowLabel(
                    title: Text("Daily guess"),
                    subtitle: Text("Guess what today's item resells for. Never uses a scan."),
                    systemImage: "dollarsign.circle")
                if !playedToday {
                    Text("Not played today")
                        .font(.dmSans(11, weight: .bold, relativeTo: .caption2))
                        .foregroundStyle(Color.snapOnAmber)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.snapAmber, in: Capsule())
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityValue(playedToday ? String(localized: "Played today")
                                        : String(localized: "Not played today"))
        .listRowBackground(Color.snapCard)
    }
}

/// A row of the More ways to scan sheet: a symbol, a title, and a line on
/// what it does.
private struct ScanMoreRowLabel: View {
    let title: Text
    let subtitle: Text
    let systemImage: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .snapSymbol(20)
                .foregroundStyle(Color.snapTerracottaText)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.snapBodyMedium)
                    .foregroundStyle(Color.snapEspresso)
                subtitle
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

// MARK: - Thrift run

/// Starts and ends the Live Activity, in More ways to scan.
///
/// Deliberately one control rather than a start button and a separate end
/// button somewhere else: a run you cannot see how to stop is a run people
/// stop trusting. (`ThriftRunIndicator` on the camera also ends one.)
private struct ThriftRunRow: View {
    @Binding var isRunning: Bool

    /// Set when `start()` came back false. Reading the state back afterwards
    /// keeps the *button* honest — it does not claim a run that never began —
    /// but it left the tap itself completely silent: the label stayed "Start a
    /// run", nothing appeared on the Lock Screen, and nothing said why.
    @State private var startRefused = false

    var body: some View {
        Button {
            Haptics.selection()
            Task {
                if isRunning {
                    await ThriftRunController.end()
                    startRefused = false
                } else {
                    // `start` returns false when the system refuses:
                    // permission revoked between the availability check and
                    // the request, or too many Activities live.
                    let started = ThriftRunController.start()
                    startRefused = !started
                    if !started {
                        Haptics.failure()
                        // Spoken, not just drawn. The line below appears where
                        // there was nothing a moment ago, and a VoiceOver user
                        // who just activated this has no reason to look for it.
                        UIAccessibility.post(
                            notification: .announcement,
                            argument: String(localized:
                                "Couldn't start the run. Check Live Activities in Settings."))
                    }
                }
                // Read back rather than toggling: a button that lies about
                // its own state is how a user ends up with two runs.
                isRunning = ThriftRunController.isRunning
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ScanMoreRowLabel(
                    title: isRunning ? Text("End run") : Text("Start a thrift run"),
                    subtitle: isRunning
                        ? Text("Removes the running total from your Lock Screen")
                        : Text("Shows a running total of this trip on your Lock Screen"),
                    systemImage: isRunning ? "stop.circle" : "play.circle")
                if startRefused {
                    Text("Couldn't start — check Live Activities in Settings")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapTerracottaText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 42)
                        .transition(.opacity)
                }
            }
        }
        .accessibilityLabel(isRunning
                            ? String(localized: "End thrift run")
                            : String(localized: "Start a thrift run"))
        .accessibilityHint(isRunning
                           ? String(localized: "Removes the running total from your Lock Screen")
                           : String(localized: "Shows a running total of this trip on your Lock Screen"))
        .listRowBackground(Color.snapCard)
        .snapAnimation(.easeInOut(duration: 0.2), value: startRefused)
        .onAppear { isRunning = ThriftRunController.isRunning }
    }
}

/// While a run is live: a small capsule in the top bar, so it can be seen
/// from the camera, with End run one tap behind it in a menu.
private struct ThriftRunIndicator: View {
    @Binding var isRunning: Bool

    var body: some View {
        Menu {
            Button(role: .destructive) {
                Haptics.selection()
                Task {
                    await ThriftRunController.end()
                    isRunning = ThriftRunController.isRunning
                }
            } label: {
                Label("End run", systemImage: "stop.circle")
            }
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(Color.snapSage)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
                Text("Run on")
            }
            .font(.snapCaption.bold())
            .foregroundStyle(Color.snapOnCharcoal.opacity(0.9))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.snapCameraScrim)
            .clipShape(Capsule())
        }
        .snapHitTarget()
        .accessibilityHint("Removes the running total from your Lock Screen")
    }
}

/// The amber mark on an entry a free user would meet the paywall behind:
/// "PRO", or a padlock in the same amber where the row is short of room.
struct EntryProBadge: View {
    var compact = false

    var body: some View {
        Group {
            if compact {
                Image(systemName: "lock.fill")
                    .snapSymbol(8, weight: .bold, relativeTo: .caption2)
                    .padding(3)
                    .accessibilityLabel(Text("PRO"))
            } else {
                Text("PRO")
                    .font(.dmSans(10, weight: .bold, relativeTo: .caption2))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
            }
        }
        .foregroundStyle(Color.snapOnAmber)
        .background(Color.snapAmber)
        .clipShape(Capsule())
        .fixedSize()
    }
}

// MARK: - Haul mode (#93)

/// The Haul session and its cover, as a modifier: two more presentations
/// inline would push `ScanView.body` over the type-checker's budget.
private struct HaulPresentation: ViewModifier {
    @Binding var isPresented: Bool
    @Binding var session: HaulSession?
    let purchaseService: any PurchaseService
    let makeRepository: () -> ScanRepository

    func body(content: Content) -> some View {
        content
            .task {
                if session == nil {
                    session = HaulSession.live(purchaseService: purchaseService,
                                               repository: makeRepository())
                }
            }
            .fullScreenCover(isPresented: $isPresented) {
                if let session {
                    HaulView(session: session, purchaseService: purchaseService)
                }
            }
    }
}
