import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/domain/cue.dart';
import 'package:hapticlang/src/domain/device_capabilities.dart';
import 'package:hapticlang/src/domain/pace_profile.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart';
import 'package:hapticlang/src/domain/timing_plan.dart';
import 'package:hapticlang/src/platform/haptic_output.dart';
import 'package:hapticlang/src/platform/storage_location.dart';

/// Capability maps shaped like the Kotlin and Swift adapters' replies.
const _android16 = <String, Object?>{
  'platform': 'android',
  'hasVibrator': true,
  'amplitudeControl': true,
  'sharpnessControl': false,
  'isSimulator': false,
  'osVersion': 'Android 16 (API 36)',
  'resonantFrequencyHz': 170.0,
  'minFrequencyHz': 60.0,
  'maxFrequencyHz': 300.0,
  'envelopeMaxControlPoints': 32,
  'envelopeMinControlPointMs': 10,
  'envelopeMaxControlPointMs': 1000,
  'envelopeMaxDurationMs': 5000,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.hapticlang/haptics');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('capability report parsing', () {
    test('Android 16 with frequency profile and envelope limits', () {
      final caps = DeviceCapabilities.fromNative(_android16);
      expect(caps.frequencyControl, isTrue);
      expect(caps.frequency!.resonantHz, 170);
      expect(caps.envelope!.maxControlPoints, 32);
    });

    test('missing or malformed fields never claim extra capability', () {
      final noEnvelope = DeviceCapabilities.fromNative({
        ..._android16,
        'envelopeMaxControlPoints': '32',
      });
      expect(noEnvelope.frequencyControl, isFalse);
      final inverted = DeviceCapabilities.fromNative({
        ..._android16,
        'minFrequencyHz': 300.0,
        'maxFrequencyHz': 60.0,
      });
      expect(inverted.frequency, isNull);
      final nan = DeviceCapabilities.fromNative({
        ..._android16,
        'resonantFrequencyHz': double.nan,
      });
      expect(nan.frequency!.resonantHz, isNull);
      expect(DeviceCapabilities.fromNative(null).canVibrate, isFalse);
      expect(
        DeviceCapabilities.fromNative({'platform': 'ios', 'hasVibrator': 1})
            .canVibrate,
        isFalse,
      );
    });

    test('an iOS simulator cannot vibrate even if it reports a motor', () {
      final caps = DeviceCapabilities.fromNative({
        'platform': 'ios',
        'hasVibrator': true,
        'isSimulator': true,
      });
      expect(caps.canVibrate, isFalse);
    });
  });

  group('play replies', () {
    test('applied renderer is taken from the reply', () {
      final r = parseNativeResult({
        'status': 'requested',
        'applied': 'androidTiming',
        'detail': 'No strength control.',
      }, Renderer.androidAmplitude);
      expect(r, isA<NativeRequested>());
      expect((r as NativeRequested).applied, Renderer.androidTiming);
    });

    test('unknown status is a failure; unsupported keeps its reason', () {
      expect(
        parseNativeResult({'status': 'weird'}, Renderer.coreHaptics),
        isA<NativeFailed>(),
      );
      final u = parseNativeResult({
        'status': 'unsupported',
        'detail': 'Simulator has no Taptic Engine.',
      }, Renderer.coreHaptics);
      expect((u as NativeUnsupported).reason, contains('Simulator'));
    });
  });

  test(
    'method channel sends token, renderer and validated arguments',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'capabilities' => _android16,
          'play' => {'status': 'requested', 'applied': 'androidEnvelope'},
          'storageDirectory' => '/data/user/0/dev.hapticlang/files',
          _ => null,
        };
      });
      final output = MethodChannelHapticOutput();
      final caps = await output.capabilities();
      const profile = UserProfile();
      final req = adaptPlayback(
        encodeCue(
          const Cue(direction: Direction.left, urgency: Urgency.now),
          TimingSpec.forProfile(profile),
        ),
        profile,
        caps,
      );
      final result = await output.play(req, 5);
      await output.cancel(token: 5);
      final dir = await appDataDirectory();

      expect(result, isA<NativeRequested>());
      final play = calls[1].arguments as Map<Object?, Object?>;
      expect(play['token'], 5);
      expect(play['renderer'], 'androidEnvelope');
      expect(play['carrierHz'], 170.0);
      expect(calls[2].arguments, {'token': 5});
      expect(dir!.path, endsWith('/files/hapticlang'));
    },
  );

  test('native playbackInterrupted calls reach Dart as token events', () async {
    final output = MethodChannelHapticOutput();
    final events = <NativeInterruption>[];
    final sub = output.interruptions.listen(events.add);
    const codec = StandardMethodCodec();
    Future<void> send(MethodCall call) => messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(call),
      (_) {},
    );

    await send(
      const MethodCall('playbackInterrupted', {
        'token': 7,
        'reason': 'The haptic engine was reset.',
      }),
    );
    // Malformed reports are dropped rather than guessed at.
    await send(const MethodCall('playbackInterrupted', {'token': '7'}));
    await send(const MethodCall('playbackInterrupted'));
    await send(const MethodCall('playbackInterrupted', {'token': 8}));
    await sub.cancel();

    expect(events.map((e) => e.token), [7, 8]);
    expect(events.first.reason, 'The haptic engine was reset.');
    expect(events.last.reason, isNotEmpty);
  });

  test('no native host: no capability, unsupported play, no storage', () async {
    final output = MethodChannelHapticOutput();
    expect((await output.capabilities()).canVibrate, isFalse);
    final req = adaptPlayback(
      encodeCue(
        const Cue(direction: Direction.right, urgency: Urgency.soon),
        TimingSpec.forProfile(const UserProfile()),
      ),
      const UserProfile(),
      Hardware.limited,
    );
    expect(await output.play(req, 1), isA<NativeUnsupported>());
    await output.cancel();
    expect(await appDataDirectory(), isNull);
  });

  test('platform errors become failures, not crashes', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'invalid_waveform', message: 'Too long.');
    });
    final output = MethodChannelHapticOutput();
    expect((await output.capabilities()).canVibrate, isFalse);
    final req = adaptPlayback(
      encodeCue(
        const Cue(direction: Direction.right, urgency: Urgency.soon),
        TimingSpec.forProfile(const UserProfile()),
      ),
      const UserProfile(),
      Hardware.limited,
    );
    final r = await output.play(req, 2);
    expect((r as NativeFailed).message, 'Too long.');
  });
}

abstract final class Hardware {
  static const limited = DeviceCapabilities(
    platform: HapticPlatform.android,
    hasActuator: true,
  );
}
