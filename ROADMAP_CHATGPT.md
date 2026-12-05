# HapticLang — Roadmap for ChatGPT / Codex

_Written 5 December 2026, 17:10 IST. Submission deadline: **6 December 2026** (SNH-AD-02)._

The Mac run passed 140 Flutter tests, including all 3,456 software round trips (288 messages × 4 environments × 3 profiles). Android and unsigned iPhone release builds compiled. See [BUILD_STATUS.md](BUILD_STATUS.md) for native checks and [the walkthrough](design/review/expanded/README.md) for screenshots and a captioned video. Sections 2 and 3 capture the incoming handoff. The decoder uses the selected domain and timing profile. Human recognition requires separate phone trials. Use the [updated demo](design/DEMO_SCRIPT.md) and [jury outline](design/JURY_OUTLINE.md).

This is the shared plan between **Claude Code** (implements and verifies the app) and
**ChatGPT / Codex** (product design, design review, presentation, demo video). Read it
together with `AGENTS.md`, `MASTER_PROMPT.md` and `BUILD_STATUS.md`.

---

## 1. What the challenge asks for, and where the app answers it

| Expected output | Where it lives in the app | Code |
| --- | --- | --- |
| Semantic-to-haptic conversion | **Communicate**: structured fields or JSON → standardized tactile sequence | `lib/src/lab/domain/semantic.dart`, `grammar.dart` |
| Multiple haptic patterns | 2 domains × 144 messages each (288 messages across two known domains); **Studio** vocabulary list | `grammar.dart` (`Vocabulary`) |
| Device capability adaptation | Renderer choice + per-dimension report (Native / Approximated / Not on this phone); **Device** screen | `sequence_adapter.dart`, native `HapticChannel.kt`, `AppDelegate.swift` |
| User personalization | **Calibrate** (threshold, comfort, short/long, tick count, environment) and **Studio** sliders | `touch_profile.dart` |
| Haptic feedback decoding | Machine decoder (durations, domain and timing profile) on every message + **Decode** blind sessions | `machine_decoder.dart`, `decode_session.dart` |
| Measurable recognition accuracy | **Insights**: per-field and whole-message accuracy, confusions, before/after, CSV | `decode_session.dart`, `insights_page.dart` |

Every parameter the challenge lists is a real control:

- **Device vibration hardware**: amplitude control, Android 16 frequency profile and envelope limits, iOS Core Haptics sharpness. Each is detected separately.
- **Duration**: tick, short, long and hold classes. The pulse-length scale and the short/long contrast are adjustable.
- **Intensity**: per-pulse strength between the user's weakest-felt floor and their comfortable maximum.
- **Frequency**: per-pulse carrier Hz on Android 16 hardware that supports envelopes, and sharpness on iPhone. Other phones show "Not on this phone".
- **Repetition**: urgency controls how many times the message plays (1×, 2×, or 2× after an attention signal).
- **User learning profile**: calibration results plus recommendations from decode mistakes. Each profile change gets a revision number so you can compare before and after.
- **Environmental conditions**: In hand, On a desk, In pocket, Walking / transit. Each one scales pulses, gaps, strength and contrast.
- **Urgency**: Routine, Important, Critical.

### The tactile grammar (standardized, shared by both domains)

```
[attention: 3 crisp ticks]        ← critical only
repeat 1× (routine) or 2× (important, critical), long gap between repeats:
  [identity]      direction / category   short·long pulses     smooth texture
  [magnitude]     distance / count       1–3 ticks             crisp, closer = stronger
  [confirmation]  ask | ok | wrong       hold | short·SHORT | LONG·long·long   (omitted for "none")
```

| Navigation direction | Pattern | Notification category | Pattern |
| --- | --- | --- | --- |
| Left | short · long | Message | short · short |
| Right | long · short | Call | long · long |
| Straight | long | Calendar | short · long · short |
| U-turn | long · long | Alarm | long · short · long |

Design rule: **the meaning is carried by rhythm** (length class, count, repetition), so a fixed-strength motor can still convey the fields through timing.
Intensity and frequency reinforce the meaning and personalize it. A fixed-strength motor loses no meaning. The
machine decoder shows this: it recovers every message from timings alone.

---

## 2. Original handoff status (be precise about what is verified)

| Item | Status |
| --- | --- |
| New engine, five sections, native changes | **Written by Claude on 5 Dec. Not yet compiled.** Claude's environment has no Flutter SDK, so Claude Code on the Mac must run the checks in §3. |
| Grammar round-trip property | Checked with an independent Python port of the same rules: all 3,456 combinations (2 domains × 144 messages × 4 environments × 3 extreme profiles) decode correctly. The longest message is 21.5 s, and every segment is 50–1,827 ms. The Dart test `test/unit/lab_engine_test.dart` repeats this check. |
| Earlier four-cue trainer (Practice/Test/History) | Verified on 5 Dec (95 tests, APK, iOS simulator). It is kept unchanged as "Four-cue trainer" in the ⋮ menu. |
| Felt output on a physical phone | **Not verified.** It needs a real Android phone or iPhone. |
| Recognition numbers for the pitch | **None yet.** Run real Decode sessions (§4) before quoting any accuracy. |
| Roobert font | Wired in the theme (`fontFamily: 'Roobert'`) with a platform fallback. The licensed font files must be added (`app/assets/fonts/README.md`). |

