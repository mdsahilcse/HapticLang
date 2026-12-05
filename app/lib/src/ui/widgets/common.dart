/// Small shared building blocks used across pages.
library;

import 'package:material_ui/material_ui.dart';

import '../../app/playback_controller.dart';
import '../../domain/pace_profile.dart';
import '../../domain/playback_adapter.dart';
import '../theme/tokens.dart';

/// Scrollable page body with phone margins and a tablet width cap.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        HlSpace.page,
        HlSpace.sm,
        HlSpace.page,
        HlSpace.xxl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: HlSize.contentMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// Small sentence-case label above a control group.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: HlSpace.sm),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    ),
  );
}

/// Muted supporting text.
class Muted extends StatelessWidget {
  const Muted(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: (style ?? Theme.of(context).textTheme.bodyMedium)?.copyWith(
      color: HlColors.of(context).muted,
    ),
  );
}

/// Everyday description of the output this phone will use.
String outputLine(
  PlaybackController playback,
  UserProfile profile,
) {
  if (!playback.capabilitiesLoaded) return 'Checking vibration…';
  final caps = playback.capabilities;
  if (!caps.canVibrate) {
    return 'This phone can show the rhythm on screen.';
  }
  final strength = caps.amplitudeControl
      ? profile.strength.boosted(profile.context.strengthBoost).label
      : 'Fixed strength';
  return 'Vibration · $strength · ${profile.context.label}';
}

/// Shows an interrupted or failed playback with a recovery action.
class PlaybackMessage extends StatelessWidget {
  const PlaybackMessage({
    super.key,
    required this.state,
    required this.onRetry,
    this.onShowOnScreen,
  });

  final PlaybackState state;
  final VoidCallback onRetry;

  /// Offered when vibration failed: play the same cue on screen instead.
  final VoidCallback? onShowOnScreen;

  @override
  Widget build(BuildContext context) {
    final message = switch (state) {
      PlaybackFailed(:final message) => message,
      PlaybackInterrupted() => 'Playback stopped. Try this cue again.',
      _ => null,
    };
    if (message == null) return const SizedBox.shrink();
    final c = HlColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: HlSpace.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: c.danger),
            ),
            Wrap(
              spacing: HlSpace.sm,
              children: [
                TextButton(onPressed: onRetry, child: const Text('Try again')),
                if (state is PlaybackFailed && onShowOnScreen != null)
                  TextButton(
                    onPressed: onShowOnScreen,
                    child: const Text('Show on screen'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Label for the main play action given the renderer.
String playLabel(Renderer renderer) =>
    renderer.vibrates ? 'Feel cue' : 'Preview rhythm';

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return result ?? false;
}
