/// The standardized tactile grammar: structured message → haptic sequence.
///
/// Design rules (meaning survives every device):
/// 1. Meaning is carried by rhythm — pulse length class, pulse count and
///    repetition — which every vibration motor can render.
/// 2. Intensity and texture (carrier frequency / sharpness) are redundant
///    reinforcement and personalization. Devices without them lose nothing
///    essential.
///
/// Sequence layout, groups separated by a group gap:
///
///   [attention]  (critical only: three crisp ticks)
///   repeat × (1 routine | 2 important | 2 critical), separated by a long
///   repeat gap:
///     [identity]      direction / category  — short, long pulses
///     [magnitude]     distance / count      — 1–3 ticks
///     [confirmation]  ask / ok / wrong      — omitted for "none"
library;

import 'semantic.dart';
import 'touch_profile.dart';

/// Pulse length classes. The decoder classifies by these.
enum PulseClass {
  tick('tick'),
  short('short'),
  long('long'),
  hold('hold');

  const PulseClass(this.label);
  final String label;
}

/// Base durations at scale 1.0 (milliseconds).
abstract final class GrammarBase {
  static const int tickMs = 70;
  static const int shortMs = 110;
  static const int longMs = 320;
  static const int holdMs = 480;
  static const int gapInMs = 110;
  static const int gapGroupMs = 380;
  static const int gapRepeatMs = 700;
}

/// Pattern strength levels before personalization (0..1).
abstract final class TactonLevel {
  static const double soft = 0.45;
  static const double normal = 0.7;
  static const double strong = 1.0;
}

/// Pattern texture before personalization (0 smooth .. 1 crisp).
abstract final class TactonTexture {
  static const double smooth = 0.15;
  static const double neutral = 0.5;
  static const double crisp = 0.9;
}

/// Hard limits checked on every sequence before playback. The native
/// adapters enforce the same values.
abstract final class SequenceBounds {
  static const int minSegmentMs = 20;
  static const int maxSegmentMs = 2000;
  static const int maxSegments = 128;
  static const int maxTotalMs = 30000;
}

/// One pulse in a tacton, before timing is applied.
final class TactonPulse {
  const TactonPulse(this.cls, this.level, this.texture);
  final PulseClass cls;
  final double level;
  final double texture;
}

/// What a group represents, for drawing and decoding.
enum GroupRole {
  attention('Attention'),
  identity('Identity'),
  magnitude('Magnitude'),
  confirmation('Confirmation');

  const GroupRole(this.label);
  final String label;
}

/// The vocabulary: one tacton per field value.
abstract final class Vocabulary {
  static const _t = PulseClass.tick;
  static const _s = PulseClass.short;
  static const _l = PulseClass.long;
  static const _h = PulseClass.hold;

  static List<TactonPulse> identity(FieldValue v) {
    TactonPulse p(PulseClass c) =>
        TactonPulse(c, TactonLevel.normal, TactonTexture.smooth);
    return switch (v) {
      NavDirection.left => [p(_s), p(_l)],
      NavDirection.right => [p(_l), p(_s)],
      NavDirection.straight => [p(_l)],
      NavDirection.uTurn => [p(_l), p(_l)],
      AlertCategory.message => [p(_s), p(_s)],
      AlertCategory.call => [p(_l), p(_l)],
      AlertCategory.calendar => [p(_s), p(_l), p(_s)],
      AlertCategory.alarm => [p(_l), p(_s), p(_l)],
      _ => throw ArgumentError.value(v, 'identity'),
    };
  }

  /// 1–3 crisp ticks; closer / more = stronger (redundant cue).
  static List<TactonPulse> magnitude(FieldValue v) {
    final (count, level) = switch (v) {
      DistanceBand.far || CountBand.one => (1, TactonLevel.soft),
      DistanceBand.mid || CountBand.few => (2, TactonLevel.normal),
      DistanceBand.near || CountBand.many => (3, TactonLevel.strong),
      _ => throw ArgumentError.value(v, 'magnitude'),
    };
    return List.filled(count, TactonPulse(_t, level, TactonTexture.crisp));
  }

  static List<TactonPulse> confirmation(Confirmation c) => switch (c) {
    Confirmation.none => const [],
    Confirmation.ask => const [
      TactonPulse(_h, TactonLevel.normal, TactonTexture.smooth),
    ],
    // Rising pair: "da-DUM".
    Confirmation.ok => const [
      TactonPulse(_s, TactonLevel.soft, TactonTexture.crisp),
      TactonPulse(_s, TactonLevel.strong, TactonTexture.crisp),
    ],
    // Falling triple of long pulses: "no-no-no".
    Confirmation.wrong => const [
      TactonPulse(_l, TactonLevel.strong, TactonTexture.smooth),
      TactonPulse(_l, TactonLevel.normal, TactonTexture.smooth),
      TactonPulse(_l, TactonLevel.soft, TactonTexture.smooth),
    ],
  };

