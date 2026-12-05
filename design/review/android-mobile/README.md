# Android phone layout review · 5 December 2026

The [walkthrough](visual-practice.mp4) and [Practice screenshot](practice.png) show the final release APK running on an Android 16 arm64 emulator. The large-text screenshot is from the preceding debug build. The default screenshot uses the Android system font. The second screenshot uses the emulator’s 200% font setting. System settings were restored after capture.

The emulator correctly offered Preview rhythm. We changed the direction and timing, played the preview, completed eight trials with the same scripted answers and checked that the results appeared under on-screen practice. The expected counts were 4 of 8 for direction, 4 of 8 for timing and 2 of 8 for both. After a force-stop and cold launch, the same block appeared in History and vibration-test history remained empty. This exercise checks interaction, scoring and persistence. It contains no participant or physical vibration data.
