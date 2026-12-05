/// History: results in everyday language, vibration tests and on-screen
/// practice kept apart.
library;

import 'package:material_ui/material_ui.dart';

import '../../app/profile_controller.dart';
import '../../domain/cue.dart';
import '../../domain/pace_profile.dart';
import '../../domain/study.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({
    super.key,
    required this.onStartTest,
    required this.onPractice,
  });

  final VoidCallback onStartTest;
  final VoidCallback onPractice;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.study, scope.profile]),
      builder: (context, _) {
        final latest = scope.study.latest;
        if (latest == null) return _Empty(onStartTest: onStartTest);
        return PageBody(
          children: [
            if (scope.study.problem case final p?) ...[
              Text(p, style: TextStyle(color: HlColors.of(context).danger)),
              const SizedBox(height: HlSpace.md),
            ],
            _Latest(block: latest),
            _SuggestionRow(block: latest, onPractice: onPractice),
            const SizedBox(height: HlSpace.xl),
            const Divider(),
            const SizedBox(height: HlSpace.lg),
            _BlockList(
              title: 'Vibration tests',
              blocks: scope.study.historyFor(StudyMode.vibration),
            ),
            const SizedBox(height: HlSpace.xl),
            _BlockList(
              title: 'On-screen practice',
              blocks: scope.study.historyFor(StudyMode.screenPractice),
            ),
            const SizedBox(height: HlSpace.xl),
            FilledButton(
              onPressed: onStartTest,
              child: const Text('Take another test'),
            ),
          ],
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onStartTest});
  final VoidCallback onStartTest;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return PageBody(
      children: [
        const SizedBox(height: HlSpace.xl),
        Semantics(
          header: true,
          child: Text(
            'Your first test will appear here.',
            style: t.headlineSmall,
          ),
        ),
        const SizedBox(height: HlSpace.sm),
        Muted(
          'The test plays eight cues and shows how many you recognized. '
          'Results stay on this phone.',
          style: t.bodyLarge,
        ),
        const SizedBox(height: HlSpace.xl),
        FilledButton(onPressed: onStartTest, child: const Text('Start a test')),
      ],
    );
  }
}

String _date(DateTime d) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final l = d.toLocal();
  final hh = l.hour.toString().padLeft(2, '0');
  final mm = l.minute.toString().padLeft(2, '0');
  return '${l.day} ${months[l.month - 1]}, $hh:$mm';
}

/// Neutral wording that fits both vibration tests and on-screen practice,
/// e.g. "Turn right soon was answered as turn left soon · 2 times".
String mixUpLine(Cue played, Cue answered, int count) =>
    '${played.meaning} was answered as ${answered.meaning.toLowerCase()}'
    ' · $count ${count == 1 ? 'time' : 'times'}';

String _conditions(StudyBlock b) {
  final p = b.conditions.profile;
  return '${b.conditions.renderer.label} · ${p.pace.label} spacing · '
      '${p.context.label}';
}

class _Latest extends StatelessWidget {
  const _Latest({required this.block});
  final StudyBlock block;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = HlColors.of(context);
    final s = block.score;
    final complete = block.completion == BlockCompletion.complete;
    Widget line(String text) => Padding(
      padding: const EdgeInsets.only(top: HlSpace.xs),
      child: Text(
        text,
        style: t.bodyLarge?.copyWith(fontFeatures: tabularFigures),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Latest ${block.conditions.mode.label.toLowerCase()}',
              style: t.titleMedium),
        ),
        Muted(_date(block.startedAt), style: t.bodySmall),
        const SizedBox(height: HlSpace.md),
        Text(
          'Both answers correct ${s.both} of ${s.scored}',
          style: t.titleLarge?.copyWith(fontFeatures: tabularFigures),
        ),
        line('Direction ${s.direction} of ${s.scored}'),
        line('Timing ${s.urgency} of ${s.scored}'),
        if (s.unscored > 0)
          line(
            'Not counted: ${s.unscored} interrupted '
            '${s.unscored == 1 ? 'cue' : 'cues'}',
          ),
        if (!complete)
          Padding(
            padding: const EdgeInsets.only(top: HlSpace.xs),
            child: Text(
              'Incomplete. The test ended early.',
              style: t.bodyLarge?.copyWith(color: c.danger),
            ),
          ),
        const SizedBox(height: HlSpace.sm),
        Muted(_conditions(block), style: t.bodySmall),
        if (s.mixUps.isNotEmpty) ...[
          const SizedBox(height: HlSpace.lg),
          Text('Mix-ups', style: t.titleSmall),
          for (final m in s.mixUps)
            line(
              mixUpLine(m.played, m.answered, m.count),
            ),
        ],
      ],
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.block, required this.onPractice});
  final StudyBlock block;
  final VoidCallback onPractice;

  @override
  Widget build(BuildContext context) {
    final suggestion = suggestFor(block);
    if (suggestion == null) return const SizedBox.shrink();
    final profile = AppScope.of(context).profile;
    final (text, action, onTap) = switch (suggestion) {
      Suggestion.trySpacedPace => (
        'Several answers were mixed up. Spaced pulses make every pulse and '
            'pause longer.',
        'Use spaced pulses',
        () => fireAndForget(profile.setPace(Pace.spaced)),
      ),
      Suggestion.practiceDirection => (
        'Left and right were mixed up. Compare them in Practice.',
        'Practice direction',
        onPractice,
      ),
      Suggestion.practiceUrgency => (
        'Soon and now were mixed up. Compare one tap and two in Practice.',
        'Practice timing',
        onPractice,
      ),
    };
    final alreadySpaced =
        suggestion == Suggestion.trySpacedPace &&
        profile.profile.pace == Pace.spaced;
    return Padding(
      padding: const EdgeInsets.only(top: HlSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Muted(text),
          TextButton(
            onPressed: alreadySpaced ? null : onTap,
            child: Text(alreadySpaced ? 'Spaced pulses are on' : action),
          ),
        ],
      ),
    );
  }
}

class _BlockList extends StatelessWidget {
  const _BlockList({required this.title, required this.blocks});
  final String title;
  final List<StudyBlock> blocks;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(title),
        if (blocks.isEmpty)
          const Muted('None yet.')
        else
          for (final b in blocks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: HlSpace.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(_date(b.startedAt), style: t.bodyMedium),
                  ),
                  const SizedBox(width: HlSpace.md),
                  Flexible(
                    child: Text(
                      '${b.score.both} of ${b.score.scored} both correct'
                      '${b.completion == BlockCompletion.complete ? '' : ' · incomplete'}',
                      style: t.bodyMedium?.copyWith(
                        fontFeatures: tabularFigures,
                      ),
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
