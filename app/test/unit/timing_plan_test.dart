import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/domain/cue.dart';
import 'package:hapticlang/src/domain/pace_profile.dart';
import 'package:hapticlang/src/domain/rhythm_decoder.dart';
import 'package:hapticlang/src/domain/timing_plan.dart';

void main() {
  const standardHand = TimingSpec(
    shortMs: 120,
    longMs: 300,
    gapInMs: 120,
    gapOutMs: 380,
  );

  test('standard in-hand spec matches the brief', () {
    expect(TimingSpec.of(Pace.standard, CarryContext.inHand), standardHand);
  });

  test('Turn left now: short, long, pause, two short taps', () {
    final plan = encodeCue(
      const Cue(direction: Direction.left, urgency: Urgency.now),
      standardHand,
    );
    expect(plan.segments.map((s) => s.toString()).toList(), [
      'on:120(direction)',
      'off:120(direction)',
      'on:300(direction)',
      'off:380(pause)',
      'on:120(urgency)',
      'off:120(urgency)',
      'on:120(urgency)',
    ]);
    expect(plan.totalMs, 1280);
    expect(plan.toWaveformTimings().first, 0);
    expect(plan.offsets.last, 1160);
  });

  test('in-pocket lengthens pulses and gaps; spaced lengthens everything', () {
    final pocket = TimingSpec.of(Pace.standard, CarryContext.inPocket);
    expect(pocket.shortMs, greaterThan(standardHand.shortMs));
    expect(pocket.gapOutMs, greaterThan(standardHand.gapOutMs));
    final spaced = TimingSpec.of(Pace.spaced, CarryContext.inHand);
    expect(spaced.longMs, (300 * 1.35).round());
  });

  group('every cue, pace and carrying context', () {
    for (final pace in Pace.values) {
      for (final context in CarryContext.values) {
        final spec = TimingSpec.of(pace, context);
        for (final cue in Cue.all) {
          test('${cue.shortName} · ${pace.name} · ${context.name}', () {
            final plan = encodeCue(cue, spec);
            // Bounds, alternation and pulse counts survive every setting.
            expect(plan.totalMs, lessThanOrEqualTo(RhythmBounds.maxTotalMs));
            expect(plan.segments.first.on, isTrue);
            expect(plan.segments.last.on, isTrue);
            expect(
              plan.pulseCount,
              2 + (cue.urgency == Urgency.now ? 2 : 1),
            );
            // Long stays clearly longer than short; pause stays the longest gap.
            expect(spec.longMs / spec.shortMs, greaterThanOrEqualTo(2));
            expect(spec.gapOutMs, greaterThan(spec.gapInMs * 2));
            // Round trip: the rhythm decodes back to the same meaning.
            expect(decodePlan(plan), cue);
          });
        }
      }
    }
  });

  test('shared scale is the longest cue for the spec', () {
    final longest = longestCueMs(standardHand);
    for (final c in Cue.all) {
      expect(encodeCue(c, standardHand).totalMs, lessThanOrEqualTo(longest));
    }
  });

  test('decoder tolerates 20% jitter and rejects malformed rhythms', () {
    final jittered = [
      (on: true, ms: 140),
      (on: false, ms: 100),
      (on: true, ms: 260),
      (on: false, ms: 420),
      (on: true, ms: 110),
    ];
    expect(
      decodeRhythm(jittered, standardHand),
      const Cue(direction: Direction.left, urgency: Urgency.soon),
    );
    expect(
      () => decodeRhythm([(on: false, ms: 100)], standardHand),
      throwsA(isA<RhythmDecodeException>()),
    );
    expect(
      () => decodeRhythm([(on: true, ms: 700)], standardHand),
      throwsA(isA<RhythmDecodeException>()),
    );
  });
}
