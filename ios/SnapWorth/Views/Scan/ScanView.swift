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
    /// entry pill can show what is still waiting from an earlier haul.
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

    /// The Extra photos switch (1.9.2) — see `ExtraPhotosToggle`.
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

    /// The library and Flip buttons beside the shutter: glass on iOS 26.
    private let sideControlShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    /// Anything presented on top of the camera. See the `onChange` below.
    private var isCameraObscured: Bool {
        showResult || showThriftFlip || showNotifPriming || vm.showPaywall || showHaul || showRack
            || showTypeIt || showDailyGuess || showExtraPhotos
    }

    var body: some View {
        cameraScreen
        .snapResultPresentation(isPresented: $showResult, onDismiss: {
            // Runs whether the user taps "Done" or swipes down
            vm.reset()
            cameraManager.capturedImage = nil

            // Closed by a deep link to another tab: nothing more to show here.
            if dismissedForRoute {
                dismissedForRoute = false
                return
            }

            // No paywall follows the first result any more: it offers Pro on
            // a card inside the result (`FirstResultOfferCard`). The
            // full-screen one that opened here as the sheet closed had 100
            // views and no trial or purchase in the 28 days to 17 Nov 2026.
            //
            // A moment of demonstrated value — prime for notifications once,
            // only if never decided.
            Task {
                if await NotificationManager.shared.shouldPrimeAfterScan() {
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
            showDailyGuess = true
        }
        // The trial tip (`TrialTip`), the same way: the tab is already
        // selected and whatever was over it cleared.
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenHaul)) { _ in
            openHaul()
        }
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenRack)) { _ in
            openRack()
        }
        // `snapworth://pro`, from the App Store. A subscriber already has
        // what the page was selling, and lands on the camera.
        .onReceive(NotificationCenter.default.publisher(for: .snapOpenPaywall)) { _ in
            // Not over a Haul: the paywall hangs off this view, which is
            // already presenting the Haul cover, so SwiftUI would drop it.
            guard !purchaseService.isSubscribed, !showHaul else { return }
            vm.paywallTrigger = .storeLink
            vm.showPaywall = true
        }
        // Every way in, the entry row's, a purchase's and the tip's: a
        // feature that has been opened gets no tip.
        .onChange(of: showHaul) { _, open in
            if open { TrialTip.markOpened(.haul) }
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
        .alert("Stay on top of your flips", isPresented: $showNotifPriming) {
            Button("Enable notifications") {
                Task {
                    await NotificationManager.shared.enableFromPriming(
                        context: modelContext, purchaseService: purchaseService)
                }
            }
            Button("Not now", role: .cancel) {
                NotificationManager.shared.declinePriming()
            }
        } message: {
            Text("We'll let you know when your monthly recap is ready and remind you to update your ledger. Functional only — no spam, and you can turn these off anytime in Settings.")
        }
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
                // Top bar
                HStack(alignment: .firstTextBaseline) {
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

                    // Free scan counter / upgrade CTA
                    if !purchaseService.isSubscribed {
                        // Server's figure when it has told us; local estimate
                        // otherwise. Reading the compiled-in limit alone showed
                        // "3 free scans left today" against a server enforcing 1.
                        let remaining = vm.freeScansRemaining
                        if remaining == 0 {
                            Button { vm.paywallTrigger = .upgradeButton; vm.showPaywall = true } label: {
                                Text("Upgrade to Pro")
                                    .font(.snapCaption.bold())
                                    .foregroundStyle(Color.snapOnAccent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.snapTerracottaFill)
                                    .clipShape(Capsule())
                            }
                            .snapHitTarget()
                            .accessibilityLabel("Upgrade to Pro")
                            .accessibilityHint("You've used today's free scans. Opens subscription options.")
                        } else {
                            Text("\(remaining) free scans left today")
                                .font(.snapCaption)
                                .foregroundStyle(Color.snapOnCharcoal.opacity(0.8))
                                .multilineTextAlignment(.trailing)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.snapCameraScrim)
                                .clipShape(Capsule())
                                .accessibilityLabel(
                                    String(localized: "\(remaining) free scans left today"))
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                // The spent state's way back to tomorrow — see the row.
                if !purchaseService.isSubscribed && vm.freeScansRemaining == 0 {
                    FreeScanReturnRow(resetsAt: FreeScanCounter.nextReset(),
                                      purchaseService: purchaseService)
                        .padding(.horizontal, 20)
                        .padding(.top, 6)
                }

                // Streak: shown from two days on, for every tier. One day is
                // not a streak, and a "1-day streak" badge reads as a taunt.
                if vm.streak >= 2 {
                    HStack {
                        Spacer()
                        Text("🔥 \(vm.streak)-day streak")
                            .font(.snapCaption.bold())
                            .foregroundStyle(Color.snapOnCharcoal.opacity(0.9))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.snapCameraScrim)
                            .clipShape(Capsule())
                            .accessibilityLabel(
                                String(localized: "\(vm.streak) day scanning streak"))
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
                }

                // Thrift run. Hidden entirely when Live Activities are off for
                // the app — a button that silently does nothing is worse than
                // no button, and `Activity.request` throws in exactly that case.
                if isRunAvailable {
                    ThriftRunControl(isRunning: $isRunOn)
                        .padding(.horizontal, 20)
                        .padding(.top, 6)
                }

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

                // No photo needed: for a find already at home, an item behind
                // glass, or a camera the user has not allowed.
                HStack(spacing: 8) {
                    Button { showTypeIt = true } label: {
                        Label("Type it instead", systemImage: "keyboard")
                            .font(.snapCaption.bold())
                            .foregroundStyle(Color.snapOnCharcoal)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.snapCameraScrim)
                            .clipShape(Capsule())
                    }
                    .disabled(vm.isAnalyzing || captureInFlight)
                    .snapHitTarget()
                    .accessibilityHint("Values an item from a description instead of a photo")

                    ExtraPhotosToggle(isOn: $extraPhotosOn, isPro: purchaseService.isSubscribed,
                                      isDisabled: vm.isAnalyzing || captureInFlight,
                                      onLocked: openExtraPhotosPaywall)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                Spacer()

                ScanEntryRow(
                    isPro: purchaseService.isSubscribed,
                    haulWaiting: (haul?.pendingCount ?? 0) + (haul?.failedCount ?? 0),
                    isDisabled: vm.isAnalyzing || captureInFlight,
                    isPresentingDailyGuess: showDailyGuess,
                    onHaul: openHaul,
                    onRack: openRack,
                    onDailyGuess: { showDailyGuess = true }
                )
                .padding(.bottom, 16)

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

                    // Thrift Flip — decide buy/skip while thrifting
                    Button {
                        showThriftFlip = true
                    } label: {
                        VStack(spacing: 1) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .snapSymbol(20, weight: .light)
                            Text("Flip")
                                .font(.dmSans(9, weight: .semibold, relativeTo: .caption2))
                        }
                        .foregroundStyle(Color.snapOnCharcoal.opacity(isAnalyzing ? 0.4 : 1))
                        .frame(width: 52, height: 52)
                        .snapGlass(in: sideControlShape,
                                   fallback: Color.snapOnCharcoal.opacity(isAnalyzing ? 0.1 : 0.2))
                    }
                    .disabled(vm.isAnalyzing)
                    .snapHitTarget()
                    .accessibilityLabel("Thrift Flip")
                    .accessibilityHint("Check resale profit after fees before you buy")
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
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            // Both of these can change while the app is not running: a run can
            // end from the Lock Screen, and Live Activities can be switched
            // off for the app in Settings. This view never disappeared, so
            // nothing else would re-read them.
            isRunOn = ThriftRunController.isRunning
            isRunAvailable = ThriftRunController.isAvailable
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
        .onDisappear { cameraManager.stopSession() }
        // A sheet or cover presented *over* this view does not fire its
        // `onDisappear`, so the full photo-preset capture pipeline — sensor,
        // ISP and a 30fps preview — kept running behind the result sheet, the
        // paywall and Thrift Flip, for however long the user spent reading or
        // typing. Thrift Flip then started a second session on top of it.
        .onChange(of: isCameraObscured) { _, obscured in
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

// MARK: - Thrift run control

/// Starts and ends the Live Activity from the scan screen.
///
/// Deliberately one control rather than a start button and a separate end
/// button somewhere else: a run you cannot see how to stop is a run people
/// stop trusting.
private struct ThriftRunControl: View {
    @Binding var isRunning: Bool

    /// Set when `start()` came back false. Reading the state back afterwards
    /// keeps the *button* honest — it does not claim a run that never began —
    /// but it left the tap itself completely silent: the label stayed "Start a
    /// run", nothing appeared on the Lock Screen, and nothing said why. The
    /// comment below has always claimed this control avoids "a button that
    /// silently does nothing", and until now that was only half true.
    @State private var startRefused = false

    var body: some View {
        HStack {
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Button {
                    Haptics.selection()
                    Task {
                        if isRunning {
                            await ThriftRunController.end()
                            startRefused = false
                        } else {
                            // `start` returns false when the system refuses:
                            // permission revoked between the availability
                            // check and the request, or too many Activities
                            // live. The return used to be discarded.
                            let started = ThriftRunController.start()
                            startRefused = !started
                            if !started {
                                Haptics.failure()
                                // Spoken, not just drawn. The line below
                                // appears where there was nothing a moment
                                // ago, and a VoiceOver user who just activated
                                // this button has no reason to go looking for
                                // it.
                                UIAccessibility.post(
                                    notification: .announcement,
                                    argument: String(localized:
                                        "Couldn't start the run. Check Live Activities in Settings."))
                            }
                        }
                        // Read back rather than toggling: a button that lies
                        // about its own state is how a user ends up with two
                        // runs.
                        isRunning = ThriftRunController.isRunning
                    }
                } label: {
                    Label(isRunning ? String(localized: "End run")
                                    : String(localized: "Start a run"),
                          systemImage: isRunning ? "stop.circle.fill" : "play.circle.fill")
                        .font(.snapCaption.bold())
                        .foregroundStyle(Color.snapOnCharcoal.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.snapCameraScrim)
                        .clipShape(Capsule())
                }
                .snapHitTarget()
                .accessibilityLabel(isRunning
                                    ? String(localized: "End thrift run")
                                    : String(localized: "Start a thrift run"))
                .accessibilityHint(isRunning
                                   ? String(localized: "Removes the running total from your Lock Screen")
                                   : String(localized: "Shows a running total of this trip on your Lock Screen"))

                if startRefused {
                    Text("Couldn't start — check Live Activities in Settings")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapOnCharcoal.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.snapCameraScrim)
                        .clipShape(Capsule())
                        .transition(.opacity)
                }
            }
        }
        .snapAnimation(.easeInOut(duration: 0.2), value: startRefused)
        .onAppear { isRunning = ThriftRunController.isRunning }
    }
}

// MARK: - The free scan's return

/// What the spent state says besides "Upgrade to Pro": when the free scan is
/// back, and one tap to be reminded.
///
/// A new free user spends the day's one scan, closes the intro paywall, and
/// used to be left with that capsule alone — no time, no reminder (it is
/// opt-in and lived only in Settings → Notifications), and the one prompt
/// that asks for notification permission skipped because the paywall had
/// just been shown. One scan a day is a bet on day two, and nothing here
/// asked for it.
///
/// Shown only to free users, so the reminder it switches on is never Pro's.
/// Its own struct for the reason `resultSheet` is extracted: `body` is one
/// expression near the type-checker's budget.
private struct FreeScanReturnRow: View {
    let resetsAt: Date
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
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { resetLabel; reminderControl }
                VStack(alignment: .trailing, spacing: 6) { resetLabel; reminderControl }
            }
        }
        // Re-read on every return to the app: permission and the toggle both
        // change in Settings, away from this screen. Not mid-tap, where the
        // system alert itself moves the scene phase.
        .task(id: scenePhase) {
            guard scenePhase == .active, reminder != .asking else { return }
            reminder = await Self.currentState()
        }
    }

    private var resetLabel: some View {
        Text("Next free scan at \(FreeScanCounter.resetClockTime(resetsAt))")
            .font(.snapCaption)
            .foregroundStyle(Color.snapOnCharcoal.opacity(0.9))
            .multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.snapCameraScrim)
            .clipShape(Capsule())
    }

    @ViewBuilder
    private var reminderControl: some View {
        switch reminder {
        case .unknown:
            EmptyView()
        case .offer, .asking:
            Button {
                Haptics.selection()
                Task { await remindMe() }
            } label: {
                capsule(Label("Remind me", systemImage: "bell"))
            }
            .disabled(reminder == .asking)
            .snapHitTarget()
            .accessibilityHint("Turns on a reminder for when your free scan is back")
        case .set(let next):
            capsule(Label(next.map { String(localized: "Reminder set for \(Self.fireTime($0))") }
                              ?? String(localized: "Reminder on"),
                          systemImage: "bell.fill"))
        case .blocked:
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                capsule(Label("Allow notifications in Settings", systemImage: "bell.slash"))
            }
            .snapHitTarget()
            .accessibilityHint("Opens iOS Settings, where notifications are allowed")
        }
    }

    private func capsule(_ label: Label<Text, Image>) -> some View {
        label
            .font(.snapCaption.bold())
            .foregroundStyle(Color.snapOnCharcoal.opacity(0.9))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.snapCameraScrim)
            .clipShape(Capsule())
    }

    /// "Tue 6:00 PM". The reminder fires at the user's hour on the first day
    /// the scan is back, which west of UTC can be the day after next — so the
    /// day is named, where the reset beside it needs only a time.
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

