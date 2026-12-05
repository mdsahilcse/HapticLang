# HapticLang mobile build status

Updated 5 December 2026 after Claude Code implementation and Codex verification. Only Android and iOS are release targets.

## Summary

| Check | Latest verified result |
| --- | --- |
| Static analysis | `flutter analyze` → No issues found |
| Unit and widget tests | `flutter test` → 95 passed, 0 failed |
| Android release APK | [HapticLang.apk](releases/android/HapticLang.apk), 48.5 MB, Android 7 or later. Development key for sideloading. APK v2 signature and SHA-256 checksum verified. Installed and launched on the Android 16 emulator. |
| Android native adapter | All four integration tests passed again on the Android 16 arm64 emulator after the interruption fix. |
| iOS unsigned device build | [Unsigned arm64 app](releases/ios/HapticLang-unsigned-iphone.zip) compiled with Xcode 27.2 for iOS 15 or later. Install through a signed Xcode build. |
| iOS simulator | Launched on an iPhone 17 simulator running iOS 27.2. All four native integration tests passed. [Practice screenshot](design/review/ios-mobile/practice.png). Physical iPhone and signing identity pending. |
| Physical playback (felt output) | **Not verified.** No physical handset |
| Recognition pilot | Not started. Procedure in `design/PHONE_PILOT.md` |

## Mobile checks

Codex reran `flutter analyze`, `flutter test` and `flutter test integration_test -d emulator-5580` on the final revision. Android accepted timing and envelope requests in the integration harness. The emulator UI correctly uses visual practice. A scripted eight-cue exercise persisted across a cold restart. The final APK also retained pocket placement and spaced timing after restart. [Android screenshots and test procedure](design/review/android-mobile/README.md).

On the iPhone simulator, `flutter test integration_test -d <simulator-id>` verified the no-motor fallback, private storage, app launch and interruption behavior.

Xcode compiled both the device and simulator targets with signing disabled. The iPhone archive passed ZIP integrity verification. Use the [project guide](README.md) to sign and install from source.

## Toolchain (inherited)

- Flutter 3.50.1 (stable) and Dart 3.14.0, at `/private/tmp/hapticlang-toolchain/flutter`
- Android SDK 36.0.0 (platform android-36, build-tools 36.0.0), at `/private/tmp/hapticlang-toolchain/android-sdk`
- OpenJDK 21.0.12
- Xcode 27.2 (27B52), licensed. CocoaPods is not needed: the iOS build resolves Swift packages.

## Second pass (5 December): review finding and UI fixes

### Native engine interruption (review finding)

**Problem.** On iOS, `CHHapticEngine.stoppedHandler` and `resetHandler` cleared the player without telling Dart. If the system stopped the engine mid-cue, the Dart timer could still mark the cue completed, and it could then be scored.

**Fix in iOS (`ios/Runner/AppDelegate.swift`):**
- Both handlers now hop to the main queue.
- They report `playbackInterrupted {token, reason}` to Dart for the cue still playing, then clear the token. The reset handler restarts the engine afterwards.
- The player is a `CHHapticAdvancedPatternPlayer`. Its `completionHandler` clears the token on natural completion, but only if the token is still current. A late engine event therefore never names a finished, cancelled or replaced cue.
- All token and player state is only touched on the main queue.

**Fix in Dart:**
- `HapticOutput.interruptions` is a new stream, fed by a method-call handler in `MethodChannelHapticOutput`. Malformed reports are dropped.
- `PlaybackController` ends the presentation as **interrupted**, never completed, only when the report's token is the current busy one.
- Reports after a stop, after completion, for a replaced cue, or while a later cue is still dispatching are ignored.

**Test flow.** The trial follows the existing path:
- The interrupted presentation is marked unscored.
- The same cue is queued again, bounded at 4 retries.
- An answer bound to the interrupted presentation is rejected.
- The screen shows "Playback stopped. Try this cue again."

**Android.** The Vibrator API has no stop callback, so the stream stays silent there. Foreground loss is already handled by `AppLifecycleListener` and `MainActivity.onPause`.

