/// Blind decoding sessions: measurable recognition accuracy.
///
/// A session plays N messages without showing them. The user answers every
/// slot (identity, magnitude, urgency, confirmation). Accuracy is computed
/// per slot and for whole messages, together with a confusion table.
library;

import 'dart:math';

import 'semantic.dart';
import 'touch_profile.dart';

/// One answered trial.
final class DecodeTrial {
  const DecodeTrial({
    required this.target,
    required this.answers,
    required this.responseMs,
    required this.replays,
  });

  final SemanticMessage target;

  /// Wire value chosen per slot.
  final Map<Slot, String> answers;
  final int responseMs;
  final int replays;

  bool correct(Slot s) => answers[s] == target.valueAt(s).wire;
  bool get allCorrect => Slot.values.every(correct);

  Map<String, Object> toJson() => {
    'target': target.toJson(),
    'answers': {for (final e in answers.entries) e.key.name: e.value},
    'responseMs': responseMs,
    'replays': replays,
  };

  static DecodeTrial fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) throw const FormatException('Bad trial');
    final target = raw['target'];
    final answers = raw['answers'];
    final responseMs = raw['responseMs'];
    final replays = raw['replays'];
    if (target is! Map<String, Object?> ||
        answers is! Map<String, Object?> ||
        responseMs is! int ||
        replays is! int) {
      throw const FormatException('Bad trial');
    }
    final SemanticMessage message;
    try {
      message = messageFromJson(target);
    } on MessageFormatException catch (e) {
      throw FormatException(e.detail);
    }
    final parsed = <Slot, String>{};
    for (final e in answers.entries) {
      final slot = Slot.values.where((s) => s.name == e.key).firstOrNull;
      final v = e.value;
      if (slot == null || v is! String) {
        throw const FormatException('Bad answer');
      }
      parsed[slot] = v;
    }
    return DecodeTrial(
      target: message,
      answers: parsed,
      responseMs: responseMs,
      replays: replays,
    );
  }
}

/// A finished session with the conditions it ran under.
final class DecodeSession {
  const DecodeSession({
    required this.startedAt,
    required this.domain,
    required this.profileRevision,
    required this.environment,
    required this.renderer,
    required this.trials,
  });

  final DateTime startedAt;
  final MessageDomain domain;
  final int profileRevision;
  final Environment environment;

  /// Renderer label actually used (e.g. "Vibration with strength control"
  /// or "On-screen rhythm"). Vibration and visual results are never mixed.
  final String renderer;
  final List<DecodeTrial> trials;

  bool get felt => renderer != 'On-screen rhythm';

  double accuracy(Slot s) => trials.isEmpty
      ? 0
      : trials.where((t) => t.correct(s)).length / trials.length;

  double get messageAccuracy => trials.isEmpty
      ? 0
      : trials.where((t) => t.allCorrect).length / trials.length;

  /// Mean of the four slot accuracies.
  double get fieldAccuracy =>
      Slot.values.map(accuracy).reduce((a, b) => a + b) / Slot.values.length;

  double get meanResponseMs => trials.isEmpty
      ? 0
      : trials.map((t) => t.responseMs).reduce((a, b) => a + b) / trials.length;

  /// (slot, target wire, answered wire) → count, wrong answers only.
  Map<(Slot, String, String), int> get confusions {
    final out = <(Slot, String, String), int>{};
    for (final t in trials) {
      for (final s in Slot.values) {
        if (t.correct(s)) continue;
        final key = (s, t.target.valueAt(s).wire, t.answers[s] ?? '?');
        out[key] = (out[key] ?? 0) + 1;
      }
    }
    return out;
  }

  Map<String, Object> toJson() => {
    'startedAt': startedAt.toUtc().toIso8601String(),
    'domain': domain.wire,
    'profileRevision': profileRevision,
    'environment': environment.name,
    'renderer': renderer,
    'trials': [for (final t in trials) t.toJson()],
  };

  static DecodeSession fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) {
      throw const FormatException('Bad session');
    }
    final started = raw['startedAt'];
    final domain = MessageDomain.values
        .where((d) => d.wire == raw['domain'])
        .firstOrNull;
    final rev = raw['profileRevision'];
    final env = Environment.values
        .where((e) => e.name == raw['environment'])
        .firstOrNull;
    final renderer = raw['renderer'];
    final trials = raw['trials'];
    if (started is! String ||
        domain == null ||
        rev is! int ||
        env == null ||
        renderer is! String ||
        trials is! List) {
      throw const FormatException('Bad session');
    }
    return DecodeSession(
      startedAt: DateTime.parse(started),
      domain: domain,
      profileRevision: rev,
      environment: env,
      renderer: renderer,
      trials: [for (final t in trials) DecodeTrial.fromJson(t)],
    );
  }
}

