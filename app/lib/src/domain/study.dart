/// Recognition-study logic: balanced trial order, presentation-bound scoring,
/// unscored interruptions with same-cue retries, and strict serialization.
///
/// Pure Dart with an injectable random source for deterministic tests.
library;

import 'dart:math';

import 'cue.dart';
import 'pace_profile.dart';
import 'playback_adapter.dart';

/// Each scored block has two trials per navigation combination.
const int trialsPerCombination = 2;

/// Retries after interrupted or failed presentations. Past this the block
/// finishes as incomplete.
const int maxReplacements = 4;

/// Vibration results and on-screen practice are recorded separately.
enum StudyMode {
  vibration('Vibration test'),
  screenPractice('On-screen practice');

  const StudyMode(this.label);
  final String label;
}

enum TrialStatus { pending, presenting, awaitingAnswer, answered, unscored }

final class Response {
  const Response({required this.direction, required this.urgency});
  final Direction direction;
  final Urgency urgency;

  Cue get asCue => Cue(direction: direction, urgency: urgency);
}

final class Trial {
  const Trial({
    required this.index,
    required this.cue,
    this.status = TrialStatus.pending,
    this.response,
    this.isReplacement = false,
    this.presentationId,
  });

  final int index;
  final Cue cue;
  final TrialStatus status;
  final Response? response;
  final bool isReplacement;

  /// Token of the presentation this trial is bound to.
  final int? presentationId;

  bool get directionCorrect => response?.direction == cue.direction;
  bool get urgencyCorrect => response?.urgency == cue.urgency;
  bool get bothCorrect => directionCorrect && urgencyCorrect;

  Trial _with({
    TrialStatus? status,
    Response? response,
    int? presentationId,
  }) => Trial(
    index: index,
    cue: cue,
    status: status ?? this.status,
    response: response ?? this.response,
    isReplacement: isReplacement,
    presentationId: presentationId ?? this.presentationId,
  );
}

enum BlockCompletion { inProgress, complete, incomplete }

/// Settings frozen for the whole block.
final class BlockConditions {
  const BlockConditions({
    required this.mode,
    required this.profile,
    required this.renderer,
  });

  final StudyMode mode;
  final UserProfile profile;

  /// Renderer chosen at block start; every presentation must use it.
  final Renderer renderer;
}

/// One scored block. Immutable: every operation returns a new block.
/// Operations that do not apply return the same instance.
final class StudyBlock {
  StudyBlock._({
    required this.id,
    required this.startedAt,
    required this.conditions,
    required List<Trial> trials,
    required this.completion,
    required this.replacements,
    required this.nextPresentationId,
  }) : trials = List.unmodifiable(trials);

  /// Starts a block with 8 shuffled trials (2 of each combination).
  factory StudyBlock.start({
    required String id,
    required DateTime startedAt,
    required BlockConditions conditions,
    Random? random,
  }) {
    final cues = [
      for (var i = 0; i < trialsPerCombination; i++) ...Cue.all,
    ]..shuffle(random ?? Random());
    return StudyBlock._(
      id: id,
      startedAt: startedAt,
      conditions: conditions,
      trials: [
        for (var i = 0; i < cues.length; i++) Trial(index: i, cue: cues[i]),
      ],
      completion: BlockCompletion.inProgress,
      replacements: 0,
      nextPresentationId: 1,
    );
  }

  final String id;
  final DateTime startedAt;
  final BlockConditions conditions;
  final List<Trial> trials;
  final BlockCompletion completion;
  final int replacements;
  final int nextPresentationId;

  bool get isFinished => completion != BlockCompletion.inProgress;

  /// The trial currently being presented, answered, or next in line.
  Trial? get current =>
      trials
          .where(
            (t) =>
                t.status == TrialStatus.presenting ||
                t.status == TrialStatus.awaitingAnswer,
          )
          .firstOrNull ??
      trials.where((t) => t.status == TrialStatus.pending).firstOrNull;

  /// 1-based position among the scored slots (replacements don't add slots).
  int get position {
    final done = trials
        .where((t) => t.status == TrialStatus.answered)
        .length;
    return (done + 1).clamp(1, scoredSlots);
  }

  int get scoredSlots => trialsPerCombination * Cue.all.length;

  bool get canReplace => replacements < maxReplacements;

  StudyBlock _copy({
    List<Trial>? trials,
    BlockCompletion? completion,
    int? replacements,
    int? nextPresentationId,
  }) {
    final next = trials ?? this.trials;
    final open = next.any(
      (t) =>
          t.status == TrialStatus.pending ||
          t.status == TrialStatus.presenting ||
          t.status == TrialStatus.awaitingAnswer,
    );
    return StudyBlock._(
      id: id,
      startedAt: startedAt,
      conditions: conditions,
      trials: next,
      completion:
          completion ?? (open ? this.completion : BlockCompletion.complete),
      replacements: replacements ?? this.replacements,
      nextPresentationId: nextPresentationId ?? this.nextPresentationId,
    );
  }

