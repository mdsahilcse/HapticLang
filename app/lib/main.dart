import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'src/app/local_store.dart';
import 'src/app/playback_controller.dart';
import 'src/app/profile_controller.dart';
import 'src/app/study_controller.dart';
import 'src/platform/haptic_output.dart';
import 'src/platform/storage_location.dart';
import 'src/ui/app_shell.dart';
import 'src/ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await appDataDirectory();
  final LocalStore store = dir == null ? MemoryStore() : FileStore(dir);
  final playback = PlaybackController(MethodChannelHapticOutput());
  final profile = ProfileController(store);
  final study = StudyController(store);
  unawaited(playback.refreshCapabilities());
  await Future.wait([profile.load(), study.load()]);
  runApp(HapticLangApp(playback: playback, profile: profile, study: study));
}

class HapticLangApp extends StatelessWidget {
  const HapticLangApp({
    super.key,
    required this.playback,
    required this.profile,
    required this.study,
    this.initial = AppSection.practice,
  });

  final PlaybackController playback;
  final ProfileController profile;
  final StudyController study;
  final AppSection initial;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      playback: playback,
      profile: profile,
      study: study,
      child: MaterialApp(
        title: 'HapticLang',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        home: AppShell(initial: initial),
      ),
    );
  }
}
