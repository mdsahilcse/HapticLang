# HapticLang mobile build status

Latest software verification: 6 December 2026 (fourth pass, Compose → Write). Write was implemented and tested, the launcher icon was designed, the new composer was checked on Android and version 1.1.0 (build 2) was packaged. The older verification sections describe previous releases.

## Tutorial and deck (6 December, evening)

- **Tutorial:** an 8:30 narrated walkthrough (`design/demo/HapticLang-tutorial.mp4`, 9 chapters, English captions) and the same steps as text (`design/demo/TUTORIAL.md`). It was recorded from the packaged Android app on the emulator. Checks: a full ffmpeg decode with no errors, chapters intact after a remux, and sampled frames. On-screen scores in the video are emulator practice.
- **Demo:** a 3:18 narrated demo (`design/demo/HapticLang-demo.mp4`, 9 chapters, captions) replaces the 28-second clip. The script was rewritten in a conversational tone and re-voiced, using the same emulator screens.
- **iPhone release:** the home-screen name is now "HapticLang" (it was "Hapticlang") in `ios/Runner/Info.plist`. The packaged unsigned build was repackaged, not recompiled: its Info.plist carries the new name, and 68 macOS `._` metadata files were removed from the bundle. The compiled code is the same 1.1.0 (build 2) build from this morning, which already includes every source change. The next `flutter build ios` will produce the same name from source.
- **Deck:** rebuilt as 6 slides in the SNH App Development order (Basic Information, Problem & Context, Solution Overview, App Development, Impact & Demo, and the App Development checklist), in the dense diagram-and-screenshot style of the reference decks. A PDF copy is included. Recognition accuracy is not quoted, because no physical-phone numbers were recorded.

## Demo and presentation revision

Md Sahil reported completing physical recognition testing on a phone. The device, trial counts and scores were not supplied. The earlier 28-second demo showed the workflow using emulator screens, animated pulse diagrams, and voice-only audio. The video decoded cleanly and the captions were checked against the recorded narration. The five-slide PowerPoint follows the organizer’s App Development order.

## Fourth pass (6 December): Compose → Write — verified in software

### What changed

- **Write / Fields switch.** A compact segmented switch now sits at the top of Compose. It stays in view at 200% text on a 320 pt phone because it comes before the intro. **Fields is still the default**, so structured directions and notifications open exactly as before, one tap away.
- **Write mode** (`lib/src/lab/ui/pages/write_panel.dart`) accepts any Unicode text. Typing updates the rhythm drawing on every edit. The screen also shows:
  - a byte strip (each character and its bits);
  - part navigation (‹ Part 2 of 5 · "…" ›);
  - a Feel / Preview / Stop button;
  - the "On this phone" support table, with the fallback reason when there is one.

  Five samples are included: `Hi 👋`, `On my way`, `Привет`, `你好` and `مرحبا`. Empty text shows an empty state, and nothing can be played.
- **Text rhythm method** (`lib/src/lab/domain/text_rhythm.dart`). It is deterministic and reversible:
  - The text is read as UTF-8 bytes, exactly as typed (no normalisation).
  - Each byte becomes 8 pulses, most significant bit first: short pulse = 0, long pulse = 1.
  - Pulses within a byte use the in-group gap; bytes are separated by the group gap.
  - Text is split into parts of at most 4 bytes. Each part must also fit the native limits of 128 segments and 30,000 ms. With the slowest profile a part holds 2 bytes, and a character may span two parts; the byte strip labels continuation bytes.
  - The limit is 160 UTF-8 bytes. Longer typed or pasted text is cut on a grapheme boundary, so emoji are never split.
  - `decodeTextParts` recovers the text from durations and the shared timing profile alone. The screen runs this round trip live ("Reversible: … gives back exactly your text").
  - **Labelled honestly** on screen: "an exact code for machines and patient practice, not a quick-to-learn language. For directions and alerts meant to be understood by feel, use Fields."
- **Same playback path.** Parts go through `adaptSequence` → `SequencePlayer`, the path structured messages use. That gives them the touch profile and environment, device fallback (on-screen preview when there is no motor), native interruption, foreground-loss stop and token-scoped cancel. Editing the text, switching parts or switching mode stops a playing part, so the cursor never runs over a stale timeline.
- **Compose typography and spacing.**
  - Each mode opens with a small accent kicker, a headline (`headlineMedium`, weight 500, −0.5 tracking, 1.15 line height) and a muted lede at 1.5 line height.
  - Section headings on Compose get 32 px above (other pages keep 24).
  - Waveforms sit on a filled "stage". The new `HlColors.surface` token is white in light mode and `#191C18` in dark mode, so both themes stay balanced.
  - Other sections were not redesigned. `LabHeading.top` defaults to the previous value.
