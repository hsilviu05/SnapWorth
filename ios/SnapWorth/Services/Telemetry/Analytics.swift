import Foundation

// ═══════════════════════════════════════════════════════════════════
// MARK: - Funnel definition (single source of truth for event names)
// ═══════════════════════════════════════════════════════════════════

/// Every analytics event the app can emit. This enum **is** the funnel
/// definition — wire names and parameters live here and nowhere else, so an
/// event name can never drift between call sites.
///
/// The launch funnel, in order:
///   app_opened → onboarding_started → onboarding_completed →
///   scan_started → scan_result_shown → free_scan_limit_hit →
///   paywall_viewed → purchase_completed / paywall_dismissed
///
/// **Day-0 is a parameter, not a second set of events.** Six events carry
/// `is_first`, so a first-run funnel is the same query with one filter rather
/// than a parallel family of `first_*` names that a future call site could
/// forget to emit. `ScanTally` decides what "first" means, in one place:
/// `isFirstScan()` for an event read before the scan is recorded,
/// `isFirstRun()` for one that can only fire after it.
///
/// Rules: no PII ever. Categories come from the fixed `ScanCategory` enum;
/// amounts and item names are never included.
enum AnalyticsEvent {
    // ── Launch funnel ────────────────────────────────────────────────
    case appOpened
    /// The first onboarding slide appeared. Fires once per install, before
    /// anything else the user could do — onboarding had no instrumentation at
    /// all until now, so a user who never reached the camera was invisible.
    case onboardingStarted
    /// Onboarding ended, and how: `finished` agreed and went to the camera,
    /// `typed` to a description. `skipped` used the Skip control, gone since
    /// 1.12.1, when the AI consent became the last page.
    case onboardingCompleted(via: OnboardingExit)
    case scanStarted(isFirst: Bool)
    case scanCompleted(success: Bool, category: ScanCategory?)
    /// A valuation was actually put in front of the user. Distinct from
    /// `scan_completed`, which fires when the response arrives: between the two
    /// sit persistence, encoding and sheet presentation.
    case scanResultShown(isFirst: Bool)
    case scanFailed(reason: ScanFailureReason, isFirst: Bool)
    /// The user's Nth successful scan, at the rungs in `ScanTally.milestones`.
    case scanCountMilestone(count: Int)
    case freeScanLimitHit
    /// A scan advanced (or restarted) the day streak. Bucketed, never exact.
    case scanStreak(bucket: String)
    case paywallViewed(trigger: PaywallTrigger, isFirst: Bool)
    /// The paywall closed without a purchase. Pairs with `paywall_viewed` to
    /// give a look-to-buy rate; a purchase closes it through
    /// `purchase_completed` instead and does not emit this.
    case paywallDismissed(trigger: PaywallTrigger)
    /// The three purchase events carry the paywall's `trigger`, as
    /// `paywall_viewed` and `paywall_dismissed` always have. Without it,
    /// conversion could be read per entry point only by joining a purchase to
    /// the view before it, and a user who opened two paywalls made the join a
    /// guess.
    case purchaseStarted(productID: String, isFirst: Bool, trigger: PaywallTrigger)
    /// Fires on the confirmed StoreKit transaction — never on a button tap.
    case purchaseCompleted(productID: String, isFirst: Bool, trigger: PaywallTrigger)
    case purchaseFailed(productID: String, reason: String, trigger: PaywallTrigger)
    case restoreCompleted
    /// StoreKit shows a subscription the server would not honour, or the
    /// routine sync that tells the server failed. `reason` is a fixed bucket
    /// (`EntitlementSyncFailure`). Until this existed a subscriber sent to the
    /// paywall by a failed sync left no trace anywhere the operator looks.
    case entitlementSyncFailed(reason: String)
    case shareCardOpened
    case shareCardShared(activityType: String?)
    /// "Guess the price": the estimate was revealed in the game, with or
    /// without the user having typed a guess first.
    case guessRevealed(withGuess: Bool)
    /// A guess card left through the share sheet: "pair" (question + reveal),
    /// "guess" (question only) or "reveal".
    case guessCardShared(style: String)
    /// The daily guess-the-price game (#411) was played. `verdict` is
    /// `DailyGuess.Verdict` and `streak` a `DailyGuess.streakBucket`. Its
    /// share card is `guess_card_shared` with style "daily".
    case dailyGuessPlayed(verdict: String, streak: String)
    /// A label close-up was sent with a re-read (#88).
    case tagPhotoAdded(succeeded: Bool)
    /// A re-read with the user's correction of what the item is (1.11). No
    /// text, ever: the categories before and after from `ScanCategory`,
    /// whether the brand changed, and which way the expected price moved —
    /// enough to see which categories get misread and what fixing it does to
    /// the number, without anything the user typed. `via` is how the name
    /// was given: `typed`, or `alternative` for a "Could also be" choice.
    case identityCorrected(succeeded: Bool, before: ScanCategory?, after: ScanCategory?,
                           brandChanged: Bool, valueMove: String, via: IdentityCorrectionSource)
    /// A free user's first-week fix (1.13) came back free: the server took
    /// it without spending a scan (`X-Free-Fix: applied`). Which fix it was,
    /// and nothing else — never the name typed or chosen.
    case freeFixUsed(kind: FreeFixKind)
    /// Haul's "Offer for the lot" (1.11) was shown, with how many valued
    /// items the haul had. Never an amount.
    case lotOfferShown(items: Int)
    /// The answer to "Where did you hear about SnapWorth?" (1.11), asked
    /// once; nil when it was skipped. One fixed value, never text.
    case heardAbout(source: HeardAboutSource?)
    /// A box under "What a photo can't show" was ticked or unticked (1.11).
    case conditionIssueMarked(issue: ConditionIssue, present: Bool)
    /// A scan answered with close-ups taken beside the item photo (1.9.2):
    /// which of the two came.
    case extraPhotosScanned(tag: Bool, flaws: Bool)