  static const List<TactonPulse> attention = [
    TactonPulse(_t, TactonLevel.strong, TactonTexture.crisp),
    TactonPulse(_t, TactonLevel.strong, TactonTexture.crisp),
    TactonPulse(_t, TactonLevel.strong, TactonTexture.crisp),
  ];

  static int repetitions(UrgencyLevel u) => switch (u) {
    UrgencyLevel.routine => 1,
    UrgencyLevel.important => 2,
    UrgencyLevel.critical => 2,
  };

  /// Overall strength multiplier per urgency (redundant cue).
  static double urgencyLevel(UrgencyLevel u) => switch (u) {
    UrgencyLevel.routine => 0.8,
    UrgencyLevel.important => 0.9,
    UrgencyLevel.critical => 1.0,
  };

  /// Plain description of a tacton, for the Studio vocabulary list.
  static String describe(List<TactonPulse> pulses) =>
      pulses.isEmpty ? 'nothing' : pulses.map((p) => p.cls.label).join(' · ');
}

/// Concrete timing after the profile and environment are applied.
final class SignalTiming {
  const SignalTiming({
    required this.tickMs,
    required this.shortMs,
    required this.longMs,
    required this.holdMs,
    required this.gapInMs,
    required this.gapGroupMs,
    required this.gapRepeatMs,
  });

  factory SignalTiming.of(TouchProfile p) {
    final pulse = p.durationScale * p.environment.pulseScale;
    final gap = p.gapScale * p.environment.gapScale;
    final contrast = p.effectiveContrast;
    int r(double v) => v.round();
    return SignalTiming(
      tickMs: r(GrammarBase.tickMs * pulse),
      shortMs: r(GrammarBase.shortMs * pulse),
      longMs: r(GrammarBase.longMs * pulse * contrast),
      holdMs: r(GrammarBase.holdMs * pulse * contrast),
      gapInMs: r(GrammarBase.gapInMs * gap),
      gapGroupMs: r(GrammarBase.gapGroupMs * gap),
      gapRepeatMs: r(GrammarBase.gapRepeatMs * gap),
    );
  }

  final int tickMs;
  final int shortMs;
  final int longMs;
  final int holdMs;
  final int gapInMs;
  final int gapGroupMs;
  final int gapRepeatMs;

  int durationOf(PulseClass c) => switch (c) {
    PulseClass.tick => tickMs,
    PulseClass.short => shortMs,
    PulseClass.long => longMs,
    PulseClass.hold => holdMs,
  };

  Map<String, int> toJson() => {
    'tickMs': tickMs,
    'shortMs': shortMs,
    'longMs': longMs,
    'holdMs': holdMs,
    'gapInMs': gapInMs,
    'gapGroupMs': gapGroupMs,
    'gapRepeatMs': gapRepeatMs,
  };
}

/// One on or off stretch of the final sequence.
final class HapticSegment {
  const HapticSegment({
    required this.on,
    required this.durationMs,
    this.strength = 0,
    this.texture = 0,
    this.cls,
    this.role,
    this.repetition = 0,
  });

  final bool on;
  final int durationMs;

  /// Requested strength 0..1 after personalization (0 for gaps).
  final double strength;

  /// Requested texture 0..1 after personalization (0 for gaps).
  final double texture;

  /// Pulse class for "on" segments.
  final PulseClass? cls;

  /// Group this segment belongs to (null for gaps between groups).
  final GroupRole? role;

  /// 0-based repetition index (attention uses 0).
  final int repetition;

  @override
  String toString() => on
      ? '${cls?.label}:$durationMs@${strength.toStringAsFixed(2)}'
      : 'gap:$durationMs';
}

/// The fully rendered, device-independent sequence.
final class HapticSequence {
  HapticSequence._(
    this.message,
    this.profile,
    this.timing,
    List<HapticSegment> s, {
    this.source,
  }) : segments = List.unmodifiable(s),
       totalMs = s.fold(0, (sum, x) => sum + x.durationMs);

  /// A sequence built outside the semantic grammar (e.g. written text).
  /// [context] is only carried along for the device adapter; [source]
  /// identifies what the rhythm encodes. Bounds are checked.
  factory HapticSequence.custom({
    required SemanticMessage context,
    required TouchProfile profile,
    required SignalTiming timing,
    required List<HapticSegment> segments,
    required String source,
  }) {
    final seq = HapticSequence._(
      context,
      profile,
      timing,
      segments,
      source: source,
    );
    checkBounds(seq);
    return seq;
  }

  /// Semantic message for grammar sequences; a context placeholder when
  /// [source] is set.
  final SemanticMessage message;

  /// Non-null for sequences that do not encode [message] (written text).
  final String? source;
  final TouchProfile profile;
  final SignalTiming timing;
  final List<HapticSegment> segments;
  final int totalMs;

  int get pulseCount => segments.where((s) => s.on).length;

  List<HapticSegment> get pulses => segments.where((s) => s.on).toList();

  /// Android `createWaveform` timings: leading zero off, then alternating.
  /// The sequence always starts with a pulse and alternates on/off.
  List<int> toWaveformTimings() => [0, for (final s in segments) s.durationMs];

