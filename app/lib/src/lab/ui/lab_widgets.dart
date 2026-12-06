/// Small building blocks shared by the five HapticLang sections.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/playback_adapter.dart' show Renderer;
import '../../ui/theme/tokens.dart';
import '../app/sequence_player.dart';
import '../domain/semantic.dart';
import '../domain/sequence_adapter.dart';

String pct(double v) => '${(v * 100).round()}%';

String seconds(int ms) => '${(ms / 1000).toStringAsFixed(1)} s';

/// Single-choice chips for one slot's values.
class ValueChips extends StatelessWidget {
  const ValueChips({
    super.key,
    required this.values,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });

  final List<FieldValue> values;
  final FieldValue? selected;
  final ValueChanged<FieldValue> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: HlSpace.sm,
      runSpacing: HlSpace.sm,
      children: [
        for (final v in values)
          ChoiceChip(
            label: Text(v.label),
            selected: v == selected,
            onSelected: enabled ? (_) => onSelected(v) : null,
          ),
      ],
    );
  }
}

/// Small heading with optional trailing widget.
class LabHeading extends StatelessWidget {
  const LabHeading(
    this.text, {
    super.key,
    this.trailing,
    this.top = HlSpace.xl,
  });
  final String text;
  final Widget? trailing;

  /// Space above the heading.
  final double top;

  @override
  Widget build(BuildContext context) {
    final title = Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
    final trailing = this.trailing;
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: HlSpace.sm),
      // Side by side when both fit; otherwise the trailing widget moves
      // below the title (large text on narrow phones).
      child: trailing == null
          ? title
          : OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.start,
              overflowSpacing: HlSpace.xs,
              children: [title, trailing],
            ),
    );
  }
}

/// Bordered panel.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding ?? const EdgeInsets.all(HlSpace.lg),
    decoration: BoxDecoration(
      border: Border.all(color: HlColors.of(context).divider),
      borderRadius: BorderRadius.circular(HlSize.controlRadius),
    ),
    child: child,
  );
}

/// Softly filled stage behind a waveform drawing.
class Stage extends StatelessWidget {
  const Stage({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    return Container(
      padding: const EdgeInsets.all(HlSpace.lg),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.divider),
        borderRadius: BorderRadius.circular(HlSize.controlRadius),
      ),
      child: child,
    );
  }
}

/// Shows a failed or interrupted sequence with a recovery action.
class SequenceMessage extends StatelessWidget {
  const SequenceMessage({super.key, required this.player, this.onRetry});
  final SequencePlayer player;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final state = player.state;
    if (state is! SequenceStopped) return const SizedBox.shrink();
    final c = HlColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: HlSpace.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              state.failed ? state.reason : 'Playback stopped. ${state.reason}',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: c.danger),
            ),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

/// Primary feel/stop button bound to the player.
class FeelButton extends StatelessWidget {
  const FeelButton({
    super.key,
    required this.player,
    required this.renderer,
    required this.onFeel,
    this.label,
  });

  final SequencePlayer player;
  final Renderer renderer;
  final VoidCallback onFeel;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final busy = player.isBusy;
    return FilledButton.icon(
      onPressed: busy ? player.stop : onFeel,
      icon: Icon(
        busy
            ? Icons.stop
            : (renderer.vibrates ? Icons.vibration : Icons.play_arrow),
      ),
      label: Text(
        busy
            ? 'Stop'
            : (label ?? (renderer.vibrates ? 'Feel it' : 'Preview on screen')),
      ),
    );
  }
}

/// What each haptic dimension does on this phone.
class SupportTable extends StatelessWidget {
  const SupportTable({super.key, required this.request});
  final SequenceRequest request;

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(request.renderer.label, style: t.titleSmall),
        const SizedBox(height: HlSpace.sm),
        for (final r in request.report)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: HlSpace.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  switch (r.support) {
                    Support.native => Icons.check_circle,
                    Support.approximated => Icons.adjust,
                    Support.unavailable => Icons.remove_circle_outline,
                  },
                  size: 18,
                  color: switch (r.support) {
                    Support.native => c.accent,
                    Support.approximated => c.muted,
                    Support.unavailable => c.danger,
                  },
                ),
                const SizedBox(width: HlSpace.sm),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${r.dimension.label}: ${r.support.label}. ',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: r.detail),
                      ],
                    ),
                    style: t.bodySmall,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Horizontal accuracy bar with label and percentage.
class AccuracyBar extends StatelessWidget {
  const AccuracyBar({super.key, required this.label, required this.value});
  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    return Semantics(
      label: '$label ${pct(value)}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: HlSpace.xs),
        child: Row(
          children: [
            SizedBox(width: 110, child: Text(label)),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: value.clamp(0.0, 1.0),
                  minHeight: 10,
                  backgroundColor: c.divider,
                  color: value >= 0.8 ? c.accent : c.danger,
                ),
              ),
            ),
            const SizedBox(width: HlSpace.sm),
            SizedBox(
              width: 44,
              child: Text(
                pct(value),
                textAlign: TextAlign.end,
                style: const TextStyle(fontFeatures: tabularFigures),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
