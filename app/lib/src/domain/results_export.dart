/// Deterministic, anonymized CSV export of finished blocks.
///
/// The same set of blocks always produces byte-identical output: rows are
/// ordered by start time, then block id, then trial index.
library;

import 'study.dart';

const List<String> csvHeader = [
  'block_id',
  'started_at_utc',
  'mode',
  'output',
  'pace',
  'carrying',
  'strength',
  'completion',
  'trial',
  'replacement',
  'status',
  'played_direction',
  'played_urgency',
  'answer_direction',
  'answer_urgency',
  'both_correct',
];

String exportCsv(Iterable<StudyBlock> blocks) {
  final ordered = blocks.toList()
    ..sort((a, b) {
      final t = a.startedAt.compareTo(b.startedAt);
      return t != 0 ? t : a.id.compareTo(b.id);
    });
  final lines = <String>[csvHeader.join(',')];
  for (final b in ordered) {
    final p = b.conditions.profile;
    final trials = b.trials.toList()
      ..sort((x, y) => x.index.compareTo(y.index));
    for (final t in trials) {
      lines.add(
        [
          b.id,
          b.startedAt.toUtc().toIso8601String(),
          b.conditions.mode.name,
          b.conditions.renderer.name,
          p.pace.name,
          p.context.name,
          p.strength.name,
          b.completion.name,
          '${t.index}',
          '${t.isReplacement}',
          t.status.name,
          t.cue.direction.wire,
          t.cue.urgency.wire,
          t.response?.direction.wire ?? '',
          t.response?.urgency.wire ?? '',
          t.status == TrialStatus.answered ? '${t.bothCorrect}' : '',
        ].map(_field).join(','),
      );
    }
  }
  return '${lines.join('\n')}\n';
}

/// All values are generated identifiers or enum names; quote defensively
/// anyway so the export stays valid if that ever changes.
String _field(String v) {
  if (!v.contains(RegExp(r'[",\n\r]'))) return v;
  return '"${v.replaceAll('"', '""')}"';
}
