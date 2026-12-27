# What's New — SnapWorth 1.12.1

## Scope

**Submit 1.12.1 (45)** after 1.12.0 (42) is live. This is the second half of
the 2026-12-24 screen simplification (My Finds, My Flips and Settings), plus a
shorter first run, two reasons to come back and a clearer free trial (45).

`chore` caveat as always: the bump is a lower bound for 43, not the build.
Record the archive commit and Organizer's date below.

### Ships in the binary (users get it only with 43)

| What | Tier |
|------|------|
| **My Finds:** one-line value header ("Your finds are worth $X · N finds") with a small sparkline; at most one banner (Year in Finds, else the feature vote); the grid right after it; "Trending at the thrift this week ›" under the grid opens Trending on its own screen | Free / Pro |
| **My Flips:** profit headline with one line in the same scope ("N items sold · $X invested · N not sold yet"); "Insights ›" holds the four stat tiles, the six-month chart and the Pro payback card; the monthly recap banner moves here from My Finds and opens Insights | Free / Pro |
| **My Flips:** status badges, "paid" and chart values scale with Dynamic Type and start at 11–13 pt instead of 9–12 | — |
| **Settings:** Preferences, Account, Help and feedback, Privacy and data, Legal. Every row and the condition that shows it are unchanged | — |
| A failed Trending refresh keeps the last trends instead of hiding the row | — |
| Thrift Flip no longer closes before its verdict when the item photo comes from the camera or library picker (44) | Free |
| **Onboarding** is two pages instead of four slides and a consent screen: what the app does, then the unchanged AI consent with "Agree and start scanning" (45) | New installs |
| The alert after the first result offers the free-scan reminder by name; accepting turns it on. Pro keeps the old alert (45) | Free |
| **Daily guess reminder**, off until asked for: "Remind me" under the answer, or Settings → Notifications. On a free-scan day one notification covers both (45) | Free / Pro |
| **Paywall:** the free trial as three dated steps (today, the reminder, the charge). Starting a trial asks for notifications if iOS has not been asked (45) | Free, eligible for the trial |
| Pop-ups kept apart: a launch pop-up is the only one of the visit, and the reminder alert and the rating request never come around the same result (45) | — |
| What's New sheet for 1.12.1 (4 rows) | Once, after updating |
| **Experiment, off:** the paywall opens once as the first result closes, for an account that can take the trial, when `/lever after_first_result` says so (trigger `after_first_result`). It claims the result's ask, so the reminder alert waits for the second result. Skipped if a paywall was already opened (46) | Free, eligible for the trial |

### Ships with the server

`/lever after_first_result` (`on`, `split`, `off`; off until set), sent on the
token as `after_first_result_paywall` to builds 46 and later only, and
`after_first_result` counted as a paywall trigger. Deploy before 46 reaches
anyone; it changes nothing until the lever is set. The privacy policy's
RevenueCat paragraph names the two new attributes (both copies, dated
December 27, 2026).

### Privacy

Nothing new leaves the device. No new permission. The privacy disclosures in
Settings are moved, not shortened. App Privacy label unchanged. The AI consent
is the same screen with the same text, now onboarding's last page; nothing is
sent before it is agreed to (guideline 5.1.2(i)). New analytics values only:
`reminder_opt_in` and `notification_permission_answered` gain `priming`,
`daily_guess` and `trial` as sources; `after_first_result_arm_assigned`
(`arm`, `is_first`) and `after_first_result_arm` on the paywall and purchase
events while a split runs (46). RevenueCat, already sent the purchase, now
also gets two fixed-value subscriber attributes: `paywall_trigger` and, during
a split, `after_first_result_arm` (46). Nothing about the user; label
unchanged.

### TestFlight — What to Test

```
Please test on this build:
• My Finds: your items show right under the total value. Trending is a row under the grid.
• My Flips: profit and your items come first. Tap Insights for the stats and the six-month chart.
• Settings: Notifications, Guess before the estimate and Tag's tips are at the top. Everything else is still there, grouped.
• Delete and reinstall once: two intro pages, then the camera. Close your first result and answer the reminder question.
• Daily guess: after guessing, tap Remind me.
• Pro page: the free trial shows its three dates.
• Scans, purchases, restore and Redeem a code work as before.
```

### Device checks (once, before submitting)

