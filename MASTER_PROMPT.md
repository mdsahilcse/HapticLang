# HapticLang mobile build brief

Deliver an installable Android APK and an iOS phone app for SNH-AD-02. The phone’s vibration motor is the primary interface. Desktop and browser previews serve internal visual practice. Keep packaging, pairing, networking, and desktop features out of the mobile release work.

## Expanded mobile release

The 5 December handoff expands the main experience to Communicate, Studio, Calibrate, Decode, Insights and Device. Follow [the expanded roadmap](ROADMAP_CHATGPT.md) for these screens and the version 2 grammar. Use [the build record](BUILD_STATUS.md) for current verification. The two-field version 1 trainer remains available through More. The older Practice, Test and History requirements below describe that trainer.

## First minute in the four-cue trainer

Open on Practice with “Turn left now” as the current cue. Show the rhythm at a consistent time scale. Put one full-width “Feel cue” button directly beneath it. On a device without an actuator use “Preview rhythm”. Let people change direction and urgency without scrolling past a tutorial. Provide a comfortable sample in Settings before the first blind exercise. Turn off playback on backgrounding or cancellation.

Use a quiet, familiar phone layout. Follow the native system typeface on each platform, sentence case, normal spacing, regular body weight and semibold screen titles. Use one neutral page background, thin dividers and a single accent for the current action. Remove card stacks, decorative badges, all-caps captions, numbered panels, keyboard tips, schema metadata and fake device connections from practice. Keep the signal drawing with proportional pulse widths and a visible pause. Do not put text inside narrow pulse groups. Support large text, screen readers and reduced motion.

Practice, Test and History are the main destinations. Keep the cue editor within Practice or its menu. Put advanced settings and import/export behind secondary actions. On Test, give one instruction at a time. Withhold all answer hints through playback, including assistive labels and audio. On History use everyday language, for example “Direction 6 of 8”. Offer an actionable empty state.

