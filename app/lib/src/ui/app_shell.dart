/// Phone shell: Practice, Test and History with a bottom navigation bar.
/// Settings and cue exchange sit behind secondary actions. Playback stops
/// when the app leaves the foreground or the destination changes.
library;

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../app/profile_controller.dart';
import '../domain/cue.dart';
import '../domain/results_export.dart';
import 'pages/history_page.dart';
import 'pages/practice_page.dart';
import 'pages/settings_page.dart';
import 'pages/test_page.dart';

enum AppSection {
  practice('Practice', Icons.graphic_eq_outlined, Icons.graphic_eq),
  test('Test', Icons.quiz_outlined, Icons.quiz),
  history('History', Icons.history_outlined, Icons.history);

  const AppSection(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The cue the app opens on.
const Cue openingCue = Cue(direction: Direction.left, urgency: Urgency.now);

class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initial = AppSection.practice});

  final AppSection initial;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late AppSection _section = widget.initial;
  final ValueNotifier<Cue> _cue = ValueNotifier(openingCue);
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: _interrupt,
      onHide: _interrupt,
      onPause: _interrupt,
      onResume: () =>
          unawaited(AppScope.of(context).playback.refreshCapabilities()),
    );
  }

  void _interrupt() =>
      AppScope.of(context).playback.interrupt('The app left the foreground.');

  @override
  void dispose() {
    _lifecycle.dispose();
    _cue.dispose();
    super.dispose();
  }

  void _go(AppSection s) {
    if (s == _section) return;
    AppScope.of(context).playback.stop();
    setState(() => _section = s);
  }

  void _openSettings() {
    AppScope.of(context).playback.stop();
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
      ),
    );
  }

  void _toast(String text) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _copyCue() async {
    await Clipboard.setData(ClipboardData(text: _cue.value.encode()));
    if (mounted) _toast('Cue copied.');
  }

  Future<void> _pasteCue() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final cue = await showDialog<Cue>(
      context: context,
      builder: (_) => PasteCueDialog(initialText: clip?.text ?? ''),
    );
    if (cue == null || !mounted) return;
    AppScope.of(context).playback.stop();
    _cue.value = cue;
    _toast('Opened ${cue.meaning}.');
  }

  Future<void> _copyResults() async {
    final history = AppScope.of(context).study.history;
    await Clipboard.setData(ClipboardData(text: exportCsv(history)));
    if (mounted) _toast('Results copied as CSV.');
  }

  List<Widget> _actions() {
    final menu = switch (_section) {
      AppSection.practice => <(String, Future<void> Function())>[
        ('Copy cue', _copyCue),
        ('Paste cue', _pasteCue),
      ],
      AppSection.history
          when AppScope.of(context).study.history.isNotEmpty =>
        [('Copy results (CSV)', _copyResults)],
      _ => const <(String, Future<void> Function())>[],
    };
    return [
      IconButton(
        tooltip: 'Settings',
        onPressed: _openSettings,
        icon: const Icon(Icons.settings_outlined),
      ),
      if (menu.isNotEmpty)
        PopupMenuButton<int>(
          tooltip: 'More',
          onSelected: (i) => unawaited(menu[i].$2()),
          itemBuilder: (_) => [
            for (final (i, item) in menu.indexed)
              PopupMenuItem(value: i, child: Text(item.$1)),
          ],
        ),
    ];
  }

  Widget _page() => switch (_section) {
    AppSection.practice => PracticePage(
      cue: _cue,
      onOpenSettings: _openSettings,
    ),
    AppSection.test => TestPage(
      onOpenSettings: _openSettings,
      onOpenHistory: () => _go(AppSection.history),
    ),
    AppSection.history => HistoryPage(
      onStartTest: () => _go(AppSection.test),
      onPractice: () => _go(AppSection.practice),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final study = AppScope.of(context).study;
    return ListenableBuilder(
      listenable: study,
      builder: (context, _) {
        // Hide navigation during a test so a cue can't be abandoned by a
        // stray tap; "End test" is the explicit exit.
        final testing = study.active != null;
        return Scaffold(
          appBar: AppBar(
            title: Text(_section.label),
            actions: testing ? null : _actions(),
          ),
          body: SafeArea(
            top: false,
            child: KeyedSubtree(key: ValueKey(_section), child: _page()),
          ),
          bottomNavigationBar: testing
              ? null
              : NavigationBar(
                  selectedIndex: _section.index,
                  onDestinationSelected: (i) => _go(AppSection.values[i]),
                  destinations: [
                    for (final s in AppSection.values)
                      NavigationDestination(
                        icon: Icon(s.icon),
                        selectedIcon: Icon(s.selectedIcon),
                        label: s.label,
                      ),
                  ],
                ),
        );
      },
    );
  }
}

/// Validates pasted cue text and returns the cue, or shows why it failed.
class PasteCueDialog extends StatefulWidget {
  const PasteCueDialog({super.key, this.initialText = ''});
  final String initialText;

  @override
  State<PasteCueDialog> createState() => _PasteCueDialogState();
}

class _PasteCueDialogState extends State<PasteCueDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initialText.length > maxCuePayloadBytes
        ? ''
        : widget.initialText,
  );
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _open() {
    try {
      Navigator.pop(context, parseCue(_text.text.trim()));
    } on CueFormatException catch (e) {
      setState(() => _error = e.detail);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Paste cue'),
      content: TextField(
        controller: _text,
        maxLines: 4,
        minLines: 2,
        decoration: InputDecoration(
          labelText: 'Cue text',
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _open, child: const Text('Open cue')),
      ],
    );
  }
}
