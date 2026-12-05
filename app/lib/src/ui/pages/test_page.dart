/// Test: an eight-cue blind recognition block, one instruction at a time.
///
/// No hints are shown or announced before the block ends: the cue's name,
/// rhythm description and correctness never appear in the widget tree or
/// semantics during vibration trials.
library;

import 'package:material_ui/material_ui.dart';

import '../../app/profile_controller.dart';
import '../../domain/cue.dart';
import '../../domain/study.dart';
import '../../domain/timing_plan.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import '../widgets/pulse_timeline.dart';

class TestPage extends StatefulWidget {
  const TestPage({
    super.key,
    required this.onOpenSettings,
    required this.onOpenHistory,
  });

  final VoidCallback onOpenSettings;
  final VoidCallback onOpenHistory;

  @override
  State<TestPage> createState() => _TestPageState();
}

class _TestPageState extends State<TestPage> {
  /// Block started from this screen; its summary shows when it ends.
  String? _sessionBlockId;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        scope.study,
        scope.playback,
        scope.profile,
      ]),
      builder: (context, _) {
        final active = scope.study.active;
        if (active != null) {
          return _TrialView(
            key: ValueKey('${active.id}:${active.current?.index}'),
            block: active,
          );
        }
        final latest = scope.study.latest;
        if (latest != null && latest.id == _sessionBlockId) {
          return _Finished(
            block: latest,
            onHistory: widget.onOpenHistory,
            onDone: () => setState(() => _sessionBlockId = null),
          );
        }
        return _Intro(
          onOpenSettings: widget.onOpenSettings,
          onStart: () {
            final profile = scope.profile.profile;
            final renderer = scope.playback
                .prepare(Cue.all.first, profile)
                .renderer;
            scope.study.start(profile, renderer);
            setState(() => _sessionBlockId = scope.study.active?.id);
          },
        );
      },
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.onOpenSettings, required this.onStart});

  final VoidCallback onOpenSettings;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final profile = scope.profile.profile;
    final caps = scope.playback.capabilities;
    final vibrates = caps.canVibrate;
    final needsComfortCheck = vibrates && !profile.sampleConfirmed;

    return PageBody(
      children: [
        Semantics(
          header: true,
          child: Text('Recognition test', style: t.headlineSmall),
        ),
        const SizedBox(height: HlSpace.sm),
        Muted(
          vibrates
              ? 'You’ll feel eight cues. After each one, choose the '
                    'direction and timing.'
              : 'This phone can’t vibrate, so this round shows each rhythm '
                    'on screen. It’s saved as practice, separate from '
                    'vibration tests.',
          style: t.bodyLarge,
        ),
        const SizedBox(height: HlSpace.lg),
        Muted(
          'Your pace stays the same for all eight cues: '
          '${profile.pace.label} spacing, '
          '${profile.context.label.toLowerCase()}.',
        ),
        const SizedBox(height: HlSpace.xl),
        if (needsComfortCheck) ...[
          Muted(
            'First, play a sample and check that it feels clear and '
            'comfortable.',
          ),
          const SizedBox(height: HlSpace.md),
          FilledButton(
            onPressed: onOpenSettings,
            child: const Text('Check comfort'),
          ),
        ] else
          FilledButton(
            onPressed: scope.playback.capabilitiesLoaded ? onStart : null,
            child: Text(vibrates ? 'Start test' : 'Start practice round'),
          ),
        const SizedBox(height: HlSpace.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: onOpenSettings,
            child: const Text('Change spacing or placement'),
          ),
        ),
      ],
    );
  }
}

enum _Step { direction, urgency }

class _TrialView extends StatefulWidget {
  const _TrialView({super.key, required this.block});
  final StudyBlock block;

  @override
  State<_TrialView> createState() => _TrialViewState();
}

class _TrialViewState extends State<_TrialView> {
  _Step _step = _Step.direction;
  Direction? _direction;