---

## 3. Original verification request for Claude Code (paste into Claude Code in the HapticLang folder)

```text
Read ROADMAP_CHATGPT.md §1–§3, then verify the new HapticLang engine.
From app/: flutter pub get, dart format --set-exit-if-changed lib test (format
if needed), flutter analyze, flutter test. Fix every analyzer issue and test
failure in lib/src/lab/**, test/unit/lab_engine_test.dart,
test/lab_widget_test.dart and the touched files (main.dart, haptic_output.dart,
local_store.dart, theme, fakes.dart, HapticChannel.kt, AppDelegate.swift)
without weakening tests or changing the grammar semantics. Keep the old
trainer tests passing. Then build: flutter build apk --release and the
unsigned iOS build used before; run integration_test on the Android
emulator. If Roobert .otf files exist in app/assets/fonts/, uncomment the
fonts block in pubspec.yaml and rebuild. Update BUILD_STATUS.md with exact
commands and results, copy the APK to releases/android/HapticLang.apk with a
fresh SHA256SUMS, and list anything still unverified.
```

---

## 4. Plan to the deadline

**Tonight (5 Dec)**
1. Claude Code: run §3 until analyze and tests are clean, then build the APK. _(Blocker for everything else.)_
2. Install the APK on a **physical Android phone**. Borrow one if needed, because an emulator cannot vibrate. Open **Device** and record the renderer and capability rows.
3. Run an eight-message Navigation **Decode** session with the default profile. Complete **Calibrate**, then repeat Decode under the same conditions. Copy the CSV into `private/results/`.
4. ChatGPT: polish the visuals (§5) based on real screenshots, not on the concept HTML.

**6 Dec, morning**
5. Record the demo video (≤ 5 min) using the script in §6.
6. Build the public presentation (§7) and add real numbers only from the CSV.
7. Clean up the repo: README, licence notes, no font files or keys committed. Then submit the presentation link, the repo link and the video.

**After the hackathon (do not promise these as done)**: live phone-to-phone messaging, GPS navigation, a background service,
a desktop studio, and a developer SDK package.

---

## 5. Design tasks for ChatGPT / Codex

- Typography: **Roobert** across the app. Proposed scale: Display 34/40 SemiBold (accuracy number), Headline 24/30 SemiBold,
  Title 18/24 SemiBold, Body 16/24 Regular, Caption 13/18 Medium, with tabular figures for timings and scores. Check it at 200% text size.
- Review each section against real screenshots: Communicate, Studio, Calibrate, Decode, Insights and Device. Raise layout issues as
  concrete file/widget changes for Claude Code to make. Do not hand-edit Dart.
- Sequence drawing (`sequence_view.dart`): bar height = strength, colour = texture, coloured underline = group.
  Propose a legend and colours that work in light and dark mode and pass WCAG contrast.
- App icon and store-style screenshots for the presentation.

---

## 6. Demo script (≤ 5 minutes)

1. **Problem (0:00–0:30)**: Notifications say "something happened", while touch can carry *what*, *where*, *how urgent* and *what to do*.
2. **Communicate (0:30–1:30)**: Pick "Turn left in 150 m · Important · Please confirm", show the JSON, show the groups in the drawing,
   then feel it. Switch to Notification and show "Incoming call" to prove the grammar is reused.
3. **Adaptation (1:30–2:10)**: Open the Device screen and point at the Native / Approximated / Not-on-this-phone rows. Show the
   "Decoding check" line: the app reads the four fields from the planned durations using the selected domain and timing profile. Test physical recognition separately.
4. **Personalization (2:10–3:10)**: Run a quick Calibrate, switch to *In pocket*, then use Studio's A/B comparison
   ("Feel edited" vs "Feel saved").
5. **Blind decoding (3:10–4:20)**: A judge puts the phone in a pocket and decodes 4 messages. Insights shows field accuracy,
   mix-ups and a recommendation. Apply it and point to before vs after.
6. **Close (4:20–5:00)**: Mention the six expected outputs, the 288-message grammar, the property test and the honest limits.

---

## 7. Presentation outline (public-view link)

1. Title and one-line pitch
2. Challenge → our answer (the table in §1)
3. The tactile grammar (the diagram and pattern table in §1)
4. Architecture: Structured input → Semantic encoder → Grammar → Personalization → Device adaptation → Native vibration → Human decoding → Insights
5. Device adaptation matrix (Android timing / amplitude / Android 16 frequency envelope / iPhone Core Haptics / no motor)
6. Personalization: calibration and recommendations, with a before/after chart **from real CSV data**
7. Results: accuracy per field (real sessions only; state n, phone and environment)
8. Testing: unit, widget and integration tests, plus the round-trip property over 3,456 combinations
9. Limits and next steps (§4, "After the hackathon")
10. Links: repo, APK, video

---

## 8. Honesty rules (from AGENTS.md)

- Label emulator, simulator and on-screen results clearly. Never present them as felt results.
- Quote accuracy only from recorded sessions, together with the number of trials, the phone model and the environment.
- Present "Frequency" as native only on hardware where the Device screen says Native.
- Roobert is licensed: do not commit the font files to a public repo unless the licence allows it.
