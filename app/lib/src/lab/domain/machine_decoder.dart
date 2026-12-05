/// Machine decoder: recovers the structured message from a rendered
/// sequence's on/off durations.
///
/// Inputs are the durations plus two pieces of side information the sender
/// and receiver share: the [SignalTiming] the sequence was rendered with
/// (the touch profile and environment scale it) and the [MessageDomain]
/// (navigation or notification, which selects the vocabulary). It does not
/// infer the timing profile or the domain, and it ignores strength and
/// texture, mirroring what a timing-only motor can deliver.
///
/// This checks that the grammar is unambiguous as a software property: for
/// every message, profile and environment, decode(encode(m)) == m when the
/// decoder is given the matching timing and domain. Human recognition is
/// measured separately in Decode sessions.
library;

import 'grammar.dart';
import 'semantic.dart';

sealed class MachineDecode {
  const MachineDecode();
}

final class Decoded extends MachineDecode {
  const Decoded(this.message, this.groups);
  final SemanticMessage message;

  /// Pulse classes per group, as recognised.
  final List<List<PulseClass>> groups;
}

final class Undecodable extends MachineDecode {
  const Undecodable(this.reason);
  final String reason;
}

/// Decodes alternating on/off [durationsMs] (starting with a pulse) using
/// the [timing] the sender used, within [domain].
MachineDecode decodeTimings(
  List<int> durationsMs,
  SignalTiming timing,
  MessageDomain domain,
) {
  if (durationsMs.isEmpty || durationsMs.length.isEven) {
    return const Undecodable('A sequence must start and end with a pulse.');
  }
  final groupGap = (timing.gapInMs + timing.gapGroupMs) / 2;
  final repeatGap = (timing.gapGroupMs + timing.gapRepeatMs) / 2;

  // repetitions → groups → pulse classes
  final reps = <List<List<PulseClass>>>[<List<PulseClass>>[]];
  var current = <PulseClass>[];
  for (var i = 0; i < durationsMs.length; i++) {
    final ms = durationsMs[i];
    if (i.isEven) {
      current.add(_classify(ms, timing));
      continue;
    }
    if (ms < groupGap) continue; // inside a group
    reps.last.add(current);
    current = <PulseClass>[];
    if (ms >= repeatGap) reps.add(<List<PulseClass>>[]);
  }
  reps.last.add(current);

  // Attention prefix: an all-tick group before the first identity group.
  var attention = false;
  final first = reps.first;
  if (first.isNotEmpty &&
      first.first.every((c) => c == PulseClass.tick) &&
      first.length >= 3) {
    if (first.first.length != 3) {
      return const Undecodable('Attention signal must be three ticks.');
    }
    attention = true;
    first.removeAt(0);
  }

  SemanticMessage? agreed;
  for (final groups in reps) {
    final m = _decodeRepetition(groups, domain);
    if (m == null) {
      return Undecodable('Could not read the pattern ${_describe(groups)}.');
    }
    if (agreed != null && m != agreed) {
      return const Undecodable('Repetitions disagree.');
    }
    agreed = m;
  }
  if (agreed == null) return const Undecodable('Empty sequence.');

  final UrgencyLevel urgency;
  if (reps.length == 1 && !attention) {
    urgency = UrgencyLevel.routine;
  } else if (reps.length == 2 && !attention) {
    urgency = UrgencyLevel.important;
  } else if (reps.length == 2 && attention) {
    urgency = UrgencyLevel.critical;
  } else {
    return Undecodable(
      'Unexpected repetition count ${reps.length}'
      '${attention ? ' with attention' : ''}.',
    );
  }
  final message = agreed.withValue(Slot.urgency, urgency);
  return Decoded(message, [for (final g in reps) ...g]);
}

/// Convenience: decode a sequence produced by [encodeMessage].
MachineDecode decodeSequence(HapticSequence seq) => decodeTimings(
  [for (final s in seq.segments) s.durationMs],
  seq.timing,
  seq.message.domain,
);

PulseClass _classify(int ms, SignalTiming t) {
  var best = PulseClass.tick;
  var bestDiff = double.infinity;
  for (final c in PulseClass.values) {
    final d = (t.durationOf(c) - ms).abs().toDouble();
    if (d < bestDiff) {
      bestDiff = d;
      best = c;
    }
  }
  return best;
}

/// Decodes one repetition (identity, magnitude, optional confirmation).
/// Urgency is filled in by the caller; routine is a placeholder here.
SemanticMessage? _decodeRepetition(
  List<List<PulseClass>> groups,
  MessageDomain domain,
) {
  if (groups.length < 2 || groups.length > 3) return null;
  final identity = _match(
    groups[0],
    SemanticMessage.valuesFor(domain, Slot.identity),
    Vocabulary.identity,
  );
  final magnitude = _match(
    groups[1],
    SemanticMessage.valuesFor(domain, Slot.magnitude),
    Vocabulary.magnitude,
  );
  final Confirmation? confirmation = groups.length == 2
      ? Confirmation.none
      : _match(
          groups[2],
          Confirmation.values,
          (v) => Vocabulary.confirmation(v as Confirmation),
        ) as Confirmation?;
  if (identity == null || magnitude == null || confirmation == null) {
    return null;
  }
  return SemanticMessage.example(domain)
      .withValue(Slot.identity, identity)
      .withValue(Slot.magnitude, magnitude)
      .withValue(Slot.urgency, UrgencyLevel.routine)
      .withValue(Slot.confirmation, confirmation);
}

FieldValue? _match(
  List<PulseClass> got,
  List<FieldValue> candidates,
  List<TactonPulse> Function(FieldValue) tacton,
) {
  for (final v in candidates) {
    final want = tacton(v).map((p) => p.cls).toList();
    if (want.length != got.length) continue;
    var same = true;
    for (var i = 0; i < want.length; i++) {
      if (want[i] != got[i]) {
        same = false;
        break;
      }
    }
    if (same) return v;
  }
  return null;
}

String _describe(List<List<PulseClass>> groups) =>
    groups.map((g) => '[${g.map((c) => c.label).join(' ')}]').join(' ');