  Future<void> _endTest() async {
    final study = AppScope.of(context).study;
    final ok = await confirm(
      context,
      title: 'End this test?',
      body: 'Answers so far are kept and the test is marked incomplete.',
      action: 'End test',
    );
    if (!ok || !mounted) return;
    AppScope.of(context).playback.stop();
    study.stop();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final block = widget.block;
    final trial = block.current;
    if (trial == null) return const SizedBox.shrink();
    final vibration = block.conditions.mode == StudyMode.vibration;

    final body = switch (trial.status) {
      TrialStatus.pending => _playStep(context, trial, vibration),
      TrialStatus.presenting => _presentingStep(context, trial, vibration),
      TrialStatus.awaitingAnswer => _answerStep(context, trial),
      _ => const SizedBox.shrink(),
    };

    return PageBody(
      children: [
        Text(
          'Cue ${block.position} of ${block.scoredSlots}',
          style: t.titleSmall?.copyWith(
            color: HlColors.of(context).muted,
            fontFeatures: tabularFigures,
          ),
        ),
        const SizedBox(height: HlSpace.md),
        body,
        const SizedBox(height: HlSpace.xxl),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: trial.status == TrialStatus.presenting ? null : _endTest,
            child: const Text('End test'),
          ),
        ),
        if (scope.study.problem case final p?) Muted(p),
      ],
    );
  }

  Widget _playStep(BuildContext context, Trial trial, bool vibration) {
    final scope = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            vibration
                ? 'Hold the phone, then play the cue.'
                : 'Watch the screen, then play the cue.',
            style: t.headlineSmall,
          ),
        ),
        if (trial.isReplacement) ...[
          const SizedBox(height: HlSpace.sm),
          const Muted('Playback stopped. Try this cue again.'),
        ],
        const SizedBox(height: HlSpace.xl),
        FilledButton.icon(
          onPressed: () =>
              fireAndForget(scope.study.presentCurrent(scope.playback)),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Play cue'),
        ),
      ],
    );
  }

  Widget _presentingStep(BuildContext context, Trial trial, bool vibration) {
    final scope = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final block = widget.block;
    final spec = TimingSpec.forProfile(block.conditions.profile);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            vibration ? 'Feel the cue…' : 'Watch the rhythm…',
            style: t.headlineSmall,
          ),
        ),
        const SizedBox(height: HlSpace.xl),
        if (!vibration)
          // On-screen practice: the rhythm is the presentation. No legend,
          // and the announced label withholds the answer.
          RhythmView(
            plan: encodeCue(trial.cue, spec),
            scaleMs: longestCueMs(spec),
            playToken: scope.study.openToken,
            showLegend: false,
            semanticsLabel: 'Rhythm playing',
          ),
        const SizedBox(height: HlSpace.xl),
        const FilledButton(onPressed: null, child: Text('Playing')),
      ],
    );
  }

  Widget _answerStep(BuildContext context, Trial trial) {
    final scope = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final token = trial.presentationId;

    Widget choice(String label, VoidCallback onTap) => Expanded(
      child: SizedBox(
        height: 64,
        child: OutlinedButton(onPressed: onTap, child: Text(label)),
      ),
    );

    if (_step == _Step.direction) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Which way?', style: t.headlineSmall),
          ),
          const SizedBox(height: HlSpace.xl),
          Row(
            children: [
              for (final (i, d) in Direction.values.indexed) ...[
                if (i > 0) const SizedBox(width: HlSpace.md),
                choice(
                  d.label,
                  () => setState(() {
                    _direction = d;
                    _step = _Step.urgency;
                  }),
                ),
              ],
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('How soon?', style: t.headlineSmall),
        ),
        const SizedBox(height: HlSpace.xl),
        Row(
          children: [
            for (final (i, u) in Urgency.values.indexed) ...[
              if (i > 0) const SizedBox(width: HlSpace.md),
              choice(u.label, () {
                final d = _direction;
                if (d == null || token == null) return;
                scope.study.answer(token, Response(direction: d, urgency: u));
              }),
            ],
          ],
        ),
        const SizedBox(height: HlSpace.md),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => setState(() => _step = _Step.direction),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Change direction'),
          ),
        ),
      ],
    );
  }
}

class _Finished extends StatelessWidget {
  const _Finished({
    required this.block,
    required this.onHistory,
    required this.onDone,
  });

  final StudyBlock block;
  final VoidCallback onHistory;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = block.score;
    final complete = block.completion == BlockCompletion.complete;
    return PageBody(
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            complete ? 'Test complete' : 'Test ended early',
            style: t.headlineSmall,
          ),
        ),
        const SizedBox(height: HlSpace.md),
        Text(
          'Both answers correct ${s.both} of ${s.scored}',
          style: t.titleLarge?.copyWith(fontFeatures: tabularFigures),
        ),
        const SizedBox(height: HlSpace.xs),
        Muted(
          'Direction ${s.direction} of ${s.scored} · '
          'Timing ${s.urgency} of ${s.scored}',
        ),
        const SizedBox(height: HlSpace.xl),
        FilledButton(onPressed: onHistory, child: const Text('See details')),
        const SizedBox(height: HlSpace.sm),
        TextButton(onPressed: onDone, child: const Text('Done')),
      ],
    );
  }
}