    // ── Snap → Sell ──────────────────────────────────────────────────
    case listingGenerated(marketplace: String)
    case listingPhotoCleaned(marketplace: String)
    /// A listing reached the clipboard. `marketplace` is the generated
    /// listing's, or "draft" for the plain draft on every result.
    case listingCopied(marketplace: String)
    /// A generated listing left through the share sheet (completed, not
    /// merely opened).
    case listingShared(marketplace: String)
    /// "Open <marketplace>" under a generated listing.
    case marketplaceOpened(marketplace: String)
    /// "Check sold prices on eBay" under the estimate: eBay's own search for
    /// sold listings like the item. Not `marketplace_opened`, which is the
    /// sell flow.
    case soldListingsOpened

    // ── Widgets ──────────────────────────────────────────────────────
    /// The app was opened from a widget, Live Activity or control. `source`
    /// is a `WidgetSource` — a closed set, never the raw query.
    case widgetOpened(source: String)
    /// Once a day: how many of this app's widgets are placed, bucketed, and
    /// which kinds.
    case widgetsInstalled(count: String, kinds: String)
    /// The app was opened from the App Store: Open on a custom product page
    /// or an in-app event whose deep link carries `src=cpp_…` or `event_…`.
    /// `route` is the URL's host, already one the router knows; the campaign
    /// is a `StoreCampaign`, never the raw query.
    case storeLinkOpened(route: String, campaign: StoreCampaign)

    // ── Referrals (#97) ──────────────────────────────────────────────
    //
    // Taps, named as taps. These were `referral_shared`, `referral_redeemed`
    // and `referral_rewarded`, and none of them was what it said: the first
    // fired on the Share button before the sheet opened, the second when the
    // server accepted a code and before Apple's sheet, the third on the
    // Redeem button. An offer-code redemption never passes through the app's
    // purchase flow, so the app cannot see one at all — the server counts
    // redemptions, rewards and paid periods (RUNBOOK §18). Renamed before
    // referrals were ever switched on, so no dashboard held the old names.

    /// The Share invite button was tapped; the share sheet opened.
    case referralShareOpened
    /// The server accepted a friend's invite code and the app opened Apple's
    /// redemption page. Not a redemption: the friend can still cancel there.
    case referralCodeAccepted
    /// Apple's redemption page was opened for a week the user earned.
    /// `source` is `alert` (the "You earned a week" alert) or `invite_screen`.
    case referralRewardOpened(source: String)

    // ── Thrift Flip ──────────────────────────────────────────────────
    case thriftFlipCalculated(verdict: String)

    // ── Easter eggs ──────────────────────────────────────────────────
    /// The rare-find reveal was put on screen (see `RareFind`). Deliberately
    /// no parameters: not the item, not the estimate, and not which of the
    /// random lines were drawn. The detection that earned it ran on-device and
    /// sent nothing anywhere.
    case rareFindEasterEggShown

    // ── Haul mode (#93) ──────────────────────────────────────────────
    /// The haul summary was reached. `items` is a bucket from
    /// `haulSizeBucket`, never the count — see there.
    ///
    /// Counts valued *and* still-pending photos: a haul whose last few are
    /// waiting out a rate limit is still a haul of that size, and the pending
    /// ones are valued, saved and counted as scans when they land. Counting
    /// only the valued ones would shrink exactly the hauls big enough to hit
    /// the limit.
    ///
    /// Once per haul at its first Finish, so a kill from the switcher does
    /// not lose it. A haul that grows into a larger bucket after "Keep
    /// scanning" reports again with `revised_from`, the bucket it replaces:
    /// hauls are the events without it, and each revision moves one haul
    /// from `revised_from` to `items`.
    case haulCompleted(itemsBucket: String, revisedFrom: String? = nil)
    /// The haul left through the share sheet. Only a completed share.
    /// `format` is `card` (the one story card) or `slideshow` (#409).
    case haulShared(format: HaulShareFormat)

    // ── Legit check (#90) ────────────────────────────────────────────
    /// A check came back. `verdict` is the closed set only
    /// (`LegitVerdict`) — never a reason, the brand or the item.
    case legitCheckCompleted(verdict: LegitVerdict)

    // ── Rack scan (#89) ──────────────────────────────────────────────
    /// A rack read came back. `candidates` is how many items it pinned,
    /// `0` to `3` (`RackGeometry.countBucket`) — never what they were.
    case rackScanCompleted(candidates: String)
    /// "Scan this one" under a pinned candidate. `rank` is `1` to `3`.
    case rackCandidateChosen(rank: String)

    // ── My Flips ledger ──────────────────────────────────────────────
    case ledgerItemMarkedSold
    /// The step before a sale, which the funnel could not see: only `sold`
    /// was recorded. Named to pair with `ledger_item_marked_sold`.
    case ledgerItemMarkedListed
    case ledgerDashboardViewed
    case ledgerExportTapped
    case ledgerPaywallHit(trigger: PaywallTrigger)
    case ledgerMonthShared

    // ── Year in Finds (1.8.0) ───────────────────────────────────────
    /// The year card's sheet opened from the My Finds banner.
    case wrappedOpened(isPro: Bool)
    /// The card was shared; `with_profit` says whether it carried the profit.
    case wrappedShared(withProfit: Bool)

    /// Settings → Redeem a code opened Apple's offer-code sheet. Whether a
    /// code was redeemed is the App Store's to report (offer starts, `/week`).
    case offerCodeSheetOpened