**Regression coverage, all passing:**

| Test file | What it covers |
| --- | --- |
| `test/unit/playback_controller_test.dart` (3 new) | The owning cue ends interrupted, and the timer cannot complete it afterwards. A report for a replaced cue does not stop the newer cue. Reports after stop or completion, or during a later dispatch, are ignored. |
| `test/unit/study_controller_test.dart` (new) | An engine stop mid-cue leaves the trial unscored and retries the same cue. A late answer for the old presentation is rejected. The retry scores normally. |
| `test/unit/native_contract_test.dart` (1 new) | A real platform message on `dev.hapticlang/haptics` becomes a token event. Malformed reports are dropped. |
| `test/widget_test.dart` (1 new) | An engine stop during a test cue keeps "Cue 1 of 8", shows the retry message, and the stale timer never opens "Which way?". |

### UI fixes

- **Duration label position.** The Practice end-time label was placed in a flexible slot, so it sat near the middle. It is now positioned so its right edge is at the end of the last pulse, on the same shared scale as the drawing, including for shorter cues. Covered by widget tests at text ×1 and ×2, for Turn left now (longest) and Turn left soon (1.0 s). They check the label's right edge against the computed pulse-span end to within 0.5 px.
- **History wording.** "felt like" was replaced with neutral wording for both vibration tests and on-screen practice, for example "Turn right soon was answered as turn left soon · 2 times". A new widget test runs a full on-screen practice round and checks the wording.

### Open scope closed from the first pass

- The release APK was copied to `releases/android/HapticLang.apk`.
- The seven obsolete comment-only stubs were removed: `learn_page`, `studio_page`, `studio_inspector`, `decode_page`, `results_page`, `play_shortcut` and `target_picker`.
- The unused Flutter template desktop runners `app/linux`, `app/macos` and `app/windows` were removed. No `web/` folder exists.
- After the removals, `flutter analyze` (no issues), `flutter test` (95 passed) and `flutter build apk --release` (Gradle up to date) were run again.

### Commands run in this pass (from `app/`, in order)

1. `flutter analyze` → no issues
2. `flutter test` → 94 passed and 1 failed. The new 200% alignment test tapped an off-screen control; a scroll was added to the test. Rerun: 95 passed.
3. `flutter build apk --release` → built 48.5 MB
4. `flutter build ios --config-only --no-codesign` → done
5. `xcodebuild … CODE_SIGNING_ALLOWED=NO … build` (exact command above) → BUILD SUCCEEDED
6. Codex verified the final APK with Android build-tools 36.0.0 using `apksigner verify --verbose`.
7. `mkdir -p ../releases/android` and `cp … app-release.apk ../releases/android/HapticLang.apk` → done
8. Codex generated [SHA256SUMS](releases/android/SHA256SUMS) and checked it with `shasum -a 256 -c SHA256SUMS`.
9. `rm` of the 7 stub files, `rm -r linux macos windows` → done
10. `flutter analyze` → no issues. `flutter test` → 95 passed. `flutter build apk --release` → built (up to date).

## First pass (5 December): summary

- **Integration.** Integrated the mobile-only shell (Practice, Test, History), Settings with Device details, local persistence, and the rewritten native adapters.
- **Fixes.** A dispatch race in `PlaybackController.present()`, and fractional schema versions being accepted.
- **Emulator log, Android 16 (verbatim):**

```
CAPS platform=android motor=true simulator=true amplitude=true frequency=30.0-300.0 resonant=150.0 envelopePoints=16 sharpness=false os="Android 16 (API 36)"
STORAGE /data/user/0/dev.hapticlang.hapticlang/files/hapticlang
PLAY timing applied=Renderer.androidTiming
PLAY envelope applied=androidEnvelope detail="Envelope at 170 Hz"
UI label=Preview rhythm interrupted=ok
```

These are software requests and replies only. Nothing was felt or measured.

## Implemented features

