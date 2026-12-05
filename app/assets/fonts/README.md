# Roobert font files

HapticLang's UI typeface is **Roobert** by Displaay Type Foundry
(https://displaay.net/typeface/roobert). It is a commercial font: the free
download from Displaay is a trial for testing and personal use. Shipping it
inside a public app or a public source repository needs the appropriate
Displaay licence (app / embedding).

To enable it:

1. Copy these files here (names must match pubspec.yaml, or edit it):
   - `Roobert-Regular.otf`
   - `Roobert-Medium.otf`
   - `Roobert-SemiBold.otf`
   - `Roobert-Bold.otf`
2. In `app/pubspec.yaml`, uncomment the `fonts:` block under `flutter:`.
3. Run `flutter pub get` and rebuild.

The theme already requests the `Roobert` family (`lib/src/ui/theme/tokens.dart`).
Without the files, Flutter falls back to the platform font, so builds keep
working. Keep the font files out of a public repository unless your licence
allows it (they are listed in `.gitignore`).
