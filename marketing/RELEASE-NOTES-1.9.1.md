# What's New — SnapWorth 1.9.1

## Scope

**Submit 1.9.1 (38).** Everything merged since 1.9.0 (37): #490.

`chore` caveat as always: the bump is a lower bound for 38, not the build.
Record the archive commit and Organizer's date below.

### Ships in the binary (users get it only with 38)

| PR | What | Visible? |
|----|------|----------|
| #490 | Czech, Slovak, Swedish and Danish: every screen, widgets, share extension, permission prompts and Siri phrases | Yes, in those languages |
| #490 | Ask Tag answers in those four languages | Yes |
| #490 | The "What should SnapWorth add next?" vote shows from the first find, not the third | Yes |

Listing changes that ride this version (#490): four new localizations and
the Spanish (Mexico) keyword line. All of it is in the paste sheet
`launch/APP-STORE-PASTE-1.9.1.md` in the project files, with What's New for
all 18 store languages. Add the four new languages to the 1.9.1 version page
only, never to a version whose binary does not speak them.

### TestFlight — What to Test

```
Please test on this build:
• Set the phone to Czech, Slovak, Swedish or Danish: onboarding, a scan, My Finds, the paywall and the widgets read in that language with nothing cut off.
• Ask Tag a question in one of those languages; the answer comes back in it.
• With one find saved, My Finds shows the "What should SnapWorth add next?" card; vote, and it thanks you and does not return.
• Scans, purchases, restore and Redeem a code work as before.
```

### Device checks (once, before submitting)

- [ ] Czech: the streak line reads right at 1, 3 and 5 days ("1 den", "3 dny", "5 dní").
- [ ] Swedish and Danish: paywall and onboarding have no truncated buttons.
- [ ] The feature vote card appears with one find and is gone after voting or closing.
- [ ] Siri in Swedish: "Vad är det här värt i SnapWorth" opens the camera.

---

## Release checklist (owner)

### 1. Before archiving
- [ ] `main` includes the bump:
      `grep -m1 "CURRENT_PROJECT_VERSION = 38" ios/SnapWorth.xcodeproj/project.pbxproj`.
- [ ] CI green on that commit.

### 2. Archive
- [ ] Xcode 27 (`.xcode-version`), scheme **SnapWorth**, Release. Organizer
      shows **1.9.1 (38)**.
- [ ] Upload once. A re-archive needs 39.

### 3. TestFlight
- [ ] 38 has no *Missing Compliance* badge.
- [ ] Paste *What to Test*, then run the device checks above.

### 4. Version page
- [ ] Create version `1.9.1`, select build **38**.
- [ ] Paste from `APP-STORE-PASTE-1.9.1.md`: What's New everywhere, the four new languages, Spanish (Mexico) keywords.
- [ ] App Privacy: no change.

### 5. Release
- [ ] Phased Release for Automatic Updates: on.
- [ ] Submit for review (owner only).

### Build 38 — the archive

- **Archive commit:** `0bc91b2` on `claude/release-1.9.1` (#491): `main` at `b3b34f7` plus the bump and these notes, so the binary is `main`'s code.
- **Organizer creation date:** 2026-12-04 13:04:27 EET (`SnapWorth-1.9.1-38.xcarchive`), Xcode 27.0 (27A266a). The app and its Share, Stickers and Widgets extensions all read 1.9.1 (38).
- **Upload:** 2026-12-04, once, from that archive (automatic signing, `xcodebuild -exportArchive` to App Store Connect). Accepted: "Upload succeeded".
