// On-device check of the full HapticLang engine through the real native
// adapter (Android emulator/phone or iOS simulator/iPhone). It confirms
// software requests and replies only; felt output needs a person.
//
// Run: flutter test integration_test/lab_device_test.dart -d <device-id>

import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/main.dart' as app;
import 'package:hapticlang/src/app/playback_controller.dart'
    show PresentationOutcome;
import 'package:hapticlang/src/domain/device_capabilities.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart';
import 'package:hapticlang/src/lab/app/lab_controller.dart';
import 'package:hapticlang/src/lab/app/sequence_player.dart';
import 'package:hapticlang/src/lab/domain/grammar.dart';
import 'package:hapticlang/src/lab/domain/machine_decoder.dart';
import 'package:hapticlang/src/lab/domain/semantic.dart';
import 'package:hapticlang/src/lab/domain/sequence_adapter.dart';
import 'package:hapticlang/src/lab/domain/text_rhythm.dart';
import 'package:hapticlang/src/lab/domain/touch_profile.dart';
import 'package:hapticlang/src/lab/ui/lab_shell.dart';
import 'package:hapticlang/src/platform/haptic_output.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Largest profile in the walking environment: the longest messages.
const _largest = TouchProfile(
  durationScale: ProfileBounds.maxDurationScale,
  gapScale: ProfileBounds.maxGapScale,
  contrast: ProfileBounds.maxContrast,
  intensity: 1,
  floor: 0.8,
  environment: Environment.walking,
);

HapticSequence _longest() {
  HapticSequence? best;
  for (final d in MessageDomain.values) {
    for (final m in SemanticMessage.allIn(d)) {
      final s = encodeMessage(m, _largest);
      if (best == null || s.totalMs > best.totalMs) best = s;
    }
  }
  return best!;
}

HapticSequence _shortest() => encodeMessage(
  const NavigationMessage(
    direction: NavDirection.straight,
    distance: DistanceBand.far,
    urgency: UrgencyLevel.routine,
    confirmation: Confirmation.none,
  ),
  const TouchProfile(),
);