- `HapticSequence` gained `source` (non-null for text parts) and a `HapticSequence.custom` factory that enforces `checkBounds`. `blendTexture` is now shared by the grammar and the text encoder. Grammar sequences, the machine decoder and Decode scoring are unchanged.

### Verification (from `app/`, Flutter 3.50.1 at `/private/tmp/hapticlang-toolchain/flutter/bin`)

| Check | Result |
| --- | --- |
| `dart format lib test integration_test` | 0 files changed on the final run |
| `flutter analyze` | No issues found |
| `flutter test` | **170 passed, 0 failed** (was 140). New: `test/unit/text_rhythm_test.dart` (19) and the "Compose → Write" group in `test/lab_widget_test.dart` (11). All earlier tests pass **unchanged** |
| Android integration, `flutter test integration_test -d emulator-5580` (Android 16 API 36 arm64) | **10 passed** (4 trainer + 6 lab). New test: a text part at the slowest profile through the real channel |
| iOS integration, `flutter test integration_test -d 7DD761EB-3E50-4892-A099-28CAA2CD7B4C` (HapticLangQA, iOS 27.2) | **10 passed** |
| `flutter build apk --release --target-platform android-arm,android-arm64,android-x64` | Succeeded. `build/app/outputs/flutter-apk/app-release.apk`, 50.3 MB, SHA-256 `a004e034dfaf460d25a22656654cad0518390f588b624f0edbadbb5f54f838e6`. [Packaged APK](releases/android/HapticLang.apk) passed v2 signature and checksum verification. It uses the previous release’s signing certificate and contains arm64, ARMv7 and x86-64 |
| `flutter build ios --config-only --no-codesign --release`, then `xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release -sdk iphoneos -destination generic/platform=iOS -derivedDataPath build/ios/dd-device CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= build` | Succeeded: `build/ios/dd-device/Build/Products/Release-iphoneos/Runner.app` (App.framework rebuilt 15:14). Packaged the [unsigned iPhone archive](releases/ios/HapticLang-unsigned-iphone.zip) and checked its archive integrity and arm64 iPhoneOS binaries |
| `xcodebuild … -configuration Debug -sdk iphonesimulator … -derivedDataPath build/ios/dd-sim CODE_SIGNING_ALLOWED=NO build` | Succeeded |
| Release APK on the emulator | `flutter install --release -d emulator-5580`, then `flutter run --release --no-resident --use-application-binary build/app/outputs/flutter-apk/app-release.apk`. `flutter screenshot` showed Compose opening in Fields with the Write / Fields switch at the top |

What the new tests cover:

- **Unit tests:**
  - Empty text; bit order (`H` = `01001000` → S L S S L S S S); gap roles.
  - Round trips for emoji, ZWJ families, flags, CJK, Arabic, Devanagari, combining vs precomposed é, and tabs and newlines.
  - Determinism; 160-byte text in 40 bounded parts.
  - Cutting text on a character boundary at the limit.
  - The slowest profile, where every part stays ≤ 30,000 ms and characters span parts.
  - Corrupted rhythms raise `TextDecodeException`.
  - Adapter choice for no motor, iPhone, fixed-strength and envelope Android.
- **Widget tests:**
  - Fields is the default and Navigation / Notification still work.
  - Empty state; an emoji part plays exactly the drawn timings.
  - Editing while playing stops the part, cancels the native token and redraws the timeline, and the stale timer cannot fire.
  - Stop cancels.
  - Long-text part navigation; shortening the text keeps the selected part in range.
  - Pasted text over the limit keeps the emoji whole.
  - No motor previews on screen with nothing sent natively.
  - A native engine stop shows "Try again"; leaving the foreground cancels.
  - Write at 200% text on 320×568 for no-motor and iPhone, with tap-target, label and contrast guidelines checked.

Emulator log for the new path (software requests and replies only, nothing felt):

