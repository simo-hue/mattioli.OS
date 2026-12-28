# TO_SIMO_DO.md

```bash
flutter run -d macos --dart-define-from-file=.env
flutter build macos --release --dart-define-from-file=.env
flutter build ipa --release
```

---

## 4. Known bugs, verified real, NOT fixed — say the word

- [ ] **macOS fetches `goal_logs` / `goal_progress` unpaginated** (`dashboard_repository.dart:386`,
  no `.range()`). Mobile paginates *because* PostgREST's `db-max-rows` truncates silently.
  On a large history the Mac reads real days as untouched and auto-fail writes `missed` over
  a real `done` — and the two devices genuinely oscillate. **Highest priority here.**
- [ ] **An AND compound with a data-less metric can never complete** (design limit). If one
  condition is a metric your devices don't record, HealthKit returns nothing for "no data"
  and "read denied" alike, and the app refuses to score silence as zero. Either switch that
  habit to **Any of these (OR)** (works today, no code change), or ask me to build the
  diagnostic — `HealthKitBridge.hasRecentData` exists and still has **zero callers**.
- [ ] **Reinstall reaches Supabase + RevenueCat pre-consent.** The Keychain session survives
  deletion; `has_completed_consent` doesn't. Same shape as the bug that got you rejected.
- [ ] **Pro modal makes a false claim on the paywall.** `aiCoachDesc` ends "Prefer your own
  OpenRouter account? That's free too" — BYOK is **Private-mode only**, and this renders on
  the 3.1.2 screen itself.
- [ ] **Life View shows a stranger's life by default** — `_LifeCalendar` falls back to
  `DateTime(2003)` with no DOB set. Should be an empty state.
- [ ] **`lifeWeeks` label vs months grid** — the app contradicts itself. Fix the string and
  the 30 non-UI locales together, after approval.
- [ ] **`_saveLocal()` runs once per applied change** in the desktop sweep — ~225 keychain
  writes returning from a 45-day absence. Perf only; hoisting adds an early-return path.
- [ ] **Reminder scheduling DST seed** — deliberately unchanged. `_nextInstanceOfTime` steps
  with `Duration(days: 1)` but on `tz.TZDateTime`, and `matchDateTimeComponents` re-matches
  wall-clock each time, so only the *seed* could be an hour off. Worth a look with a device.

## 6. Backlog / product

- [ ] Widget for iPhone & macOS
- [ ] Statistiche per obiettivi stile counter: sono binarie (failed/succeeded) o si tiene
  conto di quanto vicino ci sono arrivato?
- [ ] **Macro goals need a numeric target + progress bar.** `MacroTargetsConfig.enabled` is
  still `false` on **both** apps — the feature is not user-visible until:
  - UI: create/edit numeric target (amount + unit) + optional "link a habit" picker +
    progress bar, both apps, behind the flags (+ 5-locale i18n, Arabic native review)
  - Cloud-mode delete-snapshot: fetch-sum-before-delete so deleting a linked habit keeps the
    accumulated value (Private mode already snapshots)
  - Force-write the numeric columns on the Supabase UPDATE path so editing can *clear* a
    target or break a link
- [ ] **Screen Time question worth grilling:** a 10-minute app limit is obviously true at the
  start of the day. How is the number increasing *during* the day handled — is the habit
  re-checked, or is its first state fixed forever?

---

## 7. Fastlane Metadata Upload for macOS 1.4.0 (Build 31)
- [ ] Run the following command from `desktop/macos/fastlane` to update the release notes on App Store Connect:
  ```bash
  cd desktop/macos/fastlane
  
  # To update the macOS "What's New in This Version" (release notes) across all locales:
  fastlane update_notes
  
  # Or to upload everything including descriptions (dry-run first!):
  fastlane metadata
  ```

## iOS Sentry symbols — 2026-10-06

- [ ] In Xcode Organizer, validate/distribute `/Users/simo/Library/Developer/Xcode/Archives/2026-10-06/Runner Sentry symbols verified.xcarchive` (version 1.4.0 (51)), or create a fresh archive from the updated project. Its Sentry dSYM matches the reported UUID and the signed app has passed local verification. Older archives do not pick up this build-phase fix automatically. No App Store upload was performed in this task.

## macOS Sentry symbols — 2026-10-06

- [ ] Validate `/Users/simo/Library/Developer/Xcode/Archives/2026-10-06/Evolve macOS Sentry verified.xcarchive` in Xcode Organizer. This signed verification archive is version 1.4.0 build 30; create a fresh archive with the intended release build number before distribution if build 30 has already been uploaded. Both Intel and Apple Silicon symbols passed local verification. No App Store upload was performed.