- **Shell.** Practice, Test and History use a bottom navigation bar, with Settings behind an icon.
  - Practice has an overflow menu with "Copy cue" and "Paste cue" (validated, with plain errors).
  - History has a menu item "Copy results (CSV)".
  - Navigation is hidden during a test.
  - Playback stops on tab change and when the app becomes inactive, hidden or paused.
- **Practice.** The app opens on "Turn left now". The rhythm is drawn on a shared scale, with the end time at the last pulse. A single full-width "Feel cue" button sits under it ("Preview rhythm" without a motor). Direction and timing use segmented controls. Below them is the "All four cues" list.
- **Test.**
  - There is a comfort gate before the first vibration test.
  - It plays eight cues, two of each, in random order.
  - The questions come one at a time: "Which way?" then "How soon?".
  - No hints appear in text or semantics.
  - Answers are bound to the presentation token.
  - Interrupted cues are retried unscored.
- **History.** It shows "Both answers correct", "Direction" and "Timing", plus neutral mix-up lines and a suggestion the user chooses to apply. Vibration tests and on-screen practice are kept separate. The empty state reads "Your first test will appear here.".
- **Settings.** A comfort sample, "Where is your phone?", "Pulse spacing", strength (only where supported), and copying or clearing results. Device details are on their own screen.
- **Persistence.** Strict, versioned files in app-private storage. Writes are atomic and serialized, and corrupt files are set aside. The app works offline, with no hosted service.

## Eight challenge factors

| Factor | Implementation | Automated evidence | Physical evidence |
| --- | --- | --- | --- |
| Device hardware | Each control is detected separately. Renderer order: envelope → amplitude → timing → on-screen. iOS engine stops are reported to Dart. | Adapter, native-contract, controller and study tests; emulator integration (first pass) | None |
| Duration | 120, 300, 120 and 380 ms base timings, bounded in Dart and checked again natively | `timing_plan_test` (all cues × spacings × placements, decoder round trip) | None |
| Intensity | Strength presets only with amplitude control. Android -1 means the phone's default. iOS intensity 0..1 | Adapter tests | None |
| Frequency | Android 16 carrier Hz, validated against the frequency profile and envelope limits, with a fallback and a reason. iOS sharpness is perceptual, not Hz | Adapter tests; emulator envelope at 170 Hz | None |
| Repetition | Two of each cue per block. Interrupted or failed cues are retried, bounded at 4 | Study, study-controller and widget tests | None |
| User profile | Versioned, persisted, and frozen for each block | Profile, local-store and widget restart tests | None |
| Environment (hand or pocket) | Pocket: pulses ×1.15, gaps ×1.3, one strength step stronger, lower iOS sharpness | Timing and adapter tests | None |
| Urgency | One tap means soon, two taps mean now, after a 380 ms pause | Timing and decoder tests | None |

## Unresolved issues and blocked steps

- Android store publication requires a release signing key. The local APK is ready for handset testing.
- **iOS on hardware.** This needs an enrolled signing identity and an iPhone. Then run `flutter test integration_test -d <iphone-id>`. The `stoppedHandler` and `resetHandler` path can only be exercised on hardware; one way to provoke it is an incoming call or Siri during a cue.
- **Physical Android handset.** Follow `design/PHONE_PILOT.md`.

## Disclosures

- Runtime packages: `material_ui` and `cupertino_icons`. Dev-only: `fake_async`, `flutter_lints`, and the SDK's `integration_test`.
- Test hardware fixtures are simulated capability reports, not measurements.
- The code and tests were written with AI assistance (Claude Code). All verification here is software-only.

## Next objective

Install `releases/android/HapticLang.apk` on a physical Android phone and run the `design/PHONE_PILOT.md` checks:
1. All four cues, in hand and in pocket.
2. Confirm "Stop" and backgrounding end the vibration at once.
3. Check Device details.
4. Run one eight-cue test.

Then repeat on an iPhone once a signing identity is enrolled, including an interruption during a cue. Use the [offline score sheet](design/score.html) with the full CSV export to summarize completed vibration rounds.
