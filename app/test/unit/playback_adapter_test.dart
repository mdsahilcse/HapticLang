import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/domain/cue.dart';
import 'package:hapticlang/src/domain/device_capabilities.dart';
import 'package:hapticlang/src/domain/pace_profile.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart';
import 'package:hapticlang/src/domain/timing_plan.dart';

import '../support/fakes.dart';

PlaybackRequest _adapt(
  DeviceCapabilities caps, {
  UserProfile profile = const UserProfile(),
  Cue cue = const Cue(direction: Direction.left, urgency: Urgency.now),
}) => adaptPlayback(
  encodeCue(cue, TimingSpec.forProfile(profile)),
  profile,
  caps,
);

void main() {
  group('hardware-aware renderer choice', () {
    test('absent actuator falls back to on-screen rhythm', () {
      final r = _adapt(Hardware.absent);
      expect(r.renderer, Renderer.visual);
      expect(r.renderer.vibrates, isFalse);
      expect(r.fallbackReason, isNotNull);
    });

    test('simulator is treated as no motor', () {
      final r = _adapt(Hardware.iosSimulator);
      expect(r.renderer, Renderer.visual);
      expect(r.fallbackReason, contains('Simulator'));
    });

    test('fixed-strength Android plays timings only', () {
      final r = _adapt(Hardware.limitedAndroid);
      expect(r.renderer, Renderer.androidTiming);
      expect(r.amplitude, isNull);
      expect(r.carrierHz, isNull);
      expect(r.fallbackReason, contains('Frequency control'));
    });

    test('strength-capable Android uses default amplitude unless set', () {
      expect(
        _adapt(Hardware.amplitudeAndroid).amplitude,
        androidDefaultAmplitude,
      );
      final strong = _adapt(
        Hardware.amplitudeAndroid,
        profile: const UserProfile(strength: Strength.strong),
      );
      expect(strong.renderer, Renderer.androidAmplitude);
      expect(strong.amplitude, 255);
    });

    test('Android 16 hardware uses an envelope at the resonant frequency', () {
      final r = _adapt(Hardware.capableAndroid);
      expect(r.renderer, Renderer.androidEnvelope);
      expect(r.carrierHz, 170);
      expect(r.requested.carrierHz, 170);
      final points = r.envelope!;
      // Envelope duration equals the plan: timing survives adaptation.
      expect(
        points.fold<int>(0, (s, p) => s + p.durationMs),
        r.plan.totalMs,
      );
      expect(points.every((p) => p.frequencyHz == 170), isTrue);
    });

    test('envelope limits too small fall back with a reason', () {
      final r = _adapt(Hardware.tightEnvelopeAndroid);
      expect(r.renderer, Renderer.androidAmplitude);
      expect(r.fallbackReason, contains('envelope steps'));
    });

    test('iPhone uses intensity and perceptual sharpness, not Hz', () {
      final hand = _adapt(Hardware.iphone);
      expect(hand.renderer, Renderer.coreHaptics);
      expect(hand.intensity, iosDefaultIntensity);
      expect(hand.sharpness, iosSharpnessInHand);
      expect(hand.carrierHz, isNull);
      final pocket = _adapt(
        Hardware.iphone,
        profile: const UserProfile(
          context: CarryContext.inPocket,
          strength: Strength.gentle,
        ),
      );
      expect(pocket.sharpness, iosSharpnessInPocket);
      expect(pocket.intensity, Strength.medium.level);
    });
  });

  test('in-pocket raises strength one step where strength exists', () {
    final r = _adapt(
      Hardware.amplitudeAndroid,
      profile: const UserProfile(
        context: CarryContext.inPocket,
        strength: Strength.gentle,
      ),
    );
    expect(r.requested.strength, Strength.medium);
    expect(r.amplitude, (Strength.medium.level! * 255).round());
  });

  test('every renderer preserves the pulse count and total duration', () {
    final fixtures = [
      Hardware.absent,
      Hardware.limitedAndroid,
      Hardware.amplitudeAndroid,
      Hardware.capableAndroid,
      Hardware.tightEnvelopeAndroid,
      Hardware.iphone,
    ];
    for (final cue in Cue.all) {
      final baseline = encodeCue(cue, TimingSpec.forProfile(const UserProfile()));
      for (final caps in fixtures) {
        final r = _adapt(caps, cue: cue);
        expect(r.plan.pulseCount, baseline.pulseCount);
        expect(r.plan.totalMs, baseline.totalMs);
        final args = r.toChannelArgs(9);
        expect(args['token'], 9);
        expect(
          (args['timings']! as List).length,
          (args['amplitudes']! as List).length,
        );
      }
    }
  });

  test('channel args carry renderer, amplitude and envelope', () {
    final args = _adapt(Hardware.capableAndroid).toChannelArgs(3);
    expect(args['renderer'], 'androidEnvelope');
    expect(args['carrierHz'], 170);
    expect(args['envelope'], isA<List<Object?>>());
    final timing = _adapt(Hardware.limitedAndroid).toChannelArgs(4);
    expect(timing['amplitudes'], [0, 255, 0, 255, 0, 255, 0, 255]);
  });
}
