# HapticLang

HapticLang teaches four navigation messages through touch. Short then long means left. Long then short means right. After a pause, one tap means soon and two mean now. A versioned JSON cue describes the message. The app adapts its playback to the phone, the user’s preferred spacing and where they carry it.

## Try it on a phone

**Android.** The [test APK](releases/android/HapticLang.apk) supports Android 7.0 and later. Transfer it to your phone, open it and follow the Android installer. For a USB-connected development phone with debugging enabled, run the following from the project folder.

```sh
adb install -r releases/android/HapticLang.apk
```

This sideloadable build uses a development signing key. The checksum is in [SHA256SUMS](releases/android/SHA256SUMS).

**iPhone.** The [compiled iPhone app](releases/ios/HapticLang-unsigned-iphone.zip) is unsigned. To install it, open [Runner.xcworkspace](app/ios/Runner.xcworkspace) in Xcode, select the Runner target and choose your Apple development team under Signing & Capabilities. Select your connected iPhone and run. Xcode may ask you to enable Developer Mode or use a bundle identifier available to your team.

[Watch the Android practice walkthrough](design/review/android-mobile/visual-practice.mp4). The emulator displays each rhythm on screen. A supported phone offers **Feel cue**.

## First session

1. In Settings, play the sample and choose a comfortable spacing. Set the phone placement to match how you’ll carry it.
2. In Practice, press **Feel cue**. Change only the direction and feel how the first two pulses reverse. Then change the timing and compare the ending.
3. Open Test and answer both questions for each of the eight cues. History shows how often you recognized each field and both together. On devices that offer **Preview rhythm**, the exercise is saved as on-screen practice.
4. Open Device details to see the supported controls and the playback mode used. The Practice menu copies or imports a cue. History can copy your results as CSV. Profiles and results are stored on the phone.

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

The [build record](BUILD_STATUS.md) tracks outcomes and open hardware checks. The [phone pilot guide](design/PHONE_PILOT.md) gives the procedure for testing comfort, interruptions and recognition. [Claude Code setup](CLAUDE_CODE_SETUP.md) records the project-specific assistant configuration.
