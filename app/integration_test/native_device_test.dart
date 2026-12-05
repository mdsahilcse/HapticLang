// On-device check of the real native adapter (Android device or emulator,
// or an iPhone). Exercises the method channel, not a fake. It confirms
// software requests and replies only; felt output needs a person.
//
// Run: flutter test integration_test -d <device-id>

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/main.dart';
import 'package:hapticlang/src/app/local_store.dart';
import 'package:hapticlang/src/app/playback_controller.dart';
import 'package:hapticlang/src/app/profile_controller.dart';
import 'package:hapticlang/src/app/study_controller.dart';
import 'package:hapticlang/src/domain/cue.dart';
import 'package:hapticlang/src/domain/device_capabilities.dart';
import 'package:hapticlang/src/domain/pace_profile.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart';
import 'package:hapticlang/src/domain/timing_plan.dart';
import 'package:hapticlang/src/platform/haptic_output.dart';
import 'package:hapticlang/src/platform/storage_location.dart';
import 'package:integration_test/integration_test.dart';

const _cue = Cue(direction: Direction.left, urgency: Urgency.now);

PlaybackRequest _requestFor(DeviceCapabilities caps) => adaptPlayback(
  encodeCue(_cue, TimingSpec.forProfile(const UserProfile())),
  const UserProfile(),
  caps,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final output = MethodChannelHapticOutput();

  testWidgets('native capability report is well formed', (tester) async {
    final caps = await output.capabilities();
    debugPrint(
      'CAPS platform=${caps.platform.name} motor=${caps.hasActuator} '
      'simulator=${caps.isSimulator} amplitude=${caps.amplitudeControl} '
      'frequency=${caps.frequency?.minHz}-${caps.frequency?.maxHz} '
      'resonant=${caps.frequency?.resonantHz} '
      'envelopePoints=${caps.envelope?.maxControlPoints} '
      'sharpness=${caps.sharpnessControl} os="${caps.osVersion}"',
    );
    expect(caps.platform, isNot(HapticPlatform.none));
    expect(caps.osVersion, isNotEmpty);
    final adapted = _requestFor(caps);
    debugPrint(
      'ADAPT renderer=${adapted.renderer.name} '
      'reason=${adapted.fallbackReason}',
    );
  });

  testWidgets('private storage persists profile', (tester) async {
    final base = await appDataDirectory();
    expect(base, isNotNull);
    final dir = Directory('${base!.path}/integration_check');
    final store = FileStore(dir);
    const profile = UserProfile(pace: Pace.spaced, sampleConfirmed: true);
    await store.saveProfile(profile);
    expect((await FileStore(dir).loadProfile()).value, profile);
    await dir.delete(recursive: true);
    debugPrint('STORAGE ${base.path}');
  });

  testWidgets('play, token-scoped cancel and fallback replies', (tester) async {
    final caps = await output.capabilities();
    if (!caps.hasActuator) {
      final r = await output.play(_requestFor(_Fixture.timingOnly), 1);
      debugPrint('PLAY no-motor reply=$r');
      expect(r, isA<NativeUnsupported>());
      return;
    }

    final timing = await output.play(_requestFor(_Fixture.timingOnly), 11);
    expect(timing, isA<NativeRequested>());
    debugPrint('PLAY timing applied=${(timing as NativeRequested).applied}');

    // A stale cancel is ignored natively; then the current one stops it.
    await output.cancel(token: 10);
    await output.cancel(token: 11);

    // Envelope request: plays as an envelope only if the hardware truly
    // supports it; otherwise the native side reports its fallback.
    final envelope = await output.play(_requestFor(_Fixture.envelope), 12);
    expect(envelope, isA<NativeRequested>());
    final e = envelope as NativeRequested;
    debugPrint('PLAY envelope applied=${e.applied.name} detail="${e.detail}"');
    if (!caps.frequencyControl) {
      expect(e.applied, isNot(Renderer.androidEnvelope));
    }
    await output.cancel();
  });

  testWidgets('app opens on Practice and stops on leaving the foreground', (
    tester,
  ) async {
    final playback = PlaybackController(output);
    final store = MemoryStore();
    final profile = ProfileController(store);
    final study = StudyController(store);
    await playback.refreshCapabilities();
    await tester.pumpWidget(
      HapticLangApp(playback: playback, profile: profile, study: study),
    );
    await tester.pumpAndSettle();
    expect(find.text('Turn left now'), findsWidgets);

    final label = playback.capabilities.canVibrate
        ? 'Feel cue'
        : 'Preview rhythm';
    await tester.tap(find.text(label));
    await tester.pump();
    expect(playback.isBusy, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(playback.state, isA<PlaybackInterrupted>());
    expect(find.text('Playback stopped. Try this cue again.'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    debugPrint('UI label=$label interrupted=ok');
  });
}

abstract final class _Fixture {
  static const timingOnly = DeviceCapabilities(
    platform: HapticPlatform.android,
    hasActuator: true,
  );

  /// Claims envelope support so the native side must validate and decide.
  static const envelope = DeviceCapabilities(
    platform: HapticPlatform.android,
    hasActuator: true,
    amplitudeControl: true,
    frequency: FrequencyRange(minHz: 60, maxHz: 300, resonantHz: 170),
    envelope: EnvelopeLimits(
      maxControlPoints: 32,
      minControlPointMs: 10,
      maxControlPointMs: 1000,
      maxDurationMs: 5000,
    ),
  );
}