  /// Start offset of every segment, in milliseconds.
  List<int> get offsets {
    final out = <int>[];
    var t = 0;
    for (final s in segments) {
      out.add(t);
      t += s.durationMs;
    }
    return out;
  }
}

/// Encodes [message] for [profile]. Throws [StateError] if a bound is
/// violated (guards future grammar or profile changes).
HapticSequence encodeMessage(SemanticMessage message, TouchProfile profile) {
  final timing = SignalTiming.of(profile);
  final urgencyLevel = Vocabulary.urgencyLevel(message.urgency);
  final segments = <HapticSegment>[];

  double texture(double base) => blendTexture(base, profile);

  void gap(int ms, GroupRole? role, int rep) {
    if (segments.isEmpty) return;
    segments.add(
      HapticSegment(on: false, durationMs: ms, role: role, repetition: rep),
    );
  }

  void group(List<TactonPulse> pulses, GroupRole role, int rep) {
    if (pulses.isEmpty) return;
    for (var i = 0; i < pulses.length; i++) {
      if (i > 0) gap(timing.gapInMs, role, rep);
      final p = pulses[i];
      segments.add(
        HapticSegment(
          on: true,
          durationMs: timing.durationOf(p.cls),
          strength: profile.strengthFor(p.level * urgencyLevel),
          texture: texture(p.texture),
          cls: p.cls,
          role: role,
          repetition: rep,
        ),
      );
    }
  }

  if (message.urgency == UrgencyLevel.critical) {
    group(Vocabulary.attention, GroupRole.attention, 0);
  }
  final reps = Vocabulary.repetitions(message.urgency);
  for (var r = 0; r < reps; r++) {
    if (r > 0) {
      gap(timing.gapRepeatMs, null, r);
    } else {
      gap(timing.gapGroupMs, null, r);
    }
    group(Vocabulary.identity(message.identity), GroupRole.identity, r);
    gap(timing.gapGroupMs, null, r);
    group(Vocabulary.magnitude(message.magnitude), GroupRole.magnitude, r);
    final confirm = Vocabulary.confirmation(message.confirmation);
    if (confirm.isNotEmpty) {
      gap(timing.gapGroupMs, null, r);
      group(confirm, GroupRole.confirmation, r);
    }
  }

  final seq = HapticSequence._(message, profile, timing, segments);
  checkBounds(seq);
  return seq;
}

/// Blends a pattern texture with the user's bias, keeping the pattern's own
/// contrast between smooth and crisp pulses. Result is clamped to 0..1.
double blendTexture(double base, TouchProfile profile) {
  final t = base * 0.7 + profile.textureBias * 0.3;
  return t < 0 ? 0 : (t > 1 ? 1 : t);
}

void checkBounds(HapticSequence seq) {
  if (seq.segments.isEmpty || !seq.segments.first.on || !seq.segments.last.on) {
    throw StateError('A sequence must start and end with a pulse.');
  }
  if (seq.segments.length > SequenceBounds.maxSegments) {
    throw StateError('Too many segments: ${seq.segments.length}');
  }
  if (seq.totalMs > SequenceBounds.maxTotalMs) {
    throw StateError('Sequence too long: ${seq.totalMs} ms');
  }
  for (var i = 0; i < seq.segments.length; i++) {
    final s = seq.segments[i];
    if (s.on != i.isEven) throw StateError('Segments must alternate.');
    if (s.durationMs < SequenceBounds.minSegmentMs ||
        s.durationMs > SequenceBounds.maxSegmentMs) {
      throw StateError('Segment out of bounds: $s');
    }
    if (s.strength < 0 || s.strength > 1 || s.texture < 0 || s.texture > 1) {
      throw StateError('Strength or texture out of range: $s');
    }
  }
}

/// Encodes a single tacton (one group) for Studio previews.
HapticSequence encodeTacton(
  SemanticMessage context,
  List<TactonPulse> pulses,
  TouchProfile profile,
  GroupRole role,
) {
  final timing = SignalTiming.of(profile);
  final segments = <HapticSegment>[];
  for (var i = 0; i < pulses.length; i++) {
    if (i > 0) {
      segments.add(
        HapticSegment(on: false, durationMs: timing.gapInMs, role: role),
      );
    }
    final p = pulses[i];
    segments.add(
      HapticSegment(
        on: true,
        durationMs: timing.durationOf(p.cls),
        strength: profile.strengthFor(p.level),
        texture: blendTexture(p.texture, profile),
        cls: p.cls,
        role: role,
      ),
    );
  }
  final seq = HapticSequence._(context, profile, timing, segments);
  checkBounds(seq);
  return seq;
}

/// Longest sequence across a domain for [profile]; drawings share this
/// time scale so different messages line up.
int longestInDomain(MessageDomain domain, TouchProfile profile) {
  var longest = 1;
  for (final m in SemanticMessage.allIn(domain)) {
    final ms = encodeMessage(m, profile).totalMs;
    if (ms > longest) longest = ms;
  }
  return longest;
}
