import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/main.dart';
import 'package:hapticlang/src/app/local_store.dart';
import 'package:hapticlang/src/app/playback_controller.dart';
import 'package:hapticlang/src/app/profile_controller.dart';
import 'package:hapticlang/src/app/study_controller.dart';
import 'package:hapticlang/src/domain/device_capabilities.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart';
import 'package:hapticlang/src/platform/haptic_output.dart';

/// Capability fixtures: simulated hardware, not measurements.
abstract final class Hardware {
  /// Android 16 phone with amplitude, frequency profile and envelopes.
  static const capableAndroid = DeviceCapabilities(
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
    osVersion: 'Android 16 (API 36)',
  );

  /// Android with strength control but no frequency control.
  static const amplitudeAndroid = DeviceCapabilities(
    platform: HapticPlatform.android,
    hasActuator: true,
    amplitudeControl: true,
  );

  /// Basic Android motor: on/off timings only.
  static const limitedAndroid = DeviceCapabilities(
    platform: HapticPlatform.android,
    hasActuator: true,
  );

  /// Envelope support whose limits cannot hold the cue.
  static const tightEnvelopeAndroid = DeviceCapabilities(
    platform: HapticPlatform.android,
    hasActuator: true,
    amplitudeControl: true,
    frequency: FrequencyRange(minHz: 60, maxHz: 300),
    envelope: EnvelopeLimits(
      maxControlPoints: 4,
      minControlPointMs: 10,
      maxControlPointMs: 1000,
      maxDurationMs: 5000,
    ),
  );

  static const iphone = DeviceCapabilities(
    platform: HapticPlatform.ios,
    hasActuator: true,
    amplitudeControl: true,
    sharpnessControl: true,
  );

  static const iosSimulator = DeviceCapabilities(
    platform: HapticPlatform.ios,
    hasActuator: false,
    isSimulator: true,
  );

  /// No actuator at all.
  static const absent = DeviceCapabilities.none();
}

/// Records native calls; replies can be delayed to exercise races.
class FakeHapticOutput implements HapticOutput {
  FakeHapticOutput({this.caps = Hardware.limitedAndroid, this.reply});

  DeviceCapabilities caps;

  /// Overrides the play reply. Defaults to "requested" with the renderer.
  NativeResult Function(PlaybackRequest request)? reply;

  /// When set, play waits for this before replying.
  Completer<void>? gate;

  final List<(PlaybackRequest, int)> plays = [];
  final List<int?> cancels = [];

  final StreamController<NativeInterruption> _interruptions =
      StreamController.broadcast(sync: true);

  @override
  Stream<NativeInterruption> get interruptions => _interruptions.stream;

  /// Simulates the native side reporting a system stop (e.g. iOS engine
  /// stopped or reset) for [token].
  void interruptNatively(int token, [String reason = 'Engine stopped.']) =>
      _interruptions.add(NativeInterruption(token: token, reason: reason));

  /// Token of the most recent play request.
  int get lastToken => plays.last.$2;

  @override
  Future<DeviceCapabilities> capabilities() async => caps;

  @override
  Future<NativeResult> play(PlaybackRequest request, int token) async {
    plays.add((request, token));
    final g = gate;
    if (g != null) await g.future;
    return reply?.call(request) ??
        NativeRequested(applied: request.renderer, detail: 'fake');
  }

  /// Raw sequence plays: (args, requested renderer).
  final List<(Map<String, Object?>, Renderer)> rawPlays = [];

  @override
  Future<NativeResult> playArgs(
    Map<String, Object?> args,
    Renderer requested,
  ) async {
    rawPlays.add((args, requested));
    final g = gate;
    if (g != null) await g.future;
    return NativeRequested(applied: requested, detail: 'fake');
  }

  @override
  Future<void> cancel({int? token}) async => cancels.add(token);
}

typedef TestApp = ({
  PlaybackController playback,
  ProfileController profile,
  StudyController study,
  FakeHapticOutput output,
  MemoryStore store,
});

/// Builds controllers on [store] and pumps the app at phone size.
Future<TestApp> pumpApp(
  WidgetTester tester, {
  DeviceCapabilities caps = Hardware.limitedAndroid,
  MemoryStore? store,
  Size size = const Size(390, 844),
  double textScale = 1,
  int seed = 7,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final s = store ?? MemoryStore();
  final output = FakeHapticOutput(caps: caps);
  final playback = PlaybackController(output);
  final profile = ProfileController(s);
  final study = StudyController(
    s,
    random: Random(seed),
    clock: () => DateTime.utc(2026, 12, 5, 9),
  );
  await playback.refreshCapabilities();
  await profile.load();
  await study.load();
  addTearDown(playback.dispose);

  await tester.pumpWidget(
    HapticLangApp(playback: playback, profile: profile, study: study),
  );
  await tester.pump();
  return (
    playback: playback,
    profile: profile,
    study: study,
    output: output,
    store: s,
  );
}
