/// Insights: measured recognition accuracy, confusions, personalised
/// recommendations and a before/after comparison.
library;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../../../app/profile_controller.dart' show fireAndForget;
import '../../../ui/theme/tokens.dart';
import '../../../ui/widgets/common.dart';
import '../../app/lab_controller.dart';
import '../../domain/decode_session.dart';
import '../../domain/semantic.dart';
import '../lab_widgets.dart';

class InsightsPage extends StatelessWidget {
  const InsightsPage({super.key, this.onStartDecode});
  final VoidCallback? onStartDecode;

  @override
  Widget build(BuildContext context) {
    final lab = LabScope.of(context);
    return ListenableBuilder(
      listenable: lab,
      builder: (context, _) => _body(context, lab),
    );
  }

  Widget _body(BuildContext context, LabController lab) {
    final t = Theme.of(context).textTheme;
    final sessions = lab.sessions;
    if (sessions.isEmpty) {
      return PageBody(
        children: [
          Text('Insights', style: t.headlineSmall),
          const SizedBox(height: HlSpace.sm),
          const Muted(
            'No decode sessions yet. Run a blind session to measure how '
            'well you recognise messages by touch.',
          ),
          const SizedBox(height: HlSpace.lg),
          FilledButton(
            onPressed: onStartDecode,
            child: const Text('Start decoding'),
          ),
        ],
      );
    }
    final last = sessions.last;
    final recs = recommend(last);
    final compare = beforeAfter(sessions);
    final confusions = last.confusions.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return PageBody(
      children: [
        Text('Insights', style: t.headlineSmall),
        const SizedBox(height: HlSpace.sm),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Latest session', style: t.titleSmall),
              const SizedBox(height: HlSpace.xs),
              Text(
                pct(last.messageAccuracy),
                style: t.displaySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: tabularFigures,
                ),
              ),
              Text('of messages decoded completely', style: t.bodyMedium),
              const SizedBox(height: HlSpace.xs),
              Muted(
                '${last.domain.label} · ${last.trials.length} messages · '
                '${last.renderer} · ${last.environment.label} · profile '
                'revision ${last.profileRevision} · field accuracy '
                '${pct(last.fieldAccuracy)} · mean answer '
                '${seconds(last.meanResponseMs.round())}',
              ),
              const SizedBox(height: HlSpace.md),
              for (final slot in Slot.values)
                AccuracyBar(
                  label: slot.title(last.domain),
                  value: last.accuracy(slot),
                ),
            ],
          ),
        ),
        if (compare != null) ...[
          const LabHeading('Before vs after personalisation'),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _CompareRow(
                  label: 'Whole message',
                  before: compare.before.messageAccuracy,
                  after: compare.after.messageAccuracy,
                ),
                for (final slot in Slot.values)
                  _CompareRow(
                    label: slot.title(compare.after.domain),
                    before: compare.before.accuracy(slot),
                    after: compare.after.accuracy(slot),
                  ),
                const SizedBox(height: HlSpace.xs),
                Muted(
                  'Revision ${compare.before.profileRevision} '
                  '(${compare.before.trials.length} messages) vs revision '
                  '${compare.after.profileRevision} '
                  '(${compare.after.trials.length} messages). Small '
                  'sessions vary a lot; repeat to confirm.',
                ),
              ],
            ),
          ),
        ],
        const LabHeading('Recommendations'),
        if (recs.isEmpty)
          Muted(
            last.trials.length < 4
                ? 'Run at least 4 messages to get recommendations.'
                : 'Every field is at 80% or better. No change needed.',
          )
        else
          for (final r in recs)
            Padding(
              padding: const EdgeInsets.only(bottom: HlSpace.sm),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(r.title, style: t.titleSmall),
                    const SizedBox(height: HlSpace.xs),
                    Text(r.reason, style: t.bodySmall),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          fireAndForget(lab.saveProfile(r.apply(lab.profile)));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Profile updated. Run another session to '
                                'compare.',
                              ),
                            ),
                          );
                        },
                        child: const Text('Apply'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        if (confusions.isNotEmpty) ...[
          const LabHeading('Most common mix-ups'),
          for (final e in confusions.take(5))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: HlSpace.xs),
              child: Text(
                '${e.key.$1.title(last.domain)}: '
                '${_label(last.domain, e.key.$1, e.key.$2)} answered as '
                '${_label(last.domain, e.key.$1, e.key.$3)} · ${e.value}×',
              ),
            ),
        ],
        const LabHeading('History'),
        for (final s in sessions.reversed.take(10))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: HlSpace.xs),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_date(s.startedAt)} · ${s.domain.label} · '
                    '${s.felt ? 'felt' : 'on screen'} · rev '
                    '${s.profileRevision}',
                    style: t.bodySmall,
                  ),
                ),
                Text(
                  pct(s.messageAccuracy),
                  style: t.bodyMedium?.copyWith(fontFeatures: tabularFigures),
                ),
              ],
            ),
          ),
        const SizedBox(height: HlSpace.lg),
        Wrap(
          spacing: HlSpace.sm,
          runSpacing: HlSpace.sm,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: sessionsCsv(lab.sessions)),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Results copied as CSV.')),
                  );
                }
              },
              icon: const Icon(Icons.table_chart_outlined),
              label: const Text('Copy CSV'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await confirm(
                  context,
                  title: 'Delete decode history?',
                  body: 'All decode sessions on this phone will be removed.',
                  action: 'Delete',
                );
                if (ok) await lab.clearSessions();
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Clear history'),
            ),
          ],
        ),
      ],
    );
  }

  static String _label(MessageDomain d, Slot s, String wire) =>
      valueByWire(d, s, wire)?.label ?? wire;

  static String _date(DateTime d) {
    final l = d.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} '
        '${two(l.hour)}:${two(l.minute)}';
  }
}

class _CompareRow extends StatelessWidget {
  const _CompareRow({
    required this.label,
    required this.before,
    required this.after,
  });
  final String label;
  final double before;
  final double after;

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    final delta = ((after - before) * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: HlSpace.xs),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            '${pct(before)} → ${pct(after)}',
            style: const TextStyle(fontFeatures: tabularFigures),
          ),
          const SizedBox(width: HlSpace.sm),
          SizedBox(
            width: 52,
            child: Text(
              '${delta >= 0 ? '+' : ''}$delta',
              textAlign: TextAlign.end,
              style: TextStyle(
                color: delta >= 0 ? c.accent : c.danger,
                fontWeight: FontWeight.w600,
                fontFeatures: tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