Use Apple’s Voice Memos as a reference for proximity of waveform and transport controls. [Voice Memos](https://support.apple.com/en-ie/guide/iphone/iph4d2a39a3b/ios)

## Cue Language and Local Data

Use a small, typed, versioned message schema. Keep transport IDs, session IDs, and delivery state outside the core cue. Ship a documented example with a golden test fixture.

```json
{"version":1,"kind":"navigation","direction":"left","timing":"now"}
```

Use these starting values and document any tuning based on real hardware.

| Part | Rule |
| --- | --- |
| Short and long | 120 ms and 300 ms |
| Gap within a group | 120 ms |
| Gap between groups | 380 ms |
| Left and Right | Short–long and long–short |
| Soon and Now | One short and two shorts |
| Standard and Spaced | 1.0× and 1.35× timing scales |

Encode each message into one normalized sequence of on/off segments with bounded durations and a total duration. Generate playback and the waveform from that same sequence. Separate the cue encoder and recognition-study logic from Flutter and native APIs so Dart unit tests can cover both. Include a parser for generated rhythm data with the known profile and defined tolerance, or an equivalent round-trip check over the defined grammar. Treat that check as a software property. Human recognition is measured separately.

Validate schema versions, permitted cue types and values, input size, and profile bounds before preview, import, or playback. Use locally persisted, versioned profiles and results with a clear migration path. Save completed results consistently and make exports deterministic for the same result set. Ask for no contacts, location, or account access for the core experience.

### Challenge Requirement Coverage

Keep the structured cue and the playback adaptation separate. Encode the cue’s meaning once, then adapt the pattern using the device capabilities, the saved user profile, and the selected context. The same cue should retain its direction and urgency across supported playback modes. In `BUILD_STATUS.md`, track the implementation, automated evidence, and physical-device evidence for each factor.

| Challenge factor | Implementation and evidence |
| --- | --- |
| Device vibration hardware | Detect support for native haptics, amplitude, and frequency control independently. Choose a supported renderer and label the active mode. Exercise timing-only and visual fallbacks with capability fixtures. |
| Duration | Time each pulse and gap in milliseconds. Apply the selected pacing proportionally and keep rendering and playback on the same normalized timeline. Verify all four navigation cues at both paces. |
| Intensity | Offer supported strength settings with a comfortable default and bounded values. Apply amplitude or intensity on suitable hardware. Preserve the timing pattern on a fixed-strength motor. |
| Frequency | Treat actuator frequency in Hz separately from the rate of repeated pulses. On supported Android API 36+ hardware, use envelope capability and frequency-range detection before requesting a carrier frequency. Fall back to ordinary timing playback if an envelope is unsupported or invalid. In Core Haptics, expose perceptual sharpness as sharpness and use timing to carry the cue meaning. Show the frequency-control capability honestly in device settings. |
| Repetition | Use the one- versus two-pulse suffix for Soon versus Now. Keep the cue finite and cancel it on interruption. Restrict manual replay according to the study mode. Verify that constrained hardware preserves the pulse count. |
| User learning profile | Save pace and supported strength preferences. Use practice mix-ups to suggest a pace or another practice run, and let the user decide. Freeze the profile and applied playback mode during a scored block. |
| Environmental conditions | Offer a user-selected **In hand** or **In pocket** context. Use the pocket preset to lengthen timing or gaps and offer a bounded strength adjustment where available. Label the chosen context and save it with the scored block. Test the adaptation with deterministic fixtures and record any real in-hand and pocket observations separately. |
| Urgency | Use **Soon** or **Now** as the urgency field in the navigation cue. Preserve it through import, export, personalization, fallback, and pairing. Include independent urgency scoring in the recognition results. |

Use a small set of clear controls for these adaptations. Keep advanced actuator details in the device settings and record the requested and applied parameters when debugging. Model frequency capabilities in tests even when the available phone can only play timing-based waveforms. [Android envelope and frequency support](https://developer.android.com/reference/android/os/VibrationEffect.WaveformEnvelopeBuilder) · [Apple Core Haptics sharpness](https://developer.apple.com/documentation/corehaptics/chhapticevent/parameterid/hapticsharpness)

## Native playback

Use one Flutter app, a pure Dart encoder and native adapters. Use Kotlin with Android VibrationEffect and Swift with Core Haptics. Detect the actual hardware, preserve cue timing on fixed-strength devices and allow immediate stop. Track interruption, capability changes and unsuccessful playback. Use deterministic, strictly validated local storage for profiles and completed exercises. Provide versioned local cue exchange. The mobile app must work offline.

## Recognition and Evidence

For each scored block, shuffle eight trials with two from each of the four navigation combinations. Each trial has one presentation followed by separate direction and timing responses. Keep the trial order, profile version, device mode, actual answer, and completion status. Use an injectable random source for tests. Preserve one answer per trial even if the user taps twice. Handle interrupted or failed presentations as unscored. Allow a replacement of that same combination or finish the block as incomplete if the user stops or interruptions continue. Keep actual hardware-result history distinct from visual practice history.

Report full-cue accuracy only when both fields match. Report each field separately as counts. If you include response time, measure the time to answer from the software-estimated end of presentation and clearly label the measurement. Use the same brief training and test procedure for each consenting tester. Report the participant and trial counts, device, profile, and testing conditions for any pilot. For a baseline comparison, define the baseline first and counterbalance ordering between conditions. Treat a small pilot as evidence for design iteration and report the actual result even when recognition is low.

## Delivery

Prioritize the actual Android APK build, install and phone vibration checks. Build the iOS runner with full Xcode when available. Record toolchain, signing, packaging, install and physical checks individually. Run analyzer, domain and interaction tests, including interruption and large text. Test navigation from launch to practice, eight-cue blind test, history, settings, and persistence across restarts. Keep the four current navigation cues reliable before expanding the language. Keep source, the run instructions, screenshots and the current build status together. Use design/PHONE_PILOT.md for physical verification. Capture the final demo on a phone and report actual trial counts.
