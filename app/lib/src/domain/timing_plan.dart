/// Encodes a cue into one normalized on/off sequence in milliseconds.
///
/// Playback on every renderer and the on-screen rhythm come from this same
/// [TimingPlan]. Device adaptation (strength, carrier frequency, sharpness)
/// happens later in `playback_adapter.dart` and never changes these times.
library;

import 'cue.dart';
import 'pace_profile.dart';

/// Base rhythm constants from the brief (milliseconds, at 1.0x).
abstract final class RhythmBase {
  static const int shortMs = 120;
  static const int longMs = 300;
  static const int gapWithinGroupMs = 120;
  static const int gapBetweenGroupsMs = 380;
}

/// Bounds enforced before any playback.
abstract final class RhythmBounds {
  static const int minSegmentMs = 20;
  static const int maxSegmentMs = 1000;
  static const int maxSegments = 16;
  static const int maxTotalMs = 5000;
}

/// Concrete durations after pace and carrying context are applied.
final class TimingSpec {
  const TimingSpec({
    required this.shortMs,
    required this.longMs,
    required this.gapInMs,
    required this.gapOutMs,
  });

  factory TimingSpec.of(Pace pace, CarryContext context) {
    int pulse(int ms) => (ms * pace.scale * context.pulseScale).round();
    int gap(int ms) => (ms * pace.scale * context.gapScale).round();
    return TimingSpec(
      shortMs: pulse(RhythmBase.shortMs),
      longMs: pulse(RhythmBase.longMs),
      gapInMs: gap(RhythmBase.gapWithinGroupMs),
      gapOutMs: gap(RhythmBase.gapBetweenGroupsMs),
    );
  }

  factory TimingSpec.forProfile(UserProfile p) =>
      TimingSpec.of(p.pace, p.context);

  final int shortMs;
  final int longMs;
  final int gapInMs;
  final int gapOutMs;

  @override
  bool operator ==(Object other) =>
      other is TimingSpec &&
      other.shortMs == shortMs &&
      other.longMs == longMs &&
      other.gapInMs == gapInMs &&
      other.gapOutMs == gapOutMs;

  @override
  int get hashCode => Object.hash(shortMs, longMs, gapInMs, gapOutMs);
}

/// Which grammar group a segment belongs to.
enum CueGroup { direction, pause, urgency }

final class Segment {
  const Segment({
    required this.on,
    required this.durationMs,
    required this.group,
  });

  final bool on;
  final int durationMs;
  final CueGroup group;

  @override
  bool operator ==(Object other) =>
      other is Segment &&
      other.on == on &&
      other.durationMs == durationMs &&
      other.group == group;

  @override
  int get hashCode => Object.hash(on, durationMs, group);

  @override
  String toString() => '${on ? 'on' : 'off'}:$durationMs(${group.name})';
}

final class TimingPlan {
  TimingPlan._(this.cue, this.spec, List<Segment> segments)
    : segments = List.unmodifiable(segments),
      totalMs = segments.fold(0, (sum, s) => sum + s.durationMs);

  final Cue cue;
  final TimingSpec spec;
  final List<Segment> segments;
  final int totalMs;

  int get pulseCount => segments.where((s) => s.on).length;

  /// Start offset (ms) of each segment.
  List<int> get offsets {
    final result = <int>[];
    var t = 0;
    for (final s in segments) {
      result.add(t);
      t += s.durationMs;
    }
    return List.unmodifiable(result);
  }

  /// Android `createWaveform` timings: a leading zero-length off, then
  /// alternating on/off durations.
  List<int> toWaveformTimings() => [0, for (final s in segments) s.durationMs];
}

List<bool> _directionPattern(Direction d) => switch (d) {
  // false = short, true = long
  Direction.left => const [false, true],
  Direction.right => const [true, false],
};

int _urgencyPulseCount(Urgency u) => switch (u) {
  Urgency.soon => 1,
  Urgency.now => 2,
};

/// Encodes [cue] with [spec]. Throws [StateError] if bounds are violated
/// (cannot happen for v1 cues with the shipped presets; guards changes).
TimingPlan encodeCue(Cue cue, TimingSpec spec) {
  final segments = <Segment>[];
  void group(List<int> pulses, CueGroup g) {
    for (var i = 0; i < pulses.length; i++) {
      if (i > 0) {
        segments.add(Segment(on: false, durationMs: spec.gapInMs, group: g));
      }
      segments.add(Segment(on: true, durationMs: pulses[i], group: g));
    }
  }

  group([
    for (final isLong in _directionPattern(cue.direction))
      isLong ? spec.longMs : spec.shortMs,
  ], CueGroup.direction);
  segments.add(
    Segment(on: false, durationMs: spec.gapOutMs, group: CueGroup.pause),
  );
  group(
    List.filled(_urgencyPulseCount(cue.urgency), spec.shortMs),
    CueGroup.urgency,
  );

  final plan = TimingPlan._(cue, spec, segments);
  _checkBounds(plan);
  return plan;
}

/// Longest cue for a spec. Rhythm drawings use this as a shared time scale
/// so every cue at the same width and profile lines up.
int longestCueMs(TimingSpec spec) => Cue.all
    .map((c) => encodeCue(c, spec).totalMs)
    .reduce((a, b) => a > b ? a : b);

void _checkBounds(TimingPlan plan) {
  if (plan.segments.length > RhythmBounds.maxSegments) {
    throw StateError('Too many segments: ${plan.segments.length}');
  }
  if (plan.totalMs > RhythmBounds.maxTotalMs) {
    throw StateError('Cue too long: ${plan.totalMs} ms');
  }
  for (final s in plan.segments) {
    if (s.durationMs < RhythmBounds.minSegmentMs ||
        s.durationMs > RhythmBounds.maxSegmentMs) {
      throw StateError('Segment out of bounds: $s');
    }
  }
}