```
LAB text parts=4 longest=29615ms segments=63
LAB text requested=androidTiming reply=requested applied=androidTiming detail="createWaveform"
LAB text requested=androidAmplitude reply=requested applied=androidAmplitude detail="createWaveform"
LAB text requested=androidEnvelope reply=requested applied=androidAmplitude detail="Envelope has 127 points; limit 16. createWaveform"
```

iOS simulator: `LAB text requested=coreHaptics reply=unsupported "Simulator has no Taptic Engine."`

### Phone checks and remaining limits

- **Felt output and recognition.** Felt output of text parts is unverified on every phone. Nobody has tried to read the text code by touch. It is long (about 11 s per 4 bytes at default timing, and up to about 30 s per 2-byte part at the slowest profile). The screen says so and points people to Fields.
- **Write on screen.** The packaged APK was installed on a separate Android 16 emulator, typed “OK”, observed 16 pulses and played the visual timeline. The deck and demo use app screenshots.
- **Envelope rendering.** Text parts always exceed a 16-point envelope, so on such Android phones they use strength control. The fallback reason is shown.
- **Unsaved text.** The written text is not persisted; it lasts until the app closes.
- **Next objective.** Run a physical-phone pilot with the structured navigation vocabulary and compare perceived output for one short text part.

## Third-pass summary (5 December)

| Check | Verified result (5 Dec, third pass) |
| --- | --- |
| Formatting | `dart format --set-exit-if-changed lib test integration_test` → 0 changed (the first run reformatted 39 files to the Dart 3.14 style, including old trainer files; formatting only) |
| Static analysis | `flutter analyze` → No issues found |
| Unit and widget tests | `flutter test` → **140 passed, 0 failed**. This includes every earlier trainer test, `lab_engine_test`, `lab_widget_test` (15) and `semantic_distance_test` |
| Android integration (emulator-5580, Android 16 API 36 arm64) | `flutter test integration_test -d emulator-5580` → **9 passed** (4 trainer + 5 lab) |
| iOS integration (HapticLangQA simulator, iOS 27.2) | `flutter test integration_test -d 7DD761EB-3E50-4892-A099-28CAA2CD7B4C` → **9 passed** |
| Android release APK | `flutter build apk --release` → [HapticLang.apk](releases/android/HapticLang.apk), 50.1 MB (was 48.5 MB), development key. SHA-256 `1f9de4cc8e953ff6dc1c8f0dae5c47cfd7cab281be7ce467ea23ddc564d3e4dd`; `shasum -a 256 -c SHA256SUMS` → OK. Installed with `flutter install --release`. `flutter run --release --no-resident` opened the lab (Communicate, with Compose/Studio/Calibrate/Decode/Insights tabs). |
| iOS unsigned device build | `xcodebuild … -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO build` → succeeded (`build/ios/dd-device/Build/Products/Release-iphoneos/Runner.app`). The [current unsigned iPhone archive](releases/ios/HapticLang-unsigned-iphone.zip) passed archive integrity checks. Its Runner and App.framework binaries target arm64 iPhoneOS. |
| iOS unsigned simulator build | `xcodebuild … -configuration Debug -sdk iphonesimulator CODE_SIGNING_ALLOWED=NO build` → succeeded |
| Physical playback (felt output) | **Not verified.** No physical handset |
| Recognition pilot | Not started. No accuracy figures exist. Procedure in `design/PHONE_PILOT.md` |

## Third pass (5 December, evening): full challenge engine — verified in software

### What it contains

- **Sections.** New five-section app (`app/lib/src/lab/`): Communicate (bottom-bar label "Compose"), Studio, Calibrate, Decode and Insights, plus a Device screen. Production `main()` opens this lab. The earlier trainer is unchanged and reachable from the ⋮ menu as "Four-cue trainer".
- **Messages.** Semantic messages in two domains: navigation (direction, distance, urgency, confirmation) and notification (category, count, urgency, confirmation). Input comes from fields or JSON.
- **Grammar.** One tactile grammar with per-pulse duration, intensity, texture/frequency and urgency-driven repetition. A touch profile and environment presets personalize it. Grammar semantics were not changed in this pass.
- **Device adaptation.** Android timing, amplitude and the API 36 envelope with per-pulse Hz; iOS per-pulse intensity and sharpness; on-screen display. Native limits are 128 segments, 2,000 ms per segment and 30,000 ms per message (`HapticChannel.kt`, `AppDelegate.swift`).
- **Machine decoder** (`machine_decoder.dart`). It reads the on/off **durations only**, but it is **given two shared inputs: the sender's timing profile (`SignalTiming`, scaled by the touch profile and environment) and the message domain** (which selects the vocabulary). It does not infer either one, and it ignores strength and texture. The round-trip test therefore shows the grammar is unambiguous *when the receiver knows the timing profile and domain*. It is not a blind decoder. The Communicate "Decoding check" text and the code comments now say this.
- **Decoding and results.** Blind decode sessions, per-field accuracy, confusions, recommendations, before/after comparison and CSV export.
- **Roobert.** No `.otf` files are in `app/assets/fonts/` (only the README), so the pubspec fonts block stays commented and the platform fallback font is used.