/// Picks [count] messages with every urgency and confirmation value
/// represented as evenly as possible, in random order.
List<SemanticMessage> planTrials(
  MessageDomain domain,
  int count,
  Random random,
) {
  final all = SemanticMessage.allIn(domain)..shuffle(random);
  final picked = <SemanticMessage>[];
  final urg = UrgencyLevel.values;
  final conf = Confirmation.values;
  for (var i = 0; i < count; i++) {
    final u = urg[i % urg.length];
    final c = conf[(i ~/ urg.length + i) % conf.length];
    final match = all.firstWhere(
      (m) => m.urgency == u && m.confirmation == c && !picked.contains(m),
      orElse: () => all.firstWhere((m) => !picked.contains(m)),
    );
    picked.add(match);
  }
  picked.shuffle(random);
  return picked;
}

/// One suggested profile change derived from recognition mistakes.
final class Recommendation {
  const Recommendation({
    required this.slot,
    required this.accuracy,
    required this.title,
    required this.reason,
    required this.apply,
  });

  final Slot slot;
  final double accuracy;
  final String title;
  final String reason;

  /// Applies the change (bounded by the profile's clamps).
  final TouchProfile Function(TouchProfile) apply;
}

/// Turns the latest session's weak slots (< 80 %) into concrete changes.
List<Recommendation> recommend(DecodeSession s) {
  if (s.trials.length < 4) return const [];
  final out = <Recommendation>[];
  String pct(double v) => '${(v * 100).round()}%';
  final worst = s.confusions.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  String example(Slot slot) {
    final e = worst.where((e) => e.key.$1 == slot).firstOrNull;
    if (e == null) return '';
    return ' Most often "${e.key.$2}" was answered as "${e.key.$3}".';
  }

  for (final slot in Slot.values) {
    final a = s.accuracy(slot);
    if (a >= 0.8) continue;
    final name = slot.title(s.domain).toLowerCase();
    switch (slot) {
      case Slot.identity:
        out.add(
          Recommendation(
            slot: slot,
            accuracy: a,
            title: 'Make short and long more different',
            reason: '$name was right ${pct(a)} of the time.${example(slot)}',
            apply: (p) => p.copyWith(
              contrast: p.contrast + 0.15,
              durationScale: p.durationScale + 0.05,
            ),
          ),
        );
      case Slot.magnitude:
        out.add(
          Recommendation(
            slot: slot,
            accuracy: a,
            title: 'Space out the counted ticks',
            reason: '$name was right ${pct(a)} of the time.${example(slot)}',
            apply: (p) => p.copyWith(gapScale: p.gapScale + 0.2),
          ),
        );
      case Slot.urgency:
        out.add(
          Recommendation(
            slot: slot,
            accuracy: a,
            title: 'Stronger, clearer repeats',
            reason: '$name was right ${pct(a)} of the time.${example(slot)}',
            apply: (p) => p.copyWith(
              intensity: p.intensity + 0.1,
              gapScale: p.gapScale + 0.1,
            ),
          ),
        );
      case Slot.confirmation:
        out.add(
          Recommendation(
            slot: slot,
            accuracy: a,
            title: 'Sharpen the reply signals',
            reason: '$name was right ${pct(a)} of the time.${example(slot)}',
            apply: (p) =>
                p.copyWith(contrast: p.contrast + 0.1, floor: p.floor - 0.05),
          ),
        );
    }
  }
  return out;
}

/// Before/after comparison: best earlier revision vs the latest revision,
/// same domain and output kind (felt vs visual).
({DecodeSession before, DecodeSession after})? beforeAfter(
  List<DecodeSession> sessions,
) {
  if (sessions.length < 2) return null;
  final after = sessions.last;
  final earlier = sessions
      .where(
        (s) =>
            s.profileRevision < after.profileRevision &&
            s.domain == after.domain &&
            s.felt == after.felt,
      )
      .toList();
  if (earlier.isEmpty) return null;
  return (before: earlier.last, after: after);
}

/// CSV export of every trial (one row per trial).
String sessionsCsv(List<DecodeSession> sessions) {
  final b = StringBuffer(
    'started_at,domain,profile_revision,environment,renderer,trial,'
    'target,identity_ok,magnitude_ok,urgency_ok,confirmation_ok,'
    'all_ok,response_ms,replays\n',
  );
  for (final s in sessions) {
    for (final (i, t) in s.trials.indexed) {
      String ok(Slot slot) => t.correct(slot) ? '1' : '0';
      b.writeln(
        [
          s.startedAt.toUtc().toIso8601String(),
          s.domain.wire,
          s.profileRevision,
          s.environment.name,
          '"${s.renderer}"',
          i + 1,
          '"${t.target.meaning.replaceAll('"', "'")}"',
          ok(Slot.identity),
          ok(Slot.magnitude),
          ok(Slot.urgency),
          ok(Slot.confirmation),
          t.allCorrect ? '1' : '0',
          t.responseMs,
          t.replays,
        ].join(','),
      );
    }
  }
  return b.toString();
}
