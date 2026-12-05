/// The rhythm drawing, made from the same [TimingPlan] used for playback.
///
/// Pulse widths are proportional to duration on a shared time scale
/// ([scaleMs]) so cues at the same width and profile line up. Text never
/// goes inside the drawing; the legend sits below and wraps at large sizes.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/timing_plan.dart';
import '../theme/tokens.dart';

class RhythmView extends StatefulWidget {
  const RhythmView({
    super.key,
    required this.plan,
    required this.scaleMs,
    this.playToken,
    this.showLegend = true,
    this.height = 56,
    this.semanticsLabel,
  });

  final TimingPlan plan;

  /// Milliseconds represented by the full width (shared across cues).
  final int scaleMs;

  /// Non-null while this plan plays; a new value restarts the cursor.
  final int? playToken;
  final bool showLegend;
  final double height;

  /// Overrides the generated description (e.g. to withhold answers).
  final String? semanticsLabel;

  @override
  State<RhythmView> createState() => _RhythmViewState();
}

class _RhythmViewState extends State<RhythmView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _cursor = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _sync(null);
  }

  @override
  void didUpdateWidget(RhythmView old) {
    super.didUpdateWidget(old);
    if (old.playToken != widget.playToken) _sync(old.playToken);
  }

  void _sync(int? previous) {
    final token = widget.playToken;
    if (token == null) {
      _cursor
        ..stop()
        ..value = 0;
    } else if (token != previous) {
      _cursor.duration = Duration(milliseconds: widget.plan.totalMs);
      _cursor.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _cursor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final playing = widget.playToken != null;
    final fraction = widget.plan.totalMs / widget.scaleMs;

    final drawing = SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _cursor,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _RhythmPainter(
            plan: widget.plan,
            scaleMs: widget.scaleMs,
            colors: c,
            cursor: playing && !reduceMotion ? _cursor.value : null,
          ),
        ),
      ),
    );

    return Semantics(
      label: widget.semanticsLabel ?? describeRhythm(widget.plan),
      container: true,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            drawing,
            if (widget.showLegend) ...[
              const SizedBox(height: HlSpace.xs),
              _TimeRow(
                cursor: _cursor,
                totalMs: widget.plan.totalMs,
                playing: playing,
                widthFraction: fraction,
              ),
              const SizedBox(height: HlSpace.sm),
              _Legend(plan: widget.plan),
            ],
          ],
        ),
      ),
    );
  }
}

String _seconds(num ms) => '${(ms / 1000).toStringAsFixed(1)} s';

/// Accessible description, e.g. "Short, long, pause, two short taps.
/// 1.3 seconds."
String describeRhythm(TimingPlan plan) {
  String pulses(CueGroup g) => plan.segments
      .where((s) => s.on && s.group == g)
      .map((s) => s.durationMs == plan.spec.longMs ? 'long' : 'short')
      .join(', ');
  final urgencyTaps = plan.segments
      .where((s) => s.on && s.group == CueGroup.urgency)
      .length;
  return '${_capitalize(pulses(CueGroup.direction))}, pause, '
      '${urgencyTaps == 1 ? 'one short tap' : 'two short taps'}. '
      '${(plan.totalMs / 1000).toStringAsFixed(1)} seconds.';
}

String _capitalize(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

class _TimeRow extends StatelessWidget {
  const _TimeRow({
    required this.cursor,
    required this.totalMs,
    required this.playing,
    required this.widthFraction,
  });

  final Animation<double> cursor;
  final int totalMs;
  final bool playing;
  final double widthFraction;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: HlColors.of(context).muted,
      fontFeatures: tabularFigures,
    );
    // The end label's right edge sits exactly where the last pulse ends
    // (the plan always ends with a pulse), on the same shared scale as the
    // drawing. It may extend left but never past the drawing's right edge.
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final spanEnd = width * widthFraction.clamp(0.0, 1.0);
        return AnimatedBuilder(
          animation: cursor,
          builder: (context, _) {
            final end = Text(
              playing
                  ? '${_seconds(cursor.value * totalMs)} of '
                        '${_seconds(totalMs)}'
                  : _seconds(totalMs),
              key: const ValueKey('rhythm-end-time'),
              style: style,
              textAlign: TextAlign.end,
              maxLines: 1,
              softWrap: false,
            );
            return SizedBox(
              width: width,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Invisible full-height row keeps the Stack's height.
                  Opacity(opacity: 0, child: Text('0', style: style)),
                  Positioned(
                    right: width - spanEnd,
                    top: 0,
                    child: end,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.plan});
  final TimingPlan plan;

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: c.muted,
    );
    final direction = plan.segments
        .where((s) => s.on && s.group == CueGroup.direction)
        .map((s) => s.durationMs == plan.spec.longMs ? 'long' : 'short')
        .join(', ');
    final taps = plan.segments
        .where((s) => s.on && s.group == CueGroup.urgency)
        .length;
    Widget item(String text) => Text(text, style: style);
    return Wrap(
      spacing: HlSpace.lg,
      runSpacing: HlSpace.xs,
      children: [
        item('Direction: $direction'),
        item('Pause ${_seconds(plan.spec.gapOutMs)}'),
        item('Timing: ${taps == 1 ? 'one tap' : 'two taps'}'),
      ],
    );
  }
}

class _RhythmPainter extends CustomPainter {
  _RhythmPainter({
    required this.plan,
    required this.scaleMs,
    required this.colors,
    required this.cursor,
  });

  final TimingPlan plan;
  final int scaleMs;
  final HlColors colors;

  /// 0..1 progress through the cue, or null when not animating.
  final double? cursor;

  static const double _pulseHeightFactor = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    final pxPerMs = size.width / scaleMs;
    final midY = size.height / 2;
    final pulseH = size.height * _pulseHeightFactor;
    final cursorMs = switch (cursor) {
      final v? => v * plan.totalMs,
      null => null,
    };

    // Baseline across the cue only.
    canvas.drawRect(
      Rect.fromLTWH(0, midY - 0.5, plan.totalMs * pxPerMs, 1),
      Paint()..color = colors.divider,
    );

    var t = 0;
    for (final s in plan.segments) {
      final x = t * pxPerMs;
      final w = s.durationMs * pxPerMs;
      if (s.on) {
        final reached = cursorMs == null || cursorMs >= t;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, midY - pulseH / 2, w, pulseH),
            const Radius.circular(3),
          ),
          Paint()
            ..color = reached
                ? colors.pulse
                : colors.pulse.withValues(alpha: 0.3),
        );
      } else if (s.group == CueGroup.pause) {
        // Visible pause: small end ticks either side of the gap.
        final tick = Paint()
          ..color = colors.muted
          ..strokeWidth = 1;
        final y0 = midY + pulseH / 2 + 3;
        canvas
          ..drawLine(Offset(x + 3, y0), Offset(x + w - 3, y0), tick)
          ..drawLine(Offset(x + 3, y0 - 3), Offset(x + 3, y0 + 3), tick)
          ..drawLine(Offset(x + w - 3, y0 - 3), Offset(x + w - 3, y0 + 3), tick);
      }
      t += s.durationMs;
    }

    if (cursorMs != null) {
      canvas.drawRect(
        Rect.fromLTWH(cursorMs * pxPerMs - 1, 0, 2, size.height),
        Paint()..color = colors.text,
      );
    }
  }

  @override
  bool shouldRepaint(_RhythmPainter old) =>
      old.plan != plan ||
      old.scaleMs != scaleMs ||
      old.colors != colors ||
      old.cursor != cursor;
}
