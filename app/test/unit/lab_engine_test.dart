import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/domain/device_capabilities.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart' show Renderer;
import 'package:hapticlang/src/lab/domain/decode_session.dart';
import 'package:hapticlang/src/lab/domain/grammar.dart';
import 'package:hapticlang/src/lab/domain/machine_decoder.dart';
import 'package:hapticlang/src/lab/domain/semantic.dart';
import 'package:hapticlang/src/lab/domain/sequence_adapter.dart';
import 'package:hapticlang/src/lab/domain/touch_profile.dart';

import '../support/fakes.dart';

const _profiles = <String, TouchProfile>{
  'default': TouchProfile(),
  'smallest': TouchProfile(
    durationScale: ProfileBounds.minDurationScale,
    gapScale: ProfileBounds.minGapScale,
    contrast: ProfileBounds.minContrast,
  ),
  'largest': TouchProfile(
    durationScale: ProfileBounds.maxDurationScale,
    gapScale: ProfileBounds.maxGapScale,
    contrast: ProfileBounds.maxContrast,
    intensity: 1,
    floor: 0.8,
  ),
};

void main() {
  group('semantic messages', () {
    test('each domain has 144 distinct messages', () {
      for (final d in MessageDomain.values) {
        final all = SemanticMessage.allIn(d);
        expect(all, hasLength(4 * 3 * 3 * 4));
        expect(all.toSet(), hasLength(all.length));
      }
    });

    test('JSON round-trips for every message', () {
      for (final d in MessageDomain.values) {
        for (final m in SemanticMessage.allIn(d)) {
          expect(parseMessage(m.encode()), m);
        }
      }
    });

    test('distance in metres maps to bands', () {
      final m = parseMessage(
        '{"domain":"navigation","direction":"left","distance_m":150,'
        '"urgency":"important","confirmation":"ask"}',
      );
      expect(m, isA<NavigationMessage>());
      final nav = m as NavigationMessage;
      expect(nav.distance, DistanceBand.mid);
      expect(nav.metres, 150);
      expect(DistanceBand.fromMetres(201), DistanceBand.far);
      expect(DistanceBand.fromMetres(200), DistanceBand.mid);
      expect(DistanceBand.fromMetres(49), DistanceBand.near);
      expect(m.meaning, contains('150 m'));
    });

    test('defaults urgency to routine and confirmation to none', () {
      final m = parseMessage(
        '{"domain":"notification","category":"call","count_n":1}',
      );
      expect(m.urgency, UrgencyLevel.routine);
      expect(m.confirmation, Confirmation.none);
      expect(m.magnitude, CountBand.one);
    });

    test('rejects malformed input with a readable reason', () {
      const bad = [
        'not json',
        '[]',
        '{"domain":"weather"}',
        '{"domain":"navigation","direction":"up","distance":"far"}',
        '{"domain":"navigation","direction":"left"}',
        '{"domain":"navigation","direction":"left","distance":"far",'
            '"distance_m":10}',
        '{"domain":"navigation","direction":"left","distance_m":-3}',
        '{"domain":"navigation","direction":"left","distance":"far",'
            '"extra":1}',
        '{"domain":"notification","category":"call","count_n":0}',
        '{"version":3,"domain":"notification","category":"call",'
            '"count":"one"}',
      ];
      for (final b in bad) {
        expect(
          () => parseMessage(b),
          throwsA(isA<MessageFormatException>()),
          reason: b,
        );
      }
      expect(
        () => parseMessage('x' * (maxMessageBytes + 1)),
        throwsA(isA<MessageFormatException>()),
      );
    });
  });

  group('grammar', () {
    test('every message decodes back from its durations, given the matching '
        'timing profile and domain, for every environment and extreme '
        'profile', () {
      var checked = 0;
      for (final d in MessageDomain.values) {
        for (final env in Environment.values) {
          for (final entry in _profiles.entries) {
            final p = entry.value.copyWith(environment: env);
            for (final m in SemanticMessage.allIn(d)) {
              final seq = encodeMessage(m, p);
              final decoded = decodeSequence(seq);
              expect(
                decoded,
                isA<Decoded>(),
                reason:
                    '$m ${entry.key} ${env.name}: '
                    '${decoded is Undecodable ? decoded.reason : ''}',
              );
              expect((decoded as Decoded).message, m);
              checked++;
            }
          }
        }
      }
      expect(checked, 2 * 144 * 4 * 3);
    });

    test('distinct messages never share a timing pattern', () {
      for (final d in MessageDomain.values) {
        final seen = <String, SemanticMessage>{};
        for (final m in SemanticMessage.allIn(d)) {
          final key = encodeMessage(
            m,
            const TouchProfile(),
          ).toWaveformTimings().join(',');
          expect(seen[key], isNull, reason: '$m vs ${seen[key]}');
          seen[key] = m;
        }
      }
    });

    test('urgency sets repetition and the attention signal', () {
      SemanticMessage nav(UrgencyLevel u) => NavigationMessage(
        direction: NavDirection.left,
        distance: DistanceBand.mid,
        urgency: u,
        confirmation: Confirmation.none,
      );
      int reps(HapticSequence s) =>
          s.segments.where((x) => x.repetition == 1 && x.on).isEmpty ? 1 : 2;
      final routine = encodeMessage(
        nav(UrgencyLevel.routine),
        const TouchProfile(),
      );
      final important = encodeMessage(
        nav(UrgencyLevel.important),
        const TouchProfile(),
      );
      final critical = encodeMessage(
        nav(UrgencyLevel.critical),
        const TouchProfile(),
      );
      expect(reps(routine), 1);
      expect(reps(important), 2);
      expect(reps(critical), 2);
      expect(
        critical.segments.where((s) => s.role == GroupRole.attention && s.on),
        hasLength(3),
      );
      expect(
        important.segments.any((s) => s.role == GroupRole.attention),
        isFalse,
      );
      double maxStrength(HapticSequence s) =>
          s.pulses.map((p) => p.strength).reduce(max);
      expect(maxStrength(critical), greaterThan(maxStrength(routine)));
    });

    test('pocket and walking lengthen gaps and raise strength', () {
      const m = NavigationMessage(
        direction: NavDirection.right,
        distance: DistanceBand.near,
        urgency: UrgencyLevel.routine,
        confirmation: Confirmation.ok,
      );
      final hand = encodeMessage(m, const TouchProfile());
      final walk = encodeMessage(
        m,
        const TouchProfile(environment: Environment.walking),
      );
      expect(walk.timing.gapGroupMs, greaterThan(hand.timing.gapGroupMs));
      expect(walk.timing.longMs, greaterThan(hand.timing.longMs));
      expect(walk.totalMs, greaterThan(hand.totalMs));
      expect(
        walk.pulses.first.strength,
        greaterThan(hand.pulses.first.strength),
      );
    });

    test('closer distance is stronger and has more ticks', () {
      List<HapticSegment> ticks(DistanceBand b) => encodeMessage(
        NavigationMessage(
          direction: NavDirection.left,
          distance: b,
          urgency: UrgencyLevel.routine,
          confirmation: Confirmation.none,
        ),
        const TouchProfile(),
      ).pulses.where((p) => p.role == GroupRole.magnitude).toList();
      expect(ticks(DistanceBand.far), hasLength(1));
      expect(ticks(DistanceBand.mid), hasLength(2));
      expect(ticks(DistanceBand.near), hasLength(3));
      expect(
        ticks(DistanceBand.near).first.strength,
        greaterThan(ticks(DistanceBand.far).first.strength),
      );
    });

    test('strength respects the personal floor and ceiling', () {
      const p = TouchProfile(floor: 0.4, intensity: 0.6);
      final seq = encodeMessage(
        SemanticMessage.example(MessageDomain.navigation),
        p,
      );
      for (final s in seq.pulses) {
        expect(s.strength, inInclusiveRange(0.4, 0.6));
      }
    });
  });

  group('device adaptation', () {
    final seq = encodeMessage(
      SemanticMessage.example(MessageDomain.navigation),
      const TouchProfile(),
    );

    test('no motor → on-screen, every dimension approximated', () {
      final r = adaptSequence(seq, Hardware.absent);
      expect(r.renderer, Renderer.visual);
      expect(r.report.every((d) => d.support == Support.approximated), isTrue);
    });

    test('fixed-strength Android keeps rhythm, reports no intensity', () {
      final r = adaptSequence(seq, Hardware.limitedAndroid);
      expect(r.renderer, Renderer.androidTiming);
      expect(r.amplitudes, isNull);
      final intensity = r.report.firstWhere(
        (d) => d.dimension == Dimension.intensity,
      );
      expect(intensity.support, Support.unavailable);
      final args = r.toChannelArgs(1);
      expect(args['timings'], seq.toWaveformTimings());
    });

    test('amplitude Android sends per-pulse amplitudes', () {
      final r = adaptSequence(seq, Hardware.amplitudeAndroid);
      expect(r.renderer, Renderer.androidAmplitude);
      final amps = r.toChannelArgs(1)['amplitudes']! as List<int>;
      expect(amps, hasLength(seq.segments.length + 1));
      for (final (i, s) in seq.segments.indexed) {
        if (s.on) {
          expect(amps[i + 1], inInclusiveRange(1, 255));
        } else {
          expect(amps[i + 1], 0);
        }
      }
    });

    test('capable Android uses per-pulse frequency when it fits', () {
      const roomy = DeviceCapabilities(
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
      final r = adaptSequence(seq, roomy);
      expect(r.renderer, Renderer.androidEnvelope);
      final hz = r.envelope!.map((p) => p.frequencyHz).toSet();
      expect(hz.length, greaterThan(1));
      for (final h in hz) {
        expect(h, inInclusiveRange(60, 300));
      }
    });

    test('envelope too small falls back to strength with a reason', () {
      final r = adaptSequence(seq, Hardware.capableAndroid);
      expect(r.renderer, Renderer.androidAmplitude);
      expect(r.fallbackReason, isNotNull);
    });

    test('iPhone gets per-pulse intensity and sharpness', () {
      final r = adaptSequence(seq, Hardware.iphone);
      expect(r.renderer, Renderer.coreHaptics);
      expect(r.intensities, hasLength(seq.pulseCount));
      expect(r.sharpnesses, hasLength(seq.pulseCount));
      final args = r.toChannelArgs(3);
      expect(args['intensities'], r.intensities);
    });

    test('sequences stay within the native limits', () {
      final p = _profiles['largest']!.copyWith(
        environment: Environment.walking,
      );
      for (final d in MessageDomain.values) {
        for (final m in SemanticMessage.allIn(d)) {
          final timings = encodeMessage(m, p).toWaveformTimings();
          expect(timings.length, lessThanOrEqualTo(129));
          expect(timings.reduce((a, b) => a + b), lessThanOrEqualTo(30000));
          expect(timings.every((t) => t <= 2000), isTrue);
        }
      }
    });
  });

  group('profile and calibration', () {
    test('profile JSON round-trips and rejects bad input', () {
      const p = TouchProfile(
        intensity: 0.9,
        floor: 0.2,
        durationScale: 1.1,
        gapScale: 1.3,
        contrast: 1.2,
        textureBias: 0.7,
        environment: Environment.inPocket,
        calibrated: true,
        revision: 4,
      );
      expect(TouchProfile.fromJson(p.toJson()), p);
      expect(
        () => TouchProfile.fromJson({'version': 9}),
        throwsFormatException,
      );
      expect(() => TouchProfile.fromJson('x'), throwsFormatException);
    });

    test('poor discrimination widens contrast and gaps', () {
      final r = applyCalibration(
        const TouchProfile(),
        const CalibrationResult(
          detectedFloor: 0.15,
          comfortableIntensity: 0.85,
          shortLongCorrect: 3,
          shortLongTrials: 6,
          countCorrect: 4,
          countTrials: 6,
        ),
      );
      expect(r.profile.floor, 0.15);
      expect(r.profile.intensity, 0.85);
      expect(r.profile.contrast, greaterThan(1.0));
      expect(r.profile.gapScale, greaterThan(1.0));
      expect(r.profile.calibrated, isTrue);
      expect(r.profile.revision, 1);
      expect(r.changes.map((c) => c.parameter), contains('Gap length'));
    });

    test('accurate answers keep timing unchanged', () {
      final r = applyCalibration(
        const TouchProfile(),
        const CalibrationResult(
          shortLongCorrect: 6,
          shortLongTrials: 6,
          countCorrect: 6,
          countTrials: 6,
        ),
      );
      expect(r.profile.sameShape(const TouchProfile()), isTrue);
      expect(r.changes, isEmpty);
    });
  });

  group('decode sessions', () {
    DecodeSession session(List<(SemanticMessage, Map<Slot, String>)> rows) =>
        DecodeSession(
          startedAt: DateTime.utc(2026, 12, 5),
          domain: MessageDomain.navigation,
          profileRevision: 0,
          environment: Environment.inHand,
          renderer: Renderer.androidAmplitude.label,
          trials: [
            for (final (m, a) in rows)
              DecodeTrial(target: m, answers: a, responseMs: 1500, replays: 0),
          ],
        );

    Map<Slot, String> correct(SemanticMessage m) => {
      for (final s in Slot.values) s: m.valueAt(s).wire,
    };

    test('scores fields and whole messages, lists confusions', () {
      final all = SemanticMessage.allIn(MessageDomain.navigation);
      final rows = <(SemanticMessage, Map<Slot, String>)>[];
      for (var i = 0; i < 8; i++) {
        final m = all[i * 7];
        final a = correct(m);
        if (i < 4) a[Slot.magnitude] = 'wrong';
        rows.add((m, a));
      }
      final s = session(rows);
      expect(s.accuracy(Slot.identity), 1);
      expect(s.accuracy(Slot.magnitude), 0.5);
      expect(s.messageAccuracy, 0.5);
      expect(s.confusions.keys.every((k) => k.$1 == Slot.magnitude), isTrue);
      final recs = recommend(s);
      expect(recs.map((r) => r.slot), [Slot.magnitude]);
      final applied = recs.single.apply(const TouchProfile());
      expect(applied.gapScale, greaterThan(1.0));
    });

    test('session JSON round-trips', () {
      final m = SemanticMessage.example(MessageDomain.navigation);
      final s = session([(m, correct(m))]);
      final back = DecodeSession.fromJson(s.toJson());
      expect(back.trials.single.target, m);
      expect(back.messageAccuracy, 1);
      expect(back.felt, isTrue);
    });

    test('trial plan covers every urgency and has no duplicates', () {
      final plan = planTrials(MessageDomain.notification, 12, Random(3));
      expect(plan, hasLength(12));
      expect(plan.toSet(), hasLength(12));
      expect(plan.map((m) => m.urgency).toSet(), UrgencyLevel.values.toSet());
    });

    test('before/after compares an earlier revision with the latest', () {
      final m = SemanticMessage.example(MessageDomain.navigation);
      final a = session([(m, correct(m))]);
      final b = DecodeSession(
        startedAt: a.startedAt,
        domain: a.domain,
        profileRevision: 2,
        environment: a.environment,
        renderer: a.renderer,
        trials: a.trials,
      );
      final cmp = beforeAfter([a, b]);
      expect(cmp, isNotNull);
      expect(cmp!.before.profileRevision, 0);
      expect(cmp.after.profileRevision, 2);
      expect(sessionsCsv([a, b]).trim().split('\n'), hasLength(3));
    });
  });
}