    /// The optional "What brings you to SnapWorth?" answer on the last
    /// onboarding page. `goal` is a `UserGoal` raw value, a closed set.
    case onboardingGoalChosen(goal: String)

    // ── App icon (1.7.0) ─────────────────────────────────────────────
    /// The user switched app icon. `icon` is `AppIconChoice.rawValue`;
    /// `source` is `settings` or `prompt` (the one-time announcement). Which
    /// icons people pick is the only signal of which one they like.
    case appIconChanged(icon: String, source: String)

    // ── Local notifications ──────────────────────────────────────────
    case notificationScheduled(category: String)
    case notificationOpened(category: String)
    /// The user switched the daily free-scan reminder on, and where. Counts
    /// the choice, not the outcome: whether iOS then allowed notifications
    /// shows up as `notification_scheduled{category:freeScan}`.
    case reminderOptIn(source: ReminderOptInSource)
    /// The in-app "Stay on top of your flips" alert was answered. Shown once,
    /// after the first result; `accepted` is which button.
    case notificationPrimingAnswered(accepted: Bool)
    /// iOS answered a permission request. `source` is where it was asked;
    /// `quiet` is the provisional grant after "Not now", which shows no alert
    /// and is always granted.
    case notificationPermissionAnswered(granted: Bool, source: NotificationAskSource)
    /// The permission status, once per local day on foreground. Users per
    /// `status` is the opt-in rate, which no event measured before.
    case notificationStatus(status: String)
    /// An answer to My Finds' "What should SnapWorth add next?". `choice` is
    /// a `FeatureVote` raw value or `other`.
    case featureVoted(choice: String)
    /// The same card closed without an answer.
    case featureVoteDismissed

    // ── Announcements (1.9.2) ────────────────────────────────────────
    /// The release notes were shown, once per version, to someone who had
    /// used the app before updating (`WhatsNew`). `version` is the app's
    /// marketing version.
    case whatsNewShown(version: String)
    /// The Free vs Pro table appeared. `source` is a
    /// `PlanComparison.Source` raw value. A tap through to the paywall is
    /// `paywall_viewed{trigger:compare_plans}`.
    case planComparisonShown(source: String)

    // ── Ratings ──────────────────────────────────────────────────────
    /// `ReviewPrompt` asked iOS for a rating prompt. Whether iOS showed one is
    /// not knowable — it answers nothing — so this counts requests, which is
    /// what the 60-day gap and the three-a-year budget are spent in.
    /// `moment` says which moment of value asked (`ReviewPrompt.Moment`).
    case reviewPromptRequested(moment: ReviewPrompt.Moment)

    // ── Trial activation (1.12.1) ────────────────────────────────────
    /// The "You're in" screen after a purchase on the paywall. `is_trial`
    /// says whether it started a free trial, which is what the screen dates.
    case proWelcomeShown(isTrial: Bool)
    /// A trial user used one of the three features that screen suggests,
    /// for the first time on this install (`TrialActivation`). Read against
    /// `purchase_completed`, it says whether a trial reached what it unlocks
    /// before it was cancelled.
    case trialActivationStep(step: TrialActivation.Step)
    /// The trial checklist's sheet opened from the Scan tab's capsule
    /// (1.13, `TrialChecklist`). `tried` is how many of the three steps were
    /// already done, so opens can be read against what they led to.
    case trialChecklistOpened(tried: Int)
    /// StoreKit first reported a free trial with auto-renew off, once per
    /// trial (`TrialActivation.noteAutoRenew`). `hours_left` is a bucket of
    /// the time the trial had left then (`TrialActivation.hoursLeftBucket`).
    case trialAutoRenewOffSeen(hoursLeft: String)
    /// "Keep Pro" in the trial sheet, which opens Apple's subscription
    /// settings. `auto` says whether the sheet had opened by itself
    /// (`TrialEnding.isAutoPresentDue`) rather than from the capsule.
    case keepProTapped(auto: Bool)
    /// A re-read found auto-renew back on for a trial that had it off.
    case trialAutoRenewBackOn

    // ── Experiments ──────────────────────────────────────────────────
    /// A token put this device in an arm of the paywall-after-the-first-
    /// result A/B test (`/lever after_first_result split`), or moved it to
    /// the other one. `arm` is `treatment` or `control`; `is_first` is
    /// whether no scan has finished yet, the devices the test can still
    /// reach. Sent when the arm changes, not on every token.
    case afterFirstResultArmAssigned(arm: String, isFirst: Bool)

    // ── Stability (MetricKit) ────────────────────────────────────────
    /// A crash reported by MetricKit on a later launch. Signal and termination
    /// are both bucketed — never raw call stacks or termination text.
    case crashReported(signal: String, termination: String)
    /// An applications-not-responding hang, bucketed by duration.
    case hangReported(bucket: String)
    /// Time-to-first-draw, bucketed. Detects a launch regression.
    case launchTimeReported(bucket: String)

    // ── Transport security ───────────────────────────────────────────
    /// The API's TLS chain validated but matched none of the pinned keys.
    ///
    /// Pinning runs in report-only mode until a full release cycle shows zero
    /// of these in the field. Before this event existed the mismatch went to
    /// `os_log` only — which nobody can read from the field — so the
    /// precondition for enforcing pins could never be observed and the flag
    /// would have stayed off forever. `enforced` says whether the request was
    /// refused (true) or allowed through in report-only mode (false). No host,
    /// no certificate details: the app has one API host.
    case certificatePinMismatch(enforced: Bool)