  List<Trial> _replace(Trial t) => [
    for (final x in trials) x.index == t.index ? t : x,
  ];

  /// Claims the next pending trial for presentation. Returns the new block
  /// and the presentation token, or null if a presentation is already open
  /// or the block is finished.
  (StudyBlock, int)? beginPresentation() {
    if (isFinished) return null;
    final t = current;
    if (t == null || t.status != TrialStatus.pending) return null;
    final token = nextPresentationId;
    final next = _copy(
      trials: _replace(
        t._with(status: TrialStatus.presenting, presentationId: token),
      ),
      nextPresentationId: token + 1,
    );
    return (next, token);
  }

  Trial? _bound(int token, TrialStatus status) => trials
      .where((t) => t.presentationId == token && t.status == status)
      .firstOrNull;

  /// The presentation [token] finished playing; answers are now accepted.
  StudyBlock presentationCompleted(int token) {
    if (isFinished) return this;
    final t = _bound(token, TrialStatus.presenting);
    if (t == null) return this;
    return _copy(trials: _replace(t._with(status: TrialStatus.awaitingAnswer)));
  }

  /// The presentation [token] was interrupted or failed. The trial is
  /// unscored and the same cue is retried next; once retries run out the
  /// block finishes as incomplete.
  StudyBlock presentationFailed(int token) {
    if (isFinished) return this;
    final t = _bound(token, TrialStatus.presenting);
    if (t == null) return this;
    final marked = _replace(t._with(status: TrialStatus.unscored));
    if (!canReplace) {
      return _copy(trials: marked, completion: BlockCompletion.incomplete);
    }
    final at = marked.indexWhere((x) => x.index == t.index) + 1;
    final nextIndex = trials.map((x) => x.index).reduce(max) + 1;
    return _copy(
      trials: [
        ...marked.sublist(0, at),
        Trial(index: nextIndex, cue: t.cue, isReplacement: true),
        ...marked.sublist(at),
      ],
      replacements: replacements + 1,
    );
  }

  /// Records the answer for presentation [token]. Foreign, premature, late
  /// and duplicate answers are ignored (same instance returned).
  StudyBlock answer(int token, Response response) {
    if (isFinished) return this;
    final t = _bound(token, TrialStatus.awaitingAnswer);
    if (t == null) return this;
    return _copy(
      trials: _replace(
        t._with(status: TrialStatus.answered, response: response),
      ),
    );
  }

  /// User ends early: open trials become unscored, block incomplete.
  StudyBlock stop() {
    if (isFinished) return this;
    return _copy(
      trials: [
        for (final t in trials)
          t.status == TrialStatus.presenting ||
                  t.status == TrialStatus.awaitingAnswer
              ? t._with(status: TrialStatus.unscored)
              : t,
      ],
      completion: BlockCompletion.incomplete,
    );
  }

  StudyScore get score => StudyScore.of(trials);

  // ---- Serialization (finished blocks only) ----

  static const int formatVersion = 1;

  Map<String, Object?> toJson() => {
    'version': formatVersion,
    'id': id,
    'startedAt': startedAt.toUtc().toIso8601String(),
    'mode': conditions.mode.name,
    'renderer': conditions.renderer.name,
    'profile': conditions.profile.toJson(),
    'completion': completion.name,
    'replacements': replacements,
    'trials': [
      for (final t in trials)
        {
          'index': t.index,
          'direction': t.cue.direction.wire,
          'urgency': t.cue.urgency.wire,
          'status': t.status.name,
          'replacement': t.isReplacement,
          'answerDirection': t.response?.direction.wire,
          'answerUrgency': t.response?.urgency.wire,
        },
    ],
  };

