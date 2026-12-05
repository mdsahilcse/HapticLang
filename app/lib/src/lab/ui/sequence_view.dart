/// Drawing of a haptic sequence, made from the same segments used for
/// playback. Width = time, bar height = strength, bar colour = texture
/// (smooth → crisp). Groups are underlined and named in the legend.
library;

import 'package:material_ui/material_ui.dart';

import '../../ui/theme/tokens.dart';
import '../domain/grammar.dart';

class SequenceView extends StatefulWidget {
  const SequenceView({
    super.key,
    required this.sequence,
    this.scaleMs,
    this.playToken,
    this.height = 72,
    this.showLegend = true,
    this.semanticsLabel,
  });

  final HapticSequence sequence;

  /// Milliseconds represented by the full width. Defaults to the sequence.
  final int? scaleMs;

  /// Non-null while this sequence plays; a new value restarts the cursor.
  final int? playToken;
  final double height;
  final bool showLegend;

  /// Overrides the generated description (e.g. to withhold answers).
  final String? semanticsLabel;

  @override
  State<SequenceView> createState() => _SequenceViewState();
}

class _SequenceViewState extends State<SequenceView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _cursor = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(SequenceView old) {
    super.didUpdateWidget(old);
    if (old.playToken != widget.playToken) _sync();
  }

  void _sync() {
    if (widget.playToken == null) {
      _cursor
        ..stop()
        ..value = 0;
      return;
    }
    _cursor
      ..duration = Duration(milliseconds: widget.sequence.totalMs)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _cursor.dispose();
    super.dispose();
  }

  String _describe() {
    final s = widget.sequence;
    final secs = (s.totalMs / 1000).toStringAsFixed(1);
    return 'Haptic sequence: ${s.pulseCount} pulses over $secs seconds.';
  }

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    final roles = <GroupRole>[
      for (final r in GroupRole.values)
        if (widget.sequence.segments.any((s) => s.role == r)) r,
    ];
    final scale = widget.scaleMs ?? widget.sequence.totalMs;
    return Semantics(
      label: widget.semanticsLabel ?? _describe(),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: widget.height,
            child: AnimatedBuilder(
              animation: _cursor,
              builder: (context, _) => CustomPaint(
                painter: _SequencePainter(
                  sequence: widget.sequence,
                  scaleMs: scale < 1 ? 1 : scale,
                  colors: c,
                  cursor: widget.playToken == null ? null : _cursor.value,
                  showGroups: widget.showLegend,
                ),
              ),
            ),
          ),
          if (widget.showLegend && roles.isNotEmpty) ...[
            const SizedBox(height: HlSpace.sm),
            Wrap(
              spacing: HlSpace.md,
              runSpacing: HlSpace.xs,
              children: [
                for (final r in roles)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(width: 12, height: 3, color: _roleColor(r, c)),
                      const SizedBox(width: HlSpace.xs),
                      Flexible(
                        child: Text(
                          r.label,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                Text(
                  'Height = strength · colour = texture',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.muted),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

Color _roleColor(GroupRole r, HlColors c) => switch (r) {
  GroupRole.attention => c.danger,
  GroupRole.identity => c.pulse,
  GroupRole.magnitude => c.accent.withValues(alpha: 0.6),
  GroupRole.confirmation => c.text,
};

class _SequencePainter extends CustomPainter {
  _SequencePainter({
    required this.sequence,
    required this.scaleMs,
    required this.colors,
    required this.cursor,
    required this.showGroups,
  });

  final HapticSequence sequence;
  final int scaleMs;
  final HlColors colors;
  final double? cursor;
  final bool showGroups;

  @override
  void paint(Canvas canvas, Size size) {
    const groupLine = 6.0;
    final barArea = size.height - groupLine - 2;
    final base = Paint()
      ..color = colors.divider
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, barArea), Offset(size.width, barArea), base);
    var t = 0;
    for (final s in sequence.segments) {
      final x = t / scaleMs * size.width;
      final w = s.durationMs / scaleMs * size.width;
      if (s.on) {
        final h = barArea * (0.3 + 0.7 * s.strength);
        final color = Color.lerp(colors.pulse, colors.text, s.texture * 0.55)!;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, barArea - h, w < 1.5 ? 1.5 : w, h),
            const Radius.circular(2),
          ),
          Paint()..color = color,
        );
      }
      if (showGroups && s.role != null) {
        canvas.drawRect(
          Rect.fromLTWH(x, size.height - groupLine + 2, w, 3),
          Paint()..color = _roleColor(s.role!, colors),
        );
      }
      t += s.durationMs;
    }
    final pos = cursor;
    if (pos != null) {
      final total = sequence.totalMs / scaleMs * size.width;
      final cx = pos * total;
      canvas.drawLine(
        Offset(cx, 0),
        Offset(cx, size.height),
        Paint()
          ..color = colors.accent
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_SequencePainter old) =>
      old.sequence != sequence ||
      old.scaleMs != scaleMs ||
      old.cursor != cursor ||
      old.colors != colors ||
      old.showGroups != showGroups;
}