### Fixes made while verifying

| Area | Problem | Fix | Regression test |
| --- | --- | --- | --- |
| Analyzer | `local_store.dart` returned the wrong closure type in `loadDoc`; `lab_controller.dart` did not use an initializing formal; `sequence_adapter.dart` used `!= null ? !` | Explicit type argument `_read<Object?>`; private named parameter `required this._store` (callers still pass `store:`); `envelope?.first.frequencyHz` | `flutter analyze` clean |
| Decode scroll | After "Next message", the page kept the old scroll offset, so "Play message" was off-screen | Each message gets a fresh scroll position (`PageBody(key: ValueKey(_index))`) | The existing "a blind decode session is recorded" test now passes unchanged |
| Decode scoring: renderer lock | The session required the *first* message's renderer for every message. The adapter chooses per message (e.g. envelope for a short routine message, amplitude for a long critical one), so later messages always failed with "vibration mode changed" and the session could not finish on such phones | Each play requires the renderer chosen for *that* message, so a native fallback still fails visibly. Felt and on-screen modes are never mixed in one session. The session records every renderer used (e.g. "Vibration with frequency control + Vibration with strength control") | "a session whose messages need different renderers finishes and records every renderer used" (failed before the fix) |
| Decode scoring: profile | The revision and environment were read when the session *ended*, and each message used the *live* profile | The profile is frozen at session start and used for every message and for the record | "the session keeps the profile it started with" (failed before) |
| Decode scoring: double tap | A second tap on "See results" before the save finished crashed or recorded a duplicate; a double tap on "Next message" could skip a message | `_next` ignores taps unless the answer is revealed and no save is in progress | "finishing twice records one session" (failed before) |
| Layout at 200% text, 320 pt wide | `LabHeading` with a trailing widget overflowed by 135 px; the sequence legend overflowed by 29 px | `LabHeading` uses an `OverflowBar` (trailing widget moves below the title); legend labels are `Flexible` | Four "every section fits at 200% text…" tests |

### New automated coverage

- **`test/lab_widget_test.dart`**, 15 tests:
  - Interruption: a native engine stop leaves the answers locked and a stale timer cannot mark the message heard. Leaving the foreground cancels the native token and nothing is scored.
  - Accessibility: every section and the Device screen at 200% text on a 320×568 phone for four profiles (no motor, iOS simulator, fixed-strength Android, iPhone). No layout exceptions, including after scrolling to the end. `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline` and `textContrastGuideline` are checked on each section's first screen.
  - No-motor fallback: an on-screen preview, nothing sent natively, and all four dimensions reported "Approximated".
- **`integration_test/lab_device_test.dart`** (new, 5 tests, real method channel):
  - The longest message (21,538 ms, 41 segments, 21 pulses) passes native validation for each renderer.
  - Real capabilities adapt and play short and long messages.
  - Native rejects 130 entries.
  - `SequencePlayer` stop beats the late timer.
  - Production `main()` opens `LabShell`, and leaving the foreground stops a message.

Emulator log (verbatim, software requests and replies only; nothing was felt):

```
LAB longest=21538ms segments=41 pulses=21
LAB play requested=androidTiming reply=requested applied=androidTiming detail="createWaveform"
LAB play requested=androidAmplitude reply=requested applied=androidAmplitude detail="createWaveform"
LAB play requested=androidEnvelope reply=requested applied=androidAmplitude detail="Envelope has 83 points; limit 16. createWaveform"
LAB over-limit reply=failed "Waveform must have 2..129 entries."
LAB main() launch=ok feel="Preview on screen" interrupted=ok
```