- [ ] My Finds, free and Pro, with 0, 1 and 30+ finds: header, banner slot, grid, Trending row; Edit and sort still work.
- [ ] My Finds in Year in Finds season with the vote unanswered: only the Year in Finds banner shows; after opening Year in Finds once, the vote takes the slot.
- [ ] Trending screen: free unlock opens the paywall; after buying Pro the screen stays and shows prices.
- [ ] My Flips, free: the header line is this month's ("Profit this month", sold and invested this month); Pro: all-time.
- [ ] My Flips: recap notification ready → banner on My Flips → tap opens Insights; it doesn't come back.
- [ ] My Flips at the largest accessibility text size: badges and chart columns readable, nothing clipped.
- [ ] Settings, free and Pro: every row from 1.12.0 is present (Compare/Manage, Restore, Redeem, Invite, What's New, Suggest, Report, Rate, analytics and sale sharing, delete shared sales, delete server data, clear history, Privacy Policy, Terms).
- [ ] Settings in German and Swedish: "Preferences" header reads naturally beside the tab title.
- [ ] VoiceOver on all three screens; dark mode on all three.
- [ ] Thrift Flip: Scan item with the camera, and once with Choose from library: the verdict shows, Thrift Flip stays open.
- [ ] What's New shows once with 4 rows.
- [ ] Fresh install: page 1, Next, page 2. The whole consent can be read (it scrolls on a small phone), the policy opens, "Agree and start scanning" goes to the camera. Reinstall and use "Nothing to scan? Agree and type it instead": the typed description opens.
- [ ] Fresh install, swiping instead of tapping Next: page 2 still needs a button.
- [ ] Update from 1.12.0: neither onboarding nor the consent comes back.
- [ ] Close the first result: "Want a reminder when your free scan is back?" → Remind me → iOS alert → Settings → Notifications shows Daily free scan on.
- [ ] Second and third result the same day: where-did-you-hear on the second, no rating request beside it.
- [ ] Daily guess: Remind me → "Reminder on"; Settings shows it on; turning it off there brings Remind me back.
- [ ] Paywall, yearly selected, account that can take the trial: three steps with the right dates; monthly selected, or trial already used: no steps.
- [ ] Sandbox trial with notifications never asked: iOS asks as the paywall closes.
- [ ] Page 2 and the paywall in German and at the largest accessibility text size.
- [ ] Paywall after the first result (46), with `/lever after_first_result on` set and the app relaunched (a new token): fresh install, sandbox account that can take the trial, close the first result without tapping the Pro card → the paywall opens with the trial steps, and no reminder alert; close the second result → the reminder alert. Fresh install again, open the Pro card's paywall, close it and the result → nothing opens. Lever off: nothing opens. Set the lever back to off afterwards.
- [ ] Purchase from it in sandbox: RevenueCat's customer page shows `paywall_trigger = after_first_result`.

---

## Release checklist (owner)

### 1. Before archiving
- [ ] 1.12.0 (42) approved; this PR merged; `main` includes the bump:
      `grep -m1 "CURRENT_PROJECT_VERSION = 45" ios/SnapWorth.xcodeproj/project.pbxproj`.
- [ ] CI green on that commit.

### 2. Archive
- [ ] Xcode 27 (`.xcode-version`), scheme **SnapWorth**, Release. Organizer
      shows **1.12.1 (45)** for the app and all three extensions.
- [ ] Upload once. A re-archive needs 46.

### 3. TestFlight
- [ ] 45 has no *Missing Compliance* badge.
- [ ] Paste *What to Test*, then run the device checks above.

### 4. Version page
- [ ] Create version `1.12.1`, select build **45**.
- [ ] What's New in every language: see `APP-STORE-PASTE-1.12.1.md` (project files).
- [ ] Screenshots: retake My Finds and My Flips (and Result and Scan, if not
      done for 1.12.0). Guideline 2.3.3.

### 5. Release
- [ ] Phased Release for Automatic Updates: on.
- [ ] Submit for review (owner only).

### Build 45 — the archive

- **Archive commit:** _fill in_
- **Organizer creation date:** _fill in_

### Build 44 — superseded by 45

- **Archive commit:** _fill in_
- **Organizer creation date:** _fill in_

### Build 43 — TestFlight only, superseded by 44

- **Archive commit:** `df32f2e` (PR 527's branch, before the squash merge)
- **Organizer creation date:** 2026-12-24, about 14:28 UTC
- **Uploaded:** 2026-12-24, delivery `a8694159-f82c-49c0-9a75-22ae00239bca`.
  All 1407 tests passed on that commit (Xcode 27.3). 43 is used: a code change
  to 1.12.1 now needs build 44.