    // ── Persistence health ───────────────────────────────────────────
    /// The on-disk store failed to open and the app fell back to in-memory.
    ///
    /// The user's entire scan history appears empty and that session's work is
    /// lost on quit. Without this event a data-loss launch is indistinguishable
    /// from a healthy one — the failure only surfaces later, as a review.
    case persistentStoreFallback(reason: String)

    // ── Response contract ────────────────────────────────────────────
    /// An optional `/scan` field arrived with a type the app could not read
    /// and was dropped rather than failing the scan (#222). `field` is the
    /// wire key, one of the fixed `ScanAPIResponse.CodingKeys`, never the
    /// value — so server-side type drift shows here before a user reports it.
    case scanFieldUndecodable(field: String)

    /// `p` with `after_first_result_arm` added while this device is in an
    /// arm of that A/B test (`AfterFirstResultPaywall.arm`).
    static func withExperimentArms(_ p: [String: String],
                                   afterFirstResult: AfterFirstResultPaywall? = AfterFirstResultPaywall.current)
        -> [String: String] {
        var p = p
        if let arm = afterFirstResult?.arm { p["after_first_result_arm"] = arm }
        return p
    }

    /// The wire name sent off-device.
    var name: String {
        switch self {
        case .appOpened:            return "app_opened"
        case .onboardingStarted:    return "onboarding_started"
        case .onboardingCompleted:  return "onboarding_completed"
        case .scanStarted:          return "scan_started"
        case .scanCompleted:        return "scan_completed"
        case .scanResultShown:      return "scan_result_shown"
        case .scanFailed:           return "scan_failed"
        case .scanCountMilestone:   return "scan_count_milestone"
        case .freeScanLimitHit:     return "free_scan_limit_hit"
        case .scanStreak:           return "scan_streak"
        case .paywallViewed:        return "paywall_viewed"
        case .paywallDismissed:     return "paywall_dismissed"
        case .purchaseStarted:      return "purchase_started"
        case .purchaseCompleted:    return "purchase_completed"
        case .purchaseFailed:       return "purchase_failed"
        case .restoreCompleted:     return "restore_completed"
        case .entitlementSyncFailed: return "entitlement_sync_failed"
        case .shareCardOpened:      return "share_card_opened"
        case .shareCardShared:      return "share_card_shared"
        case .guessRevealed:        return "guess_revealed"
        case .guessCardShared:      return "guess_card_shared"
        case .dailyGuessPlayed:     return "daily_guess_played"
        case .tagPhotoAdded:        return "tag_photo_added"
        case .identityCorrected:    return "identity_corrected"
        case .freeFixUsed:          return "free_fix_used"
        case .conditionIssueMarked: return "condition_issue_marked"
        case .heardAbout:           return "heard_about"
        case .lotOfferShown:        return "lot_offer_shown"
        case .extraPhotosScanned:   return "extra_photos_scanned"
        case .listingGenerated:     return "listing_generated"
        case .listingPhotoCleaned:  return "listing_photo_cleaned"
        case .listingCopied:        return "listing_copied"
        case .listingShared:        return "listing_shared"
        case .marketplaceOpened:    return "marketplace_opened"
        case .widgetOpened:         return "widget_opened"
        case .widgetsInstalled:     return "widgets_installed"
        case .storeLinkOpened:      return "store_link_opened"
        case .referralShareOpened:  return "referral_share_opened"
        case .referralCodeAccepted: return "referral_code_accepted"
        case .referralRewardOpened: return "referral_reward_opened"
        case .thriftFlipCalculated: return "thrift_flip_calculated"
        case .rareFindEasterEggShown: return "rare_find_easter_egg_shown"
        case .haulCompleted:        return "haul_completed"
        case .haulShared:           return "haul_shared"
        case .legitCheckCompleted:  return "legit_check_completed"
        case .rackScanCompleted:    return "rack_scan_completed"
        case .rackCandidateChosen:  return "rack_candidate_chosen"
        case .ledgerItemMarkedSold: return "ledger_item_marked_sold"
        case .ledgerItemMarkedListed: return "ledger_item_marked_listed"
        case .ledgerDashboardViewed:return "ledger_dashboard_viewed"
        case .ledgerExportTapped:   return "ledger_export_tapped"
        case .ledgerPaywallHit:     return "ledger_paywall_hit"
        case .ledgerMonthShared:    return "ledger_month_shared"
        case .wrappedOpened:        return "wrapped_opened"
        case .wrappedShared:        return "wrapped_shared"
        case .offerCodeSheetOpened: return "offer_code_sheet_opened"
        case .onboardingGoalChosen: return "onboarding_goal_chosen"
        case .appIconChanged:       return "app_icon_changed"
        case .notificationScheduled:return "notification_scheduled"
        case .notificationOpened:   return "notification_opened"
        case .reminderOptIn:        return "reminder_opt_in"
        case .notificationPrimingAnswered: return "notification_priming_answered"
        case .notificationPermissionAnswered: return "notification_permission_answered"
        case .notificationStatus:   return "notification_status"
        case .featureVoted:         return "feature_voted"
        case .featureVoteDismissed: return "feature_vote_dismissed"
        case .whatsNewShown:        return "whats_new_shown"
        case .planComparisonShown:  return "plan_comparison_shown"
        case .soldListingsOpened:   return "sold_listings_opened"
        case .reviewPromptRequested: return "review_prompt_requested"
        case .proWelcomeShown:      return "pro_welcome_shown"
        case .trialActivationStep:  return "trial_activation_step"
        case .trialChecklistOpened: return "trial_checklist_opened"
        case .trialAutoRenewOffSeen: return "trial_autorenew_off_seen"
        case .keepProTapped:        return "keep_pro_tapped"
        case .trialAutoRenewBackOn: return "trial_autorenew_back_on"
        case .afterFirstResultArmAssigned: return "after_first_result_arm_assigned"
        case .persistentStoreFallback: return "persistent_store_fallback"
        case .certificatePinMismatch: return "certificate_pin_mismatch"
        case .scanFieldUndecodable: return "scan_field_undecodable"
        case .crashReported:        return "crash_reported"
        case .hangReported:         return "hang_reported"
        case .launchTimeReported:   return "launch_time_reported"
        }
    }