// MARK: - Entry row

/// Haul, Rack and Daily guess, above the shutter.
///
/// Without Pro, the two "PRO" capsules made the row about 400 pt wide at the
/// default text size, past the edge of a 6.1" phone once Daily guess joined
/// it, and the HStack squeezed Haul until its badge wrapped. ViewThatFits
/// tries the row as it was, then with a padlock in place of each "PRO", then
/// with Daily guess on a row of its own, so nothing is clipped at any width or
/// text size.
private struct ScanEntryRow: View {
    let isPro: Bool
    let haulWaiting: Int
    let isDisabled: Bool
    let isPresentingDailyGuess: Bool
    let onHaul: () -> Void
    let onRack: () -> Void
    let onDailyGuess: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                haulPill(compact: false)
                rackPill(compact: false)
                dailyGuessPill
            }
            HStack(spacing: 8) {
                haulPill(compact: true)
                rackPill(compact: true)
                dailyGuessPill
            }
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    haulPill(compact: true)
                    rackPill(compact: true)
                }
                dailyGuessPill
            }
        }
        .padding(.horizontal, 16)
    }

    private func haulPill(compact: Bool) -> some View {
        HaulEntryPill(isPro: isPro, compactBadge: compact, waiting: haulWaiting,
                      isDisabled: isDisabled, action: onHaul)
    }

    private func rackPill(compact: Bool) -> some View {
        RackEntryPill(isPro: isPro, compactBadge: compact, isDisabled: isDisabled, action: onRack)
    }

    private var dailyGuessPill: some View {
        DailyGuessPill(isDisabled: isDisabled, isPresenting: isPresentingDailyGuess,
                       action: onDailyGuess)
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

/// The way into Haul mode, above the shutter.
///
/// One capsule rather than an "Item | Haul" switch: the "Item" half would
/// never change anything on this screen and would have no counterpart inside
/// Haul. Its own struct for the reason `resultSheet` is extracted — `body` is
/// one expression near the type-checker's budget.
private struct HaulEntryPill: View {
    let isPro: Bool
    var compactBadge = false
    /// Photos an earlier haul left waiting: to be valued, or — failed — for
    /// the user's Try again or Remove, which are only offered inside.
    let waiting: Int
    let isDisabled: Bool
    let action: () -> Void

    @State private var showStorageAlert = false

    var body: some View {
        Button {
            Haptics.selection()
            // On a fallback-store launch nothing Haul values could be kept,
            // and a dozen photos is a lot to lose at once.
            if AppLaunchState.isRunningOnFallbackStore {
                showStorageAlert = true
            } else {
                action()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "square.stack.3d.up.fill")
                    .snapSymbol(13, weight: .semibold, relativeTo: .footnote)
                    .accessibilityHidden(true)
                Text("Haul")
                if !isPro {
                    EntryProBadge(compact: compactBadge)
                }
                if waiting > 0 {
                    Text("\(waiting) waiting")
                        .font(.snapCaption)
                        .foregroundStyle(Color.snapOnCharcoal.opacity(0.85))
                }
            }
            .lineLimit(1)
            .font(.snapCaption.bold())
            .foregroundStyle(Color.snapOnCharcoal.opacity(isDisabled ? 0.4 : 0.95))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Color.snapCameraScrim)
            .clipShape(Capsule())
        }
        .disabled(isDisabled)
        .snapHitTarget()
        .accessibilityElement(children: .combine)
        .accessibilityHint("Scan a pile of items one after another, with a running total")
        .alert("Haul", isPresented: $showStorageAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(AppError.storageUnavailable.errorDescription ?? "")
        }
    }
}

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
