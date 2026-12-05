import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'src/app/local_store.dart';
import 'src/app/playback_controller.dart';
import 'src/app/profile_controller.dart';
import 'src/app/study_controller.dart';
import 'src/lab/app/lab_controller.dart';
import 'src/lab/app/sequence_player.dart';
import 'src/lab/ui/lab_shell.dart';
import 'src/platform/haptic_output.dart';
import 'src/platform/storage_location.dart';
import 'src/ui/app_shell.dart';
import 'src/ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await appDataDirectory();
  final LocalStore store = dir == null ? MemoryStore() : FileStore(dir);
  // One channel adapter shared by both controllers (it owns the native
  // method-call handler).
  final output = MethodChannelHapticOutput();
  final playback = PlaybackController(output);
  final profile = ProfileController(store);
  final study = StudyController(store);
  final lab = LabController(
    store: store,
    player: SequencePlayer(output),
    playback: playback,
  );
  unawaited(playback.refreshCapabilities());
  await Future.wait([profile.load(), study.load(), lab.load()]);
  runApp(
    HapticLangApp(playback: playback, profile: profile, study: study, lab: lab),
  );
}

class HapticLangApp extends StatelessWidget {
  const HapticLangApp({
    super.key,
    required this.playback,
    required this.profile,
    required this.study,
    this.lab,
    this.initial = AppSection.practice,
    this.labInitial = LabSection.communicate,
  });

  final PlaybackController playback;
  final ProfileController profile;
  final StudyController study;

  /// The full HapticLang app. When null, the app opens directly on the
  /// four-cue trainer (used by the trainer's own tests).
  final LabController? lab;
  final AppSection initial;
  final LabSection labInitial;

  @override
  Widget build(BuildContext context) {
    final lab = this.lab;
    final app = MaterialApp(
      title: 'HapticLang',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: lab == null
          ? AppShell(initial: initial)
          : LabShell(initial: labInitial),
    );
    return AppScope(
      playback: playback,
      profile: profile,
      study: study,
      child: lab == null ? app : LabScope(lab: lab, child: app),
    );
  }
}
