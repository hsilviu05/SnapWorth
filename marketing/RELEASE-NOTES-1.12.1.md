# What's New — SnapWorth 1.12.1

## Scope

**Submit 1.12.1 (44)** after 1.12.0 (42) is live. This is the second half of
the 2026-12-24 screen simplification: My Finds, My Flips and Settings, following
the approved mockups. Nothing else changes in this release.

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
| What's New sheet for 1.12.1 (3 rows) | Once, after updating |

### Ships with the server

Nothing. No backend change.

### Privacy

Nothing new leaves the device. No new permission. The privacy disclosures in
Settings are moved, not shortened. App Privacy label unchanged.

### TestFlight — What to Test

```
Please test on this build:
• My Finds: your items show right under the total value. Trending is a row under the grid.
• My Flips: profit and your items come first. Tap Insights for the stats and the six-month chart.
• Settings: Notifications, Guess before the estimate and Tag's tips are at the top. Everything else is still there, grouped.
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
- [ ] What's New shows once with 3 rows.

---

## Release checklist (owner)

### 1. Before archiving
- [ ] 1.12.0 (42) approved; this PR merged; `main` includes the bump:
      `grep -m1 "CURRENT_PROJECT_VERSION = 44" ios/SnapWorth.xcodeproj/project.pbxproj`.
- [ ] CI green on that commit.

### 2. Archive
- [ ] Xcode 27 (`.xcode-version`), scheme **SnapWorth**, Release. Organizer
      shows **1.12.1 (44)** for the app and all three extensions.
- [ ] Upload once. A re-archive needs 45.

### 3. TestFlight
- [ ] 44 has no *Missing Compliance* badge.
- [ ] Paste *What to Test*, then run the device checks above.

### 4. Version page
- [ ] Create version `1.12.1`, select build **44**.
- [ ] What's New in every language: see `APP-STORE-PASTE-1.12.1.md` (project files).
- [ ] Screenshots: retake My Finds and My Flips (and Result and Scan, if not
      done for 1.12.0). Guideline 2.3.3.

### 5. Release
- [ ] Phased Release for Automatic Updates: on.
- [ ] Submit for review (owner only).

### Build 44 — the archive

- **Archive commit:** _fill in_
- **Organizer creation date:** _fill in_

### Build 43 — TestFlight only, superseded by 44

- **Archive commit:** `df32f2e` (PR 527's branch, before the squash merge)
- **Organizer creation date:** 2026-12-24, about 14:28 UTC
- **Uploaded:** 2026-12-24, delivery `a8694159-f82c-49c0-9a75-22ae00239bca`.
  All 1407 tests passed on that commit (Xcode 27.3). 43 is used: a code change
  to 1.12.1 now needs build 44.
