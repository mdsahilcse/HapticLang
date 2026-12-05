/// Practice: the current cue, its rhythm, one play action, and the two
/// choices that make up a cue.
library;

import 'package:material_ui/material_ui.dart';

import '../../app/playback_controller.dart';
import '../../app/profile_controller.dart';
import '../../domain/cue.dart';
import '../../domain/device_capabilities.dart';
import '../../domain/playback_adapter.dart';
import '../../domain/timing_plan.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import '../widgets/pulse_timeline.dart';

class PracticePage extends StatelessWidget {
  const PracticePage({
    super.key,
    required this.cue,
    required this.onOpenSettings,
  });

  /// Current practice cue; owned by the shell so its menu can copy it.
  final ValueNotifier<Cue> cue;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([cue, scope.playback, scope.profile]),
      builder: (context, _) =>
          _PracticeBody(cue: cue, onOpenSettings: onOpenSettings),
    );
  }
}

class _PracticeBody extends StatelessWidget {
  const _PracticeBody({required this.cue, required this.onOpenSettings});

  final ValueNotifier<Cue> cue;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final playback = scope.playback;
    final profile = scope.profile.profile;
    final current = cue.value;
    final request = playback.prepare(current, profile);
    final spec = request.plan.spec;
    final scale = longestCueMs(spec);
    final t = Theme.of(context).textTheme;

    void play(Cue next, {bool onScreen = false}) {
      cue.value = next;
      playback.clearMessage();
      final req = onScreen
          ? playback.prepare(
              next,
              profile,
              caps: const DeviceCapabilities.none(),
            )
          : playback.prepare(next, profile);
      fireAndForget(playback.present(req).then((_) {}));
    }

    void select(Cue next) {
      if (playback.isBusy) playback.stop();
      playback.clearMessage();
      cue.value = next;
    }

    final state = playback.state;
    final busyHere = playback.activeCue == current;
    final playingToken = state is PlaybackPlaying && busyHere
        ? state.token
        : null;

    return PageBody(
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(current.meaning, style: t.headlineSmall),
        ),
        const SizedBox(height: HlSpace.xs),
        Muted(current.explanation, style: t.bodyLarge),
        const SizedBox(height: HlSpace.xl),
        RhythmView(plan: request.plan, scaleMs: scale, playToken: playingToken),
        const SizedBox(height: HlSpace.lg),
        _PlayButton(
          renderer: request.renderer,
          busy: playback.isBusy && busyHere,
          onPlay: () => play(current),
          onStop: playback.stop,
        ),
        const SizedBox(height: HlSpace.sm),
        Muted(outputLine(playback, profile), style: t.bodySmall),
        PlaybackMessage(
          state: state,
          onRetry: () => play(current),
          onShowOnScreen: () => play(current, onScreen: true),
        ),
        const SizedBox(height: HlSpace.xl),
        const SectionLabel('Direction'),
        SegmentedButton<Direction>(
          showSelectedIcon: false,
          segments: [
            for (final d in Direction.values)
              ButtonSegment(value: d, label: Text(d.label)),
          ],
          selected: {current.direction},
          onSelectionChanged: (s) =>
              select(current.copyWith(direction: s.single)),
        ),
        const SizedBox(height: HlSpace.lg),
        const SectionLabel('Timing'),
        SegmentedButton<Urgency>(
          showSelectedIcon: false,
          segments: [
            for (final u in Urgency.values)
              ButtonSegment(value: u, label: Text(u.label)),
          ],
          selected: {current.urgency},
          onSelectionChanged: (s) =>
              select(current.copyWith(urgency: s.single)),
        ),
        const SizedBox(height: HlSpace.xl),
        const Divider(),
        const SizedBox(height: HlSpace.lg),
        const SectionLabel('All four cues'),
        for (final c in Cue.all)
          _CueRow(
            cue: c,
            plan: encodeCue(c, spec),
            scaleMs: scale,
            selected: c == current,
            playing: playback.isBusy && playback.activeCue == c,
            playToken: state is PlaybackPlaying && playback.activeCue == c
                ? state.token
                : null,
            onSelect: () => select(c),
            onPlay: () => play(c),
          ),
        const SizedBox(height: HlSpace.md),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: onOpenSettings,
            icon: const Icon(Icons.tune),
            label: Text(
              '${profile.pace.label} spacing · ${profile.context.label}',
            ),
          ),
        ),
      ],
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({
    required this.renderer,
    required this.busy,
    required this.onPlay,
    required this.onStop,
  });

  final Renderer renderer;
  final bool busy;
  final VoidCallback onPlay;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    if (busy) {
      icon = Icons.stop_rounded;
    } else if (renderer.vibrates) {
      icon = Icons.vibration;
    } else {
      icon = Icons.play_arrow_rounded;
    }
    return FilledButton.icon(
      onPressed: busy ? onStop : onPlay,
      icon: Icon(icon),
      label: Text(busy ? 'Stop' : playLabel(renderer)),
    );
  }
}

class _CueRow extends StatelessWidget {
  const _CueRow({
    required this.cue,
    required this.plan,
    required this.scaleMs,
    required this.selected,
    required this.playing,
    required this.playToken,
    required this.onSelect,
    required this.onPlay,
  });

  final Cue cue;
  final TimingPlan plan;
  final int scaleMs;
  final bool selected;
  final bool playing;
  final int? playToken;
  final VoidCallback onSelect;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    final t = Theme.of(context).textTheme;
    return Semantics(
      selected: selected,
      child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(HlSize.controlRadius),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: HlSpace.sm),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cue.meaning,
                      style: t.bodyLarge?.copyWith(
                        color: selected ? c.accent : c.text,
                        fontWeight: selected ? FontWeight.w600 : null,
                      ),
                    ),
                    const SizedBox(height: HlSpace.xs),
                    RhythmView(
                      plan: plan,
                      scaleMs: scaleMs,
                      playToken: playToken,
                      showLegend: false,
                      height: 18,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: HlSpace.sm),
              IconButton(
                tooltip: playing ? 'Stop' : 'Play ${cue.meaning}',
                onPressed: onPlay,
                icon: Icon(
                  playing ? Icons.graphic_eq : Icons.play_circle_outline,
                  color: playing ? c.accent : c.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
