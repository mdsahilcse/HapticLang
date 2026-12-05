/// Parses generated rhythm data back into a cue for a known timing spec.
///
/// A software property check over the defined grammar: encoder and decoder
/// agree within [defaultTolerance]. Human recognition is measured separately.
library;

import 'cue.dart';
import 'timing_plan.dart';

/// Allowed relative deviation from the nominal duration of a pulse or gap.
const double defaultTolerance = 0.25;

final class RhythmDecodeException implements Exception {
  const RhythmDecodeException(this.message);
  final String message;

  @override
  String toString() => 'RhythmDecodeException: $message';
}

/// One measured on or off interval.
typedef RhythmInterval = ({bool on, int ms});

enum _Pulse { short, long }

/// Decodes alternating on/off [intervals] that start and end with "on".
Cue decodeRhythm(
  List<RhythmInterval> intervals,
  TimingSpec spec, {
  double tolerance = defaultTolerance,
}) {
  if (intervals.isEmpty) {
    throw const RhythmDecodeException('No intervals.');
  }
  for (var i = 0; i < intervals.length; i++) {
    if (intervals[i].on != i.isEven) {
      throw RhythmDecodeException('Interval $i breaks on/off alternation.');
    }
  }
  if (!intervals.last.on) {
    throw const RhythmDecodeException('Rhythm must end with a pulse.');
  }

  bool near(int ms, int nominal) =>
      (ms - nominal).abs() <= nominal * tolerance;

  final groups = <List<_Pulse>>[[]];
  for (final iv in intervals) {
    if (iv.on) {
      if (near(iv.ms, spec.shortMs)) {
        groups.last.add(_Pulse.short);
      } else if (near(iv.ms, spec.longMs)) {
        groups.last.add(_Pulse.long);
      } else {
        throw RhythmDecodeException('Pulse of ${iv.ms} ms is unrecognized.');
      }
    } else if (near(iv.ms, spec.gapOutMs)) {
      groups.add([]);
    } else if (!near(iv.ms, spec.gapInMs)) {
      throw RhythmDecodeException('Gap of ${iv.ms} ms is unrecognized.');
    }
  }

  if (groups.length != 2) {
    throw RhythmDecodeException('Expected 2 groups, found ${groups.length}.');
  }
  return Cue(direction: _direction(groups[0]), urgency: _urgency(groups[1]));
}

/// Decodes a plan's own segments (used for the round-trip property).
Cue decodePlan(TimingPlan plan) => decodeRhythm([
  for (final s in plan.segments) (on: s.on, ms: s.durationMs),
], plan.spec);

Direction _direction(List<_Pulse> g) {
  if (g.length == 2 && g[0] == _Pulse.short && g[1] == _Pulse.long) {
    return Direction.left;
  }
  if (g.length == 2 && g[0] == _Pulse.long && g[1] == _Pulse.short) {
    return Direction.right;
  }
  throw const RhythmDecodeException(
    'Direction group is not short-long or long-short.',
  );
}

Urgency _urgency(List<_Pulse> g) {
  if (g.any((p) => p != _Pulse.short)) {
    throw const RhythmDecodeException('Urgency group must use short pulses.');
  }
  return switch (g.length) {
    1 => Urgency.soon,
    2 => Urgency.now,
    _ => throw RhythmDecodeException('Urgency group has ${g.length} pulses.'),
  };
}