    /// PII-free parameters. Only enums, product SKUs and booleans — never
    /// prices, item names, images or user identifiers.
    var parameters: [String: String] {
        switch self {
        case let .scanCompleted(success, category):
            var p = ["success": String(success)]
            if let category { p["item_category"] = category.rawValue }
            return p
        case let .scanFailed(reason, isFirst):
            return ["reason": reason.rawValue, "is_first": String(isFirst)]
        case let .scanStarted(isFirst), let .scanResultShown(isFirst):
            return ["is_first": String(isFirst)]
        case let .scanCountMilestone(count):
            return ["count": String(count)]
        case let .onboardingCompleted(via):
            return ["via": via.rawValue]
        case let .haulShared(format):
            return ["format": format.rawValue]
        case let .wrappedOpened(isPro):
            return ["is_pro": String(isPro)]
        case let .wrappedShared(withProfit):
            return ["with_profit": String(withProfit)]
        case let .onboardingGoalChosen(goal):
            return ["goal": goal]
        case let .reviewPromptRequested(moment):
            return ["moment": moment.rawValue]
        case let .proWelcomeShown(isTrial):
            return ["is_trial": String(isTrial)]
        case let .trialActivationStep(step):
            return ["step": step.rawValue]
        case let .trialChecklistOpened(tried):
            return ["tried": String(tried)]
        case let .trialAutoRenewOffSeen(hoursLeft):
            return ["hours_left": hoursLeft]
        case let .keepProTapped(auto):
            return ["auto": String(auto)]
        case let .dailyGuessPlayed(verdict, streak):
            return ["verdict": verdict, "streak": streak]
        // `default_plan` (#220): which plan the paywall preselected, so each
        // arm of the trial experiment can be read from these events alone.
        // `after_first_result_arm` likewise, only while that test runs.
        case let .paywallViewed(trigger, isFirst):
            return Self.withExperimentArms(
                ["trigger": trigger.rawValue, "is_first": String(isFirst),
                 "default_plan": PaywallDefaultPlan.current.rawValue])
        case let .ledgerPaywallHit(trigger), let .paywallDismissed(trigger):
            return ["trigger": trigger.rawValue]
        case let .purchaseStarted(productID, isFirst, trigger),
             let .purchaseCompleted(productID, isFirst, trigger):
            return Self.withExperimentArms(
                ["product_id": productID, "is_first": String(isFirst),
                 "trigger": trigger.rawValue,
                 "default_plan": PaywallDefaultPlan.current.rawValue])
        case let .purchaseFailed(productID, reason, trigger):
            return Self.withExperimentArms(
                ["product_id": productID, "reason": reason, "trigger": trigger.rawValue,
                 "default_plan": PaywallDefaultPlan.current.rawValue])
        case let .afterFirstResultArmAssigned(arm, isFirst):
            return ["arm": arm, "is_first": String(isFirst)]
        case let .entitlementSyncFailed(reason):
            return ["reason": reason]
        case let .shareCardShared(activityType):
            if let activityType { return ["activity_type": activityType] }
            return [:]
        case let .guessRevealed(withGuess):
            return ["with_guess": String(withGuess)]
        case let .tagPhotoAdded(succeeded):
            return ["succeeded": String(succeeded)]
        case let .identityCorrected(succeeded, before, after, brandChanged, valueMove, via):
            var p = ["succeeded": String(succeeded), "brand_changed": String(brandChanged),
                     "value_move": valueMove, "via": via.rawValue]
            if let before { p["category_before"] = before.rawValue }
            if let after { p["category_after"] = after.rawValue }
            return p
        case let .freeFixUsed(kind):
            return ["kind": kind.rawValue]
        case let .lotOfferShown(items):
            return ["items": items >= 10 ? "10+" : String(items)]
        case let .heardAbout(source):
            return ["source": source?.rawValue ?? "skipped"]
        case let .conditionIssueMarked(issue, present):
            return ["issue": issue.rawValue, "present": String(present)]
        case let .extraPhotosScanned(tag, flaws):
            return ["tag": String(tag), "flaws": String(flaws)]
        case let .guessCardShared(style):
            return ["style": style]
        case let .notificationScheduled(category), let .notificationOpened(category):
            return ["category": category]
        case let .reminderOptIn(source):
            return ["source": source.rawValue]
        case let .notificationPrimingAnswered(accepted):
            return ["accepted": String(accepted)]
        case let .notificationPermissionAnswered(granted, source):
            return ["granted": String(granted), "source": source.rawValue]
        case let .notificationStatus(status):
            return ["status": status]
        case let .featureVoted(choice):
            return ["choice": choice]
        case let .whatsNewShown(version):
            return ["version": version]
        case let .planComparisonShown(source):
            return ["source": source]
        case let .listingGenerated(marketplace), let .listingPhotoCleaned(marketplace),
             let .listingCopied(marketplace), let .listingShared(marketplace),
             let .marketplaceOpened(marketplace):
            return ["marketplace": marketplace]
        case let .widgetOpened(source), let .referralRewardOpened(source):
            return ["source": source]
        case let .widgetsInstalled(count, kinds):
            return ["count": count, "kinds": kinds]
        case let .storeLinkOpened(route, campaign):
            return ["route": route, "kind": campaign.kind.rawValue, "campaign": campaign.name]
        case let .thriftFlipCalculated(verdict):
            return ["verdict": verdict]
        case let .legitCheckCompleted(verdict):
            return ["verdict": verdict.rawValue]
        case let .rackScanCompleted(candidates):
            return ["candidates": candidates]
        case let .rackCandidateChosen(rank):
            return ["rank": rank]
        case let .appIconChanged(icon, source):
            return ["icon": icon, "source": source]
        case let .haulCompleted(bucket, revisedFrom):
            guard let revisedFrom else { return ["items": bucket] }
            return ["items": bucket, "revised_from": revisedFrom]
        case let .crashReported(signal, termination):
            return ["signal": signal, "termination": termination]
        case let .hangReported(bucket), let .launchTimeReported(bucket), let .scanStreak(bucket):
            return ["bucket": bucket]
        case let .persistentStoreFallback(reason):
            // A coarse error classification only — never the raw error string,
            // which can embed a filesystem path containing the device owner's
            // name.
            return ["reason": reason]
        case let .certificatePinMismatch(enforced):
            return ["enforced": String(enforced)]
        case let .scanFieldUndecodable(field):
            return ["field": field]
        default:
            return [:]
        }
    }

