/// The HapticLang shell: Communicate, Studio, Calibrate, Decode, Insights.
/// The original four-cue trainer stays available from the menu.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/profile_controller.dart';
import '../../ui/app_shell.dart';
import '../app/lab_controller.dart';
import 'pages/calibrate_page.dart';
import 'pages/communicate_page.dart';
import 'pages/decode_page.dart';
import 'pages/device_page.dart';
import 'pages/insights_page.dart';
import 'pages/studio_page.dart';

enum LabSection {
  communicate(
    'Communicate',
    Icons.send_outlined,
    Icons.send,
    shortLabel: 'Compose',
  ),
  studio('Studio', Icons.tune_outlined, Icons.tune),
  calibrate('Calibrate', Icons.fingerprint_outlined, Icons.fingerprint),
  decode('Decode', Icons.hearing_outlined, Icons.hearing),
  insights('Insights', Icons.insights_outlined, Icons.insights);

  const LabSection(this.label, this.icon, this.selectedIcon, {this.shortLabel});

  /// Full section name, used as the page title and the tab's tooltip.
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Optional shorter bottom-bar label for names that would wrap.
  final String? shortLabel;

  /// Bottom-bar label that fits on narrow phones without wrapping.
  String get navLabel => shortLabel ?? label;
}

class LabShell extends StatefulWidget {
  const LabShell({super.key, this.initial = LabSection.communicate});
  final LabSection initial;

  @override
  State<LabShell> createState() => _LabShellState();
}

class _LabShellState extends State<LabShell> {
  late LabSection _section = widget.initial;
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

  void _interrupt() {
    const why = 'The app left the foreground.';
    LabScope.of(context).player.interrupt(why);
    AppScope.of(context).playback.interrupt(why);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _go(LabSection s) {
    if (s == _section) return;
    LabScope.of(context).player.stop();
    setState(() => _section = s);
  }

  void _push(Widget page) {
    LabScope.of(context).player.stop();
    unawaited(
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
    );
  }

  Widget _page() => switch (_section) {
    LabSection.communicate => const CommunicatePage(),
    LabSection.studio => const StudioPage(),
    LabSection.calibrate => const CalibratePage(),
    LabSection.decode => DecodePage(
      onShowInsights: () => _go(LabSection.insights),
    ),
    LabSection.insights => InsightsPage(
      onStartDecode: () => _go(LabSection.decode),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final lab = LabScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_section.label),
        actions: [
          IconButton(
            tooltip: 'Device',
            icon: const Icon(Icons.vibration),
            onPressed: () => _push(const DevicePage()),
          ),
          PopupMenuButton<int>(
            tooltip: 'More',
            onSelected: (i) {
              if (i == 0) _push(const _ClassicTrainer());
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 0, child: Text('Four-cue trainer')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            ListenableBuilder(
              listenable: lab,
              builder: (context, _) => switch (lab.problem) {
                final p? => MaterialBanner(
                  content: Text(p),
                  actions: [
                    TextButton(
                      onPressed: () => unawaited(lab.load()),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
                null => const SizedBox.shrink(),
              },
            ),
            Expanded(
              child: KeyedSubtree(key: ValueKey(_section), child: _page()),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _section.index,
        onDestinationSelected: (i) => _go(LabSection.values[i]),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          for (final s in LabSection.values)
            NavigationDestination(
              icon: Icon(s.icon),
              selectedIcon: Icon(s.selectedIcon),
              label: s.navLabel,
              tooltip: s.label,
            ),
        ],
      ),
    );
  }
}

/// The earlier Practice / Test / History trainer for the four basic
/// direction + timing cues, kept as a learning step.
class _ClassicTrainer extends StatelessWidget {
  const _ClassicTrainer();

  @override
  Widget build(BuildContext context) => const AppShell();
}
