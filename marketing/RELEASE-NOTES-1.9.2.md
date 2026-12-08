# What's New — SnapWorth 1.9.2

## Scope

**Submit 1.9.2 (39).** Everything merged since 1.9.1 (38): #498, #499 and #492
in the app; #493 to #496 are backend dependency bumps (google-genai, cryptography,
FastAPI, uvicorn) that ship with the server, not the binary.

`chore` caveat as always: the bump is a lower bound for 39, not the build.
Record the archive commit and Organizer's date below.

### Ships in the binary (users get it only with 39)

| PR | What | Visible? |
|----|------|----------|
| #498 | Extra photos (Pro): an "Extra photos" switch on the scan screen opens a tray after the front photo for a tag or label close-up and a flaw close-up. All of them go to one valuation. Free users see the switch with a Pro badge, which opens the paywall | Yes |
| #498 | A photo strip on the result: the front photo and any close-ups, tap to swap | Yes, on finds with close-ups |
| #498 | Rarity and Era row under the estimate (Pro). Free users see it locked on a fresh scan, and buying Pro from it re-reads the find to fill it | Yes |
| #498 | `/scan` takes a `flaws` part and a `reread` flag (backend, already deployable on its own: old builds send neither) | No |
| #499 | What's New sheet once for people who update; Free vs Pro table once for new free users on a later day | Yes |
| #492 | iPhone Duo: onboarding, the scan screen and the result fit both displays; the result opens full screen on the inner display; the price roll waits for the sheet to settle on every iPhone | Yes |

Listing changes that ride this version: the US name, subtitle and keywords
(`marketing/app_store_listing.md`), from a reader's US search ranks. Paste
sheet: `launch/APP-STORE-PASTE-1.9.2.md` in the project files, with What's New
for all 18 store languages. Name and subtitle are per version: change them on
the 1.9.2 page only.

Privacy: the close-ups are photos of the item, sent and kept exactly as the
front photo is, so App Privacy is unchanged. They use the camera and photo
library permissions the app already asks for, with the same purpose strings.

### TestFlight — What to Test

```
Please test on this build:
• Turn on Extra photos on the scan screen, take a photo, then add a tag and a flaw close-up. The result shows all three in a strip under the name, and tapping one swaps the big photo.
• On a Pro account the Rarity and Era row shows under the estimate. On a free account it shows locked after a fresh scan; buying Pro from it fills it in.
• Update from 1.9.1: What's New shows once. A fresh install shows nothing on day one.
• On iPhone Duo: onboarding, the scan screen and a result fit folded and open.
• Scans, purchases, restore and Redeem a code work as before.
```

### Device checks (once, before submitting)

- [ ] Free account: the Extra photos switch shows the Pro badge and opens the paywall; nothing extra is sent.
- [ ] Pro: a scan with both close-ups returns one estimate; the find in My Finds still shows the strip after relaunch.
- [ ] Cancel the tray: no scan runs, and the front photo is not kept.
- [ ] VoiceOver on a result with close-ups: the item name first, then the strip's buttons.
- [ ] Update over 1.9.1 with finds saved: old finds open normally (the new column migrates without a prompt).
- [ ] What's New appears once after the update, and not again on relaunch.
- [ ] Fresh install on a free account: nothing on day one; the next day, after a scan, the Free vs Pro table shows once. A Pro account never sees it.

---

## Release checklist (owner)

### 1. Before archiving
- [ ] `main` includes the bump:
      `grep -m1 "CURRENT_PROJECT_VERSION = 39" ios/SnapWorth.xcodeproj/project.pbxproj`.
- [ ] CI green on that commit.
- [ ] Backend with the `flaws` part deployed before the build reaches testers
      (an older backend ignores the part, so the flaw photo would do nothing).

### 2. Archive
- [ ] Xcode 27 (`.xcode-version`), scheme **SnapWorth**, Release. Organizer
      shows **1.9.2 (39)**.
- [ ] Upload once. A re-archive needs 40.

### 3. TestFlight
- [ ] 39 has no *Missing Compliance* badge.
- [ ] Paste *What to Test*, then run the device checks above.

### 4. Version page
- [ ] Create version `1.9.2`, select build **39**.
- [ ] Paste from `APP-STORE-PASTE-1.9.2.md`: What's New everywhere; US name, subtitle and keywords.
- [ ] App Privacy: no change.
- [ ] Screenshots: unchanged. Optional later: one showing the strip and the Rarity and Era row.

### 5. Release
- [ ] Phased Release for Automatic Updates: on.
- [ ] Submit for review (owner only).

### Build 39 — the archive

- **Archive commit:** `0f85e15` on `main` (#500, the squash of everything listed above), built from a clean detached worktree, so the binary is `main`'s code.
- **Organizer creation date:** 2026-12-08 08:52:54 EET (`SnapWorth-1.9.2-39.xcarchive`), Xcode 27.2 (27B52). The app and its Share, Stickers and Widgets extensions all read 1.9.2 (39).
- **Upload:** 2026-12-08 14:04:18 EET, from that archive (automatic signing, `xcodebuild -exportArchive` to App Store Connect). Accepted: "Upload succeeded". A first attempt at 13:33 EET stopped before sending anything, because Xcode's App Store Connect sign-in had expired. Not submitted for review.