  /// Strict parse. Throws [FormatException] on any malformed field.
  static StudyBlock fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) {
      throw const FormatException('Block must be an object.');
    }
    final version = raw['version'];
    if (version is! int || version != formatVersion) {
      throw FormatException('Unsupported block version: ${raw['version']}');
    }
    final id = _string(raw, 'id');
    final startedAt = DateTime.tryParse(_string(raw, 'startedAt'));
    if (startedAt == null) throw const FormatException('Bad startedAt.');
    final rawTrials = raw['trials'];
    if (rawTrials is! List || rawTrials.isEmpty || rawTrials.length > 64) {
      throw const FormatException('Bad trials.');
    }
    final replacements = raw['replacements'];
    if (replacements is! int ||
        replacements < 0 ||
        replacements > maxReplacements) {
      throw const FormatException('Bad replacements.');
    }
    final completion = _enum(BlockCompletion.values, raw['completion']);
    if (completion == BlockCompletion.inProgress) {
      throw const FormatException('Only finished blocks are stored.');
    }
    return StudyBlock._(
      id: id,
      startedAt: startedAt,
      conditions: BlockConditions(
        mode: _enum(StudyMode.values, raw['mode']),
        renderer: _enum(Renderer.values, raw['renderer']),
        profile: UserProfile.fromJson(raw['profile']),
      ),
      trials: [for (final t in rawTrials) _trialFromJson(t)],
      completion: completion,
      replacements: replacements,
      nextPresentationId: 0,
    );
  }

  static Trial _trialFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) {
      throw const FormatException('Trial must be an object.');
    }
    final index = raw['index'];
    if (index is! int || index < 0) throw const FormatException('Bad index.');
    final replacement = raw['replacement'];
    if (replacement is! bool) throw const FormatException('Bad replacement.');
    final status = _enum(TrialStatus.values, raw['status']);
    if (status != TrialStatus.answered && status != TrialStatus.unscored &&
        status != TrialStatus.pending) {
      throw const FormatException('Open trial in stored block.');
    }
    final cue = Cue(
      direction: _wire(Direction.values, raw['direction'], (d) => d.wire),
      urgency: _wire(Urgency.values, raw['urgency'], (u) => u.wire),
    );
    Response? response;
    if (status == TrialStatus.answered) {
      response = Response(
        direction: _wire(
          Direction.values,
          raw['answerDirection'],
          (d) => d.wire,
        ),
        urgency: _wire(Urgency.values, raw['answerUrgency'], (u) => u.wire),
      );
    }
    return Trial(
      index: index,
      cue: cue,
      status: status,
      response: response,
      isReplacement: replacement,
    );
  }

  static String _string(Map<String, Object?> raw, String key) {
    final v = raw[key];
    if (v is! String || v.isEmpty || v.length > 64) {
      throw FormatException('Bad $key.');
    }
    return v;
  }

  static T _enum<T extends Enum>(List<T> values, Object? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    throw FormatException('Unknown value: $name');
  }

  static T _wire<T>(List<T> values, Object? wire, String Function(T) key) {
    for (final v in values) {
      if (key(v) == wire) return v;
    }
    throw FormatException('Unknown value: $wire');
  }
}

/// One observed confusion between the cue played and the answer given.
typedef MixUp = ({Cue played, Cue answered, int count});

final class StudyScore {
  const StudyScore({
    required this.scored,
    required this.both,
    required this.direction,
    required this.urgency,
    required this.unscored,
    required this.mixUps,
  });

  factory StudyScore.of(List<Trial> trials) {
    final answered = trials.where((t) => t.status == TrialStatus.answered);
    final counts = <(Cue, Cue), int>{};
    for (final t in answered.where((t) => !t.bothCorrect)) {
      final key = (t.cue, t.response!.asCue);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final mixUps = [
      for (final e in counts.entries)
        (played: e.key.$1, answered: e.key.$2, count: e.value),
    ]..sort((a, b) => b.count.compareTo(a.count));
    return StudyScore(
      scored: answered.length,
      both: answered.where((t) => t.bothCorrect).length,
      direction: answered.where((t) => t.directionCorrect).length,
      urgency: answered.where((t) => t.urgencyCorrect).length,
      unscored: trials.where((t) => t.status == TrialStatus.unscored).length,
      mixUps: List.unmodifiable(mixUps),
    );
  }

  /// Denominator for all three accuracy figures.
  final int scored;
  final int both;
  final int direction;
  final int urgency;
  final int unscored;
  final List<MixUp> mixUps;

  int get directionMisses => scored - direction;
  int get urgencyMisses => scored - urgency;
}

/// A suggestion derived from mix-ups. The user decides whether to apply it.
enum Suggestion { trySpacedPace, practiceDirection, practiceUrgency }

/// Suggests a pace change or more practice when the same field is missed
/// at least twice in a block.
Suggestion? suggestFor(StudyBlock block) {
  final s = block.score;
  if (s.scored == 0) return null;
  const threshold = 2;
  final misses = s.directionMisses + s.urgencyMisses;
  if (misses >= threshold * 2 &&
      block.conditions.profile.pace == Pace.standard) {
    return Suggestion.trySpacedPace;
  }
  if (s.directionMisses >= threshold &&
      s.directionMisses >= s.urgencyMisses) {
    return Suggestion.practiceDirection;
  }
  if (s.urgencyMisses >= threshold) return Suggestion.practiceUrgency;
  return null;
}