iOS simulator log: `LAB play requested=coreHaptics reply=unsupported "Simulator has no Taptic Engine."` and `LAB main() launch=ok feel="Preview on screen" interrupted=ok`.

### Commands run in this pass (from `app/`, Flutter at `/private/tmp/hapticlang-toolchain/flutter/bin`)

1. `flutter pub get` → resolved
2. `dart format --set-exit-if-changed lib test integration_test` → 39 files reformatted, then 0 changed on rerun
3. `flutter analyze` → 3 issues (1 error, 2 infos), fixed → No issues found
4. `flutter test` → 124 passed, 1 failed (decode scroll). After the fixes and new tests → 140 passed
5. `flutter test integration_test -d emulator-5580` → 9 passed (the first run had 2 failures in my new test, which checked `canVibrate` instead of the native `hasActuator`; corrected)
6. `flutter test integration_test -d 7DD761EB-3E50-4892-A099-28CAA2CD7B4C` (HapticLangQA) → 9 passed
7. `flutter build apk --release` → 50.1 MB
8. `flutter build ios --config-only --no-codesign --release`, then:
   - `xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build/ios/dd-device CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= build` → succeeded
   - `xcodebuild … -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath build/ios/dd-sim CODE_SIGNING_ALLOWED=NO build` → succeeded
9. `cp build/app/outputs/flutter-apk/app-release.apk ../releases/android/HapticLang.apk`, new `SHA256SUMS`, `shasum -a 256 -c SHA256SUMS` → OK
10. `flutter install --release -d emulator-5580`, `flutter run --release -d emulator-5580 --no-resident`, `flutter screenshot` → the lab is visible on launch. That run rebuilt an arm64-only APK into `build/`; the universal APK was then rebuilt with `--target-platform android-arm,android-arm64,android-x64`, verified all three native libraries, installed the packaged APK and confirmed the Communicate screen after cold launch. The APK passed v2 signature verification and uses the same signing certificate as the previous release.

### Still unverified after this pass

- **Felt output.** Any felt output, on any phone. Recognition accuracy (no Decode sessions with people).
- **Core Haptics.** Per-pulse intensity and sharpness arrays: Swift compiles, but the simulator has no Taptic Engine, so the path was never executed.
- **Android envelope on hardware.** The API 36 envelope path for full messages ran on the emulator only, as a native fallback (16-point limit). A successful multi-point envelope message on hardware was not observed.
- **Mixed renderers.** Mixed-renderer sessions are recorded with a combined renderer label. Insights compares sessions by felt vs on-screen, not by renderer.
- **Android preemption.** Android has no callback when another app or system vibration preempts ours, so such a message would still be scored as heard. Foreground loss is handled.
- **Accessibility depth.** Guideline checks ran on each section's first viewport. A manual TalkBack/VoiceOver walk-through has not been done.
- **Roobert.** The font files are absent.

## Historical mobile checks for the earlier trainer

Reran `flutter analyze`, `flutter test` and `flutter test integration_test -d emulator-5580` on the final revision. Android accepted timing and envelope requests in the integration harness. The emulator UI correctly uses visual practice. A scripted eight-cue exercise persisted across a cold restart. The final APK also retained pocket placement and spaced timing after restart. [Android screenshots and test procedure](design/review/android-mobile/README.md).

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
6. Verified the final APK with Android build-tools 36.0.0 using `apksigner verify --verbose`.
7. `mkdir -p ../releases/android` and `cp … app-release.apk ../releases/android/HapticLang.apk` → done
8. Generated [SHA256SUMS](releases/android/SHA256SUMS) and checked it with `shasum -a 256 -c SHA256SUMS`.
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
- All verification here is software-only.

## Next objective

Install `releases/android/HapticLang.apk` on a physical Android phone. First run `flutter test integration_test/lab_device_test.dart -d <phone-id>` and record whether `androidEnvelope` is applied for real messages. Then feel a routine, an important and a critical message in Communicate, and run one 8-message Decode session. Then run the `design/PHONE_PILOT.md` checks for the trainer:
1. All four cues, in hand and in pocket.
2. Confirm "Stop" and backgrounding end the vibration at once.
3. Check Device details.
4. Run one eight-cue test.

Then repeat on an iPhone once a signing identity is enrolled, including an interruption during a cue. Use the [offline score sheet](design/score.html) with the full CSV export to summarize completed vibration rounds.