/// Fixture capabilities that force each renderer request; the native side
/// re-checks the real hardware and reports what it applied.
abstract final class _Force {
  static const timing = DeviceCapabilities(
    platform: HapticPlatform.android,
    hasActuator: true,
  );
  static const amplitude = DeviceCapabilities(
    platform: HapticPlatform.android,
    hasActuator: true,
    amplitudeControl: true,
  );
  static const envelope = DeviceCapabilities(
    platform: HapticPlatform.android,
    hasActuator: true,
    amplitudeControl: true,
    frequency: FrequencyRange(minHz: 60, maxHz: 300, resonantHz: 170),
    envelope: EnvelopeLimits(
      maxControlPoints: 256,
      minControlPointMs: 10,
      maxControlPointMs: 2000,
      maxDurationMs: 30000,
    ),
  );
  static const coreHaptics = DeviceCapabilities(
    platform: HapticPlatform.ios,
    hasActuator: true,
    amplitudeControl: true,
    sharpnessControl: true,
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('native sequence paths', () {
    final output = MethodChannelHapticOutput();
    var token = 1 << 25;

    testWidgets('longest message passes native validation for every '
        'renderer this platform offers', (tester) async {
      final caps = await output.capabilities();
      final seq = _longest();
      expect(decodeSequence(seq), isA<Decoded>());
      debugPrint(
        'LAB longest=${seq.totalMs}ms segments=${seq.segments.length} '
        'pulses=${seq.pulseCount}',
      );
      final forced = caps.platform == HapticPlatform.ios
          ? [_Force.coreHaptics]
          : [_Force.timing, _Force.amplitude, _Force.envelope];
      for (final f in forced) {
        final request = adaptSequence(seq, f);
        final reply = await output.playArgs(
          request.toChannelArgs(++token),
          request.renderer,
        );
        debugPrint(
          'LAB play requested=${request.renderer.name} '
          'reply=${_describe(reply)}',
        );
        // The native side answers from its own motor check (an emulator
        // has one, though the app routes it to on-screen playback).
        if (!caps.hasActuator) {
          expect(reply, isA<NativeUnsupported>());
        } else {
          expect(reply, isA<NativeRequested>());
        }
        await output.cancel(token: token);
      }
    });

    testWidgets('real capabilities adapt and play short and long messages', (
      tester,
    ) async {
      final caps = await output.capabilities();
      for (final seq in [_shortest(), _longest()]) {
        final request = adaptSequence(seq, caps);
        final report = request.report
            .map((r) => '${r.dimension.name}:${r.support.name}')
            .join(',');
        debugPrint(
          'LAB adapt ms=${seq.totalMs} renderer=${request.renderer.name} '
          'reason=${request.fallbackReason} report=$report',
        );
        if (!request.renderer.vibrates) {
          expect(caps.canVibrate, isFalse);
          continue;
        }
        final reply = await output.playArgs(
          request.toChannelArgs(++token),
          request.renderer,
        );
        expect(reply, isA<NativeRequested>());
        await output.cancel(token: token);
      }
    });

    testWidgets('a written-text part at the slowest profile passes native '
        'validation for every renderer', (tester) async {
      final caps = await output.capabilities();
      final rhythm = encodeText('Hi 👋 你好', _largest);
      expect(
        decodeTextParts([for (final p in rhythm.parts) p.sequence]),
        rhythm.text,
      );
      final seq = rhythm.parts
          .map((p) => p.sequence)
          .reduce((a, b) => a.totalMs >= b.totalMs ? a : b);
      debugPrint(
        'LAB text parts=${rhythm.parts.length} longest=${seq.totalMs}ms '
        'segments=${seq.segments.length}',
      );
      final forced = caps.platform == HapticPlatform.ios
          ? [_Force.coreHaptics]
          : [_Force.timing, _Force.amplitude, _Force.envelope];
      for (final f in forced) {
        final request = adaptSequence(seq, f);
        final reply = await output.playArgs(
          request.toChannelArgs(++token),
          request.renderer,
        );
        debugPrint(
          'LAB text requested=${request.renderer.name} '
          'reply=${_describe(reply)}',
        );
        expect(
          reply,
          caps.hasActuator ? isA<NativeRequested>() : isA<NativeUnsupported>(),
        );
        await output.cancel(token: token);
      }
    });

    testWidgets('native rejects a waveform beyond the shared limits', (
      tester,
    ) async {
      final caps = await output.capabilities();
      final timings = [0, for (var i = 0; i < 130; i++) 50];
      final reply = await output.playArgs({
        'token': ++token,
        'renderer': Renderer.androidTiming.name,
        'timings': timings,
        'amplitudes': [for (final _ in timings) 0],
        'intensity': 0.8,
      }, Renderer.androidTiming);
      debugPrint('LAB over-limit reply=${_describe(reply)}');
      expect(
        reply,
        caps.hasActuator ? isA<NativeFailed>() : isA<NativeUnsupported>(),
      );
    });

    testWidgets('sequence player: stop cancels natively and a late timer '
        'cannot complete the stopped message', (tester) async {
      final player = SequencePlayer(output);
      final caps = await output.capabilities();
      final request = adaptSequence(_longest(), caps);
      final outcome = player.present(request);
      await tester.pump(const Duration(milliseconds: 300));
      player.stop();
      expect(await outcome, PresentationOutcome.interrupted);
      expect(player.isBusy, isFalse);
      await tester.pump(Duration(milliseconds: request.totalMs + 200));
      expect(player.isBusy, isFalse);
      player.dispose();
      debugPrint('LAB player stop=ok renderer=${request.renderer.name}');
    });
  });

  // Runs last: the production entry point installs its own channel handler.
  testWidgets('production main() opens the HapticLang lab and stops a '
      'message when the app leaves the foreground', (tester) async {
    await app.main();
    await tester.pumpAndSettle();
    expect(find.byType(LabShell), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Communicate'), findsOneWidget);
    for (final s in LabSection.values) {
      expect(
        find.widgetWithText(NavigationDestination, s.navLabel),
        findsOneWidget,
      );
    }
    final lab = LabScope.of(tester.element(find.byType(LabShell)));
    final feel = lab.requestFor(lab.message).renderer.vibrates
        ? 'Feel message'
        : 'Preview on screen';
    await tester.ensureVisible(find.text(feel));
    await tester.tap(find.text(feel));
    await tester.pump(const Duration(milliseconds: 200));
    expect(lab.player.isBusy, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(lab.player.isBusy, isFalse);
    expect(lab.player.state, isA<SequenceStopped>());
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    debugPrint('LAB main() launch=ok feel="$feel" interrupted=ok');
  });
}

String _describe(NativeResult r) => switch (r) {
  NativeRequested(:final applied, :final detail) =>
    'requested applied=${applied.name} detail="$detail"',
  NativeUnsupported(:final reason) => 'unsupported "$reason"',
  NativeFailed(:final message) => 'failed "$message"',
};
