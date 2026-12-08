# HapticLang

HapticLang turns typed text, navigation instructions and notifications into vibrations. Compose a message, adjust how it feels, then try to read all four fields by touch. The app works offline on Android and iOS.

[Full tutorial (video + text)](design/demo/README.md) · [3-minute demo](design/demo/HapticLang-demo.mp4) · [Text rhythm screenshot](design/demo/write.png)

## Write a rhythm

Open **Compose** and choose **Write**. Type a capital **A** and play it. The bar shows eight pulses for its UTF-8 byte, `01000001`. The second and eighth pulses are long. Change the letter to **B** and watch the long pulse move from the last position to the seventh.

You can type other scripts and emoji. One character can take several bytes. A draft holds up to 160 UTF-8 bytes, with at most four bytes in each playable part. Pulse length and spacing follow your touch profile. This mode spells the text literally. For a shorter rhythm that communicates the meaning of a turn or notification, use **Fields**.

## Try a structured message

On the **Compose** tab, choose **Fields** and open the JSON editor and paste this example.

```json
{"version":2,"domain":"navigation","direction":"left","distance_m":150,"urgency":"important","confirmation":"ask"}
```

The first short and long pulses mean left. Two ticks place the turn in the 50–200 m band. A hold asks for confirmation. The entire message repeats because the instruction is important. Change just the direction and compare the first group.

Switch to **Notification** to encode a category and count band with the same urgency and confirmation rules. The confirmation field describes a reply state or request. The app runs these examples locally.

Each domain supports 144 combinations. The software decoder receives the domain and timing profile and reconstructs the four fields from pulse durations and gaps. Enter distance in whole metres. An exact distance or count maps to a band. The same rhythm can have different meanings across domains.

## Try it on a phone

**Android.** The [test APK](releases/android/HapticLang.apk) supports Android 7.0 and later. Transfer it to your phone, open it and follow the Android installer. For a USB-connected development phone with debugging enabled, run the following from the project folder.

```sh
adb install -r releases/android/HapticLang.apk
```

This sideloadable build uses a development signing key. The checksum is in [SHA256SUMS](releases/android/SHA256SUMS).

**iPhone.** The [unsigned iPhone build](releases/ios/HapticLang-unsigned-iphone.zip) contains HapticLang 1.1.0 (build 2) for iOS 15 or later. It requires Apple signing before installation. The source was rebuilt on 8 December 2026 with Xcode 27.2. The arm64 archive passed its integrity check, and the same source opened on the iPhone 17 simulator. [Archive checksum](releases/ios/SHA256SUMS)

**iPhone IPA.** [HapticLang-1.1.0-unsigned.ipa](releases/ios/HapticLang-1.1.0-unsigned.ipa) packages the same release build as a standard IPA (`Payload/Runner.app`, arm64). Apple only runs signed apps, so sign it while installing: a sideloading tool such as Sideloadly or AltStore signs the IPA with your Apple Account and installs it on a connected iPhone. With a free Apple Account the install lasts 7 days; the iPhone needs Developer Mode turned on (Settings → Privacy & Security). For testers without a Mac, distribute through TestFlight, which needs an Apple Developer Program membership.

For personal testing, add your Apple Account in Xcode settings and connect and unlock your iPhone. Open [Runner.xcworkspace](app/ios/Runner.xcworkspace), select the Runner target, enable automatic signing and choose your team under **Signing & Capabilities**. Select your iPhone in Xcode and run. Follow any prompts to trust the Mac or enable Developer Mode.

## Personalize and measure

1. Open **Device** from the vibration icon. See which controls the phone supports. Android can request carrier frequency on compatible envelope hardware. On supported iPhones, texture uses Core Haptics sharpness. A fixed-strength motor uses rhythm.
2. Use **Calibrate** to find comfortable settings and practice distinguishing durations and tick counts. Select the environment you want to test.
3. In **Studio**, compare the edited and saved patterns before saving. Change one setting at a time. If the phone lacks a control, check Device for the fallback.
4. In **Decode**, choose a domain. Identify all four fields after playback. **Insights** shows field scores, whole-message accuracy, mix-ups and suggestions.
5. Use **Copy CSV** in Insights and paste the export into the [offline score sheet](design/score.html). Track phone model and participant count separately. For touch recognition, use real vibration sessions.

The earlier two-field exercise is under **More → Four-cue trainer**. Its results use a different scoring system.

## Build from source

The verified toolchain uses Flutter 3.50.1, Dart 3.14.0, JDK 21 and Android SDK 36, with Xcode 27.2 on the Mac. Make Flutter available on your PATH and configure the appropriate platform tools. Run the following from the project root.

```sh
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter build ios --release --no-codesign
```

Run the native integration checks on a selected device with `flutter test integration_test -d <device-id>`. Get the device ID with `flutter devices`. The unsigned iOS compilation checks the device target. Installing on an iPhone requires signing for that phone.

The [phone pilot guide](design/PHONE_PILOT.md) gives the procedure for testing comfort, interruptions and recognition.