    /// Coarse buckets for `haul_completed` — never the exact count, for the
    /// same reason `ScanStreak.bucket` exists: a closed set keeps the payload
    /// bounded, and an exact number of items photographed in one sitting says
    /// more about one person than a funnel needs to know.
    ///
    /// The edges follow what a haul is: one item is barely a haul, a bag from
    /// one shop is a handful, and a sourcing trip is ten or more.
    nonisolated static func haulSizeBucket(_ count: Int) -> String {
        switch count {
        case ..<2:   return "1"
        case 2...4:  return "2-4"
        case 5...9:  return "5-9"
        case 10...14: return "10-14"
        default:     return "15+"
        }
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Fixed enums (keep payloads bounded & PII-free)
// ═══════════════════════════════════════════════════════════════════

// Item categories are `ScanCategory` (ScanAPIClient.swift): the closed set the
// scan prompt offers, normalised the way the server's tallies are, so a
// category never carries an unexpected value into analytics.

/// The three failure buckets the funnel cares about.
/// How a haul was shared (#409).
enum HaulShareFormat: String {
    case card
    case slideshow
}

/// How onboarding ended. "Did they read it or bail?" is the question the
/// slides exist to answer; `typed` is the last page's way out for someone with
/// nothing in front of them to scan (#408).
enum OnboardingExit: String {
    case finished
    case skipped
    case typed
}

enum ScanFailureReason: String {
    case network
    case noResult = "no_result"
    case permission

    /// Maps an `AppError` onto a coarse funnel reason.
    init(_ error: AppError) {
        switch error {
        case .network, .timeout:
            self = .network
        default:
            // rateLimit / serverUnavailable / imageEncodingFailed /
            // persistence / unknown all mean "we couldn't return a result".
            self = .noResult
        }
    }
}

/// How a corrected identity was given (`identity_corrected`'s `via`).
/// Which of the three first-week fixes `free_fix_used` reports.
enum FreeFixKind: String {
    /// "Not this item?", typed.
    case name
    /// A "Could also be" name, tapped.
    case alternative
    /// The label photo ("Sharpen this estimate", or "Not sure"'s next step).
    case tag
}

enum IdentityCorrectionSource: String {
    /// Typed into "Not this item?".
    case typed
    /// One of the scan's "Could also be" names, tapped.
    case alternative
}

/// Where a daily reminder was switched on: the free scan's, except for
/// `dailyGuess`, which is the Daily guess's own.
enum ReminderOptInSource: String {
    /// "Remind me" beside the next free scan's time, on the Scan tab once
    /// the allowance is spent.
    case scanSpent = "scan_spent"
    /// The toggle in Settings → Notifications.
    case settings
    /// The alert as a free user's result closes (1.12.1).
    case priming
    /// "Remind me" under the Daily guess's answer (1.12.1).
    case dailyGuess = "daily_guess"
}

/// Where iOS was asked for notification permission.
enum NotificationAskSource: String {
    /// "Enable notifications" on the alert after the first result.
    case priming
    /// Settings → Notifications: the "Allow notifications" banner or a toggle.
    case settings
    /// "Remind me" beside the next free scan, on the Scan tab.
    case scanSpent = "scan_spent"
    /// Quiet delivery, asked for after "Not now" (see
    /// `NotificationManager.requestQuietDeliveryIfDeclined`).
    case quiet
    /// Right after a free trial starts, when the paywall has just said a
    /// reminder comes before the charge (1.12.1).
    case trial
    /// "Remind me" under the Daily guess's answer (1.12.1).
    case dailyGuess = "daily_guess"

    init(_ source: ReminderOptInSource) {
        switch source {
        case .scanSpent: self = .scanSpent
        case .settings:  self = .settings
        case .priming:   self = .priming
        case .dailyGuess: self = .dailyGuess
        }
    }
}

/// Every place a paywall can be shown. Single source so triggers can't drift.
/// `CaseIterable` so the tests can hold every trigger's paywall copy to the
/// same rules.
enum PaywallTrigger: String, CaseIterable {
    /// The full-screen paywall that opened by itself after a free user's
    /// first result. Not sent after 1.8.2: that result now carries
    /// `FirstResultOfferCard` instead (`.firstResult`). Historic events carry
    /// it, and the counters keep its row.
    case onboarding
    case scanLimit     = "scan_limit"
    case upgradeButton = "upgrade_button"
    case settings
    case ledgerHistory = "ledger_history"
    case ledgerExport  = "ledger_export"
    case snapSell      = "snap_sell"
    // `thrift_flip` retired with #128: nothing in Thrift Flip is gated any
    // more. Historic events carry it; nothing new will.
    case portfolioTrend = "portfolio_trend"
    case valuationDetail = "valuation_detail"
    case trends = "trends"
    case addTag = "add_tag"
    /// The Haul entry on the Scan tab, and Haul's own "not included" banner
    /// (#93). A quota 402 inside a haul is `.scanLimit`, and drafting from
    /// the haul summary is `.snapSell` — each the funnel it already belongs to.
    case haul = "haul"
    /// The Legit check card on a result (#90).
    case legitCheck = "legit_check"
    /// The Rack entry on the Scan tab (#89).
    case rackScan = "rack_scan"
    /// A free user's tap on "Value this with SnapWorth" in visual
    /// intelligence (#412).
    case visualIntelligence = "visual_intelligence"
    /// "Unlock Tag's tips" on a free user's result.
    case tagTips = "tag_tips"
    /// `snapworth://pro`, from a custom product page or in-app event about
    /// Pro (`StoreCampaign`).
    case storeLink = "store_link"
    /// "Add your year's profit with Pro" on the Year in Finds sheet.
    case wrapped = "wrapped"
    /// "See Pro plans" on the card a free user's first fresh result shows
    /// (`FirstResultOfferCard`). A tap, where `.onboarding` was an
    /// impression nobody asked for, so the two rows are not one series.
    case firstResult = "first_result"
    /// The Extra photos switch on the Scan tab, for a free user (1.9.2).
    case extraPhotos = "extra_photos"
    /// The locked Rarity and Era row on a free user's result (1.9.2).
    case rarityEra = "rarity_era"
    /// "See Pro plans" on the Free vs Pro table (`PlanComparisonView`),
    /// wherever that was opened from.
    case comparePlans = "compare_plans"
    /// "Not this item?" on a free user's result (1.11): the corrected re-read.
    case fixItem = "fix_item"
    /// The locked "Profit by outcome" card in Thrift Flip (1.11).
    case flipOutcomes = "flip_outcomes"
    /// The paywall that opens by itself as a free user's first result
    /// closes, while the operator's `/lever after_first_result` says so
    /// (1.12.1, `AfterFirstResultPaywall`). Not `.onboarding`, the one
    /// removed in 1.8.2: that had no trial timeline, and the two rows are
    /// read against each other.
    case afterFirstResult = "after_first_result"
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Trial activation

/// The first use, during a free trial, of each feature the "You're in"
/// screen suggests — `trial_activation_step`, once per step per install.
///
/// None of the last 21 trials converted and most were cancelled on the day
/// they started, and nothing said whether those trials ever reached anything
/// Pro does. The trial is read from what `StoreKitPurchaseService` last saw
/// rather than threaded to each call site: Ask Tag's sheet has no purchase
/// service, and a stored end date also stops counting by itself once the
/// trial is over, whether or not the app was opened since.
enum TrialActivation {
    enum Step: String, CaseIterable {
        /// A Snap → Sell listing generated.
        case listing
        /// Tag answered a question.
        case askTag = "ask_tag"
        /// Haul mode opened.
        case haul
    }

    static let trialEndKey = "trial_activation_trial_end"
    /// When the trial began, for the tips anchored to it
    /// (`NotificationManager.trialTipLadder`) and the recap's "so far".
    /// StoreKit is only asked on an entitlement refresh, and the tips are
    /// re-synced on every foreground, so the start has to be kept beside the
    /// end rather than derived: a "this evening" computed from `now` would
    /// re-arm on every day the app is opened before it.
    static let trialStartKey = "trial_activation_trial_start"

    static func usedKey(_ step: Step) -> String { "trial_activation_\(step.rawValue)" }

    /// The active free trial's end and start, or nil when there is none —
    /// from every entitlement refresh. A start is only kept with an end it
    /// precedes, so a stale one never outlives its trial.
    static func noteTrial(endDate: Date?, startDate: Date? = nil,
                          defaults: UserDefaults = .standard) {
        if let endDate {
            defaults.set(endDate, forKey: trialEndKey)
        } else {
            defaults.removeObject(forKey: trialEndKey)
        }
        if let endDate, let startDate, startDate < endDate {
            defaults.set(startDate, forKey: trialStartKey)
        } else {
            defaults.removeObject(forKey: trialStartKey)
        }
        if endDate == nil {
            defaults.removeObject(forKey: willAutoRenewKey)
            defaults.removeObject(forKey: willAutoRenewTrialKey)
        }
    }

    /// Whether the trial will renew into a paid subscription, as StoreKit
    /// last said (`StoreKitPurchaseService.trialWillAutoRenew`), and the end
    /// date of the trial it was said for. Cleared with the end date, and
    /// never read for another trial.
    static let willAutoRenewKey = "trial_activation_will_auto_renew"
    static let willAutoRenewTrialKey = "trial_activation_will_auto_renew_for"
    /// The end date of the trial `trial_autorenew_off_seen` was sent for, so
    /// it is sent once per trial and again for a later one.
    static let autoRenewOffSeenKey = "trial_activation_autorenew_off_seen_for"

    /// What StoreKit last said about the stored trial's renewal, or nil.
    static func willAutoRenew(defaults: UserDefaults = .standard) -> Bool? {
        guard let end = defaults.object(forKey: trialEndKey) as? Date,
              defaults.object(forKey: willAutoRenewTrialKey) as? Date == end
        else { return nil }
        return defaults.object(forKey: willAutoRenewKey) as? Bool
    }

    /// Stores the trial's renewal setting, after `noteTrial` on the same
    /// refresh, and returns the event that reading should send, if any:
    /// `trial_autorenew_off_seen` the first time a trial is seen with it off,
    /// `trial_autorenew_back_on` when it was off and is on again.
    ///
    /// A nil — StoreKit had no verified answer this time, which offline it
    /// may not — keeps the last answer for the same trial rather than
    /// dropping the capsule and the sheet until the next good read. With no
    /// trial there is nothing to keep it for.
    ///
    /// Pure apart from `defaults`, for the tests.
    @discardableResult
    static func noteAutoRenew(_ willAutoRenew: Bool?, now: Date = Date(),
                              defaults: UserDefaults = .standard) -> AnalyticsEvent? {
        guard let end = defaults.object(forKey: trialEndKey) as? Date else {
            defaults.removeObject(forKey: willAutoRenewKey)
            defaults.removeObject(forKey: willAutoRenewTrialKey)
            return nil
        }
        guard let willAutoRenew else { return nil }
        let previous = Self.willAutoRenew(defaults: defaults)
        defaults.set(willAutoRenew, forKey: willAutoRenewKey)
        defaults.set(end, forKey: willAutoRenewTrialKey)
        if willAutoRenew {
            return previous == false ? .trialAutoRenewBackOn : nil
        }
        guard defaults.object(forKey: autoRenewOffSeenKey) as? Date != end else { return nil }
        defaults.set(end, forKey: autoRenewOffSeenKey)
        return .trialAutoRenewOffSeen(hoursLeft: hoursLeftBucket(end.timeIntervalSince(now)))
    }

    /// Coarse, so the event says how early in the trial it was turned off
    /// and no more: within the first day of a 7-day trial is `4d_plus`.
    static func hoursLeftBucket(_ remaining: TimeInterval) -> String {
        switch remaining / 3600 {
        case ..<24:  return "under_24h"
        case ..<48:  return "24_48h"
        case ..<96:  return "2_4d"
        default:     return "4d_plus"
        }
    }

    /// The start `noteTrial` last stored, or nil — including for a trial
    /// first seen by a build that did not store one.
    static func trialStart(defaults: UserDefaults = .standard) -> Date? {
        defaults.object(forKey: trialStartKey) as? Date
    }

    /// The event a use of `step` now should send, or nil: outside a trial,
    /// or not the first in-trial use. A use outside a trial spends nothing,
    /// so someone who tried Haul before subscribing is still counted when
    /// they use it in the trial.
    ///
    /// Pure apart from `defaults`, for the tests.
    static func record(_ step: Step, now: Date = Date(),
                       defaults: UserDefaults = .standard) -> AnalyticsEvent? {
        guard let end = defaults.object(forKey: trialEndKey) as? Date, end > now,
              !defaults.bool(forKey: usedKey(step))
        else { return nil }
        defaults.set(true, forKey: usedKey(step))
        return .trialActivationStep(step: step)
    }

    static func reportUse(_ step: Step) {
        if let event = record(step) { Analytics.shared.track(event) }
    }
}

// MARK: - Analytics facade (gated, no-op until configured)
// ═══════════════════════════════════════════════════════════════════

/// Anything that can receive events. Kept SDK-free so the app never imports a
/// vendor SDK outside `TelemetryDeckAnalytics`, and so tests can inject a spy.
protocol AnalyticsService: AnyObject {
    func track(_ event: AnalyticsEvent)

    /// Propagate the user's opt-out into the backend itself.
    ///
    /// Gating `track` is not enough for an SDK that emits its own launch and
    /// session signals — see `TelemetryDeckAnalytics.setEnabled`.
    func setEnabled(_ enabled: Bool)
}

extension AnalyticsService {
    /// Backends with nothing of their own to silence (test spies) need no work.
    func setEnabled(_ enabled: Bool) {}
}

/// The single entry point for analytics. Every call site uses
/// `Analytics.shared.track(.someEvent)`.
///
/// Two gates, both respected everywhere:
///  1. No backend configured (e.g. no TelemetryDeck app ID) ⇒ no-op.
///  2. User toggle off (`isEnabled == false`) ⇒ no-op.
final class Analytics {
    static let shared = Analytics()
    private init() {}

    /// Persisted opt-out. Defaults to on; flipping it off silences everything —
    /// including the backend SDK's own session and install signals, which this
    /// gate used to miss entirely.
    static let enabledKey = "snapworth_analytics_enabled"

    var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.enabledKey)
            backend?.setEnabled(newValue)
        }
    }

    /// Push the persisted flag into the backend SDK.
    ///
    /// The Settings toggle is an `@AppStorage(Analytics.enabledKey)` binding,
    /// which writes `UserDefaults` **directly** — it never goes through the
    /// setter above, so `backend?.setEnabled` was never called and the SDK was
    /// never told. `track` guards on `isEnabled`, so custom events did stop;
    /// what did not stop is the SDK's own automatic session and install
    /// signals, which carry an identifier and are silenced only by
    /// `setEnabled`. The doc comment above claimed those were covered. Through
    /// the only surface a user can actually reach, they were not: someone who
    /// turned "Share anonymous analytics" off kept sending them.
    ///
    /// `@AppStorage` cannot be routed through a setter, so any writer of the
    /// key has to call this. It is idempotent and cheap.
    func syncBackendToPersistedFlag() {
        backend?.setEnabled(isEnabled)
    }

    private var backend: AnalyticsService?

    /// Installs the concrete backend. Called once at launch.
    func configure(_ service: AnalyticsService) {
        backend = service
    }

    func track(_ event: AnalyticsEvent) {
        guard isEnabled else { return }
        backend?.track(event)
    }
}
