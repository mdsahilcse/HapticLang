import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/app/local_store.dart';
import 'package:hapticlang/src/domain/cue.dart';
import 'package:hapticlang/src/domain/pace_profile.dart';
import 'package:hapticlang/src/domain/study.dart';
import 'package:hapticlang/src/domain/timing_plan.dart';
import 'package:hapticlang/src/ui/app_shell.dart';
import 'package:hapticlang/src/ui/widgets/pulse_timeline.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

/// Long enough for any cue at any pace and carrying context.
const _pastCue = Duration(seconds: 3);

final _hint = RegExp(
  r'Turn (left|right)|Short then|Long then|taps? mean|short, long|long, short',
);

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(NavigationDestination, label));
  await tester.pumpAndSettle();
}

/// Runs a full eight-cue test, answering from [answer]. Checks that no
/// hint is on screen or in semantics before each answer.
Future<void> _runTest(
  WidgetTester tester,
  TestApp app, {
  required Response Function(Cue played) answer,
}) async {
  final semantics = tester.ensureSemantics();
  await tester.tap(find.text('Start test'));
  await tester.pump();
  for (var i = 1; i <= 8; i++) {
    expect(find.text('Cue $i of 8'), findsOneWidget);
    await tester.tap(find.text('Play cue'));
    await tester.pump();
    expect(find.text('Feel the cue…'), findsOneWidget);
    await tester.pump(_pastCue);

    final played = app.study.active!.current!.cue;
    expect(find.textContaining(_hint), findsNothing);
    expect(find.bySemanticsLabel(_hint), findsNothing);
    expect(find.text('Which way?'), findsOneWidget);

    final r = answer(played);
    await tester.tap(find.widgetWithText(OutlinedButton, r.direction.label));
    await tester.pump();
    expect(find.text('How soon?'), findsOneWidget);
    expect(find.bySemanticsLabel(_hint), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, r.urgency.label));
    await tester.pump();
  }
  semantics.dispose();
}

Response _correct(Cue c) =>
    Response(direction: c.direction, urgency: c.urgency);

void main() {
  testWidgets('opens on Practice with Turn left now and Feel cue', (
    tester,
  ) async {
    final app = await pumpApp(tester);
    expect(find.widgetWithText(AppBar, 'Practice'), findsOneWidget);
    expect(find.text('Turn left now'), findsWidgets);
    expect(
      find.text('Short then long means left. Two taps mean now.'),
      findsOneWidget,
    );
    expect(find.text('All four cues'), findsOneWidget);

    await tester.tap(find.text('Feel cue'));
    await tester.pump();
    expect(app.output.plays, hasLength(1));
    expect(find.text('Stop'), findsOneWidget);
    await tester.pump(_pastCue);
    expect(find.text('Feel cue'), findsOneWidget);
  });

  testWidgets('phone without a motor previews the rhythm on screen', (
    tester,
  ) async {
    final app = await pumpApp(tester, caps: Hardware.absent);
    expect(
      find.text('This phone can show the rhythm on screen.'),
      findsWidgets,
    );
    await tester.tap(find.text('Preview rhythm'));
    await tester.pump(_pastCue);
    expect(app.output.plays, isEmpty);
  });

  testWidgets('direction and timing change the cue without scrolling', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Right'));
    await tester.pump();
    await tester.tap(find.text('Soon'));
    await tester.pump();
    expect(
      find.text('Long then short means right. One tap means soon.'),
      findsOneWidget,
    );
  });

  testWidgets('leaving the foreground stops playback with a recovery step', (
    tester,
  ) async {
    final app = await pumpApp(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.tap(find.text('Feel cue'));
    await tester.pump();
    final token = app.output.plays.single.$2;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(app.output.cancels, [token]);
    expect(find.text('Playback stopped. Try this cue again.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.tap(find.text('Try again'));
    await tester.pump(_pastCue);
    expect(app.output.plays, hasLength(2));
  });

  testWidgets('test asks for a comfort check before the first vibration test', (
    tester,
  ) async {
    await pumpApp(tester);
    await _openTab(tester, 'Test');
    expect(find.text('Check comfort'), findsOneWidget);
    expect(find.text('Start test'), findsNothing);

    await tester.tap(find.text('Check comfort'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    await tester.tap(find.text('Feels clear and comfortable'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Start test'), findsOneWidget);
  });

  testWidgets('full blind test: eight cues, no hints, saved and shown', (
    tester,
  ) async {
    final store = MemoryStore(
      profile: const UserProfile(sampleConfirmed: true),
    );
    final app = await pumpApp(tester, store: store);
    await _openTab(tester, 'Test');
    expect(
      find.textContaining('You’ll feel eight cues. After each one, choose'),
      findsOneWidget,
    );

    await _runTest(tester, app, answer: _correct);

    expect(find.text('Test complete'), findsOneWidget);
    expect(find.text('Both answers correct 8 of 8'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.pump();
    expect(store.blockWrites, 1);

    await tester.tap(find.text('See details'));
    await tester.pumpAndSettle();
    expect(find.text('Direction 8 of 8'), findsOneWidget);
    expect(find.text('Timing 8 of 8'), findsOneWidget);
    expect(find.text('Vibration tests'), findsOneWidget);
  });

  testWidgets('interrupting a test cue retries the same cue unscored', (
    tester,
  ) async {
    final app = await pumpApp(
      tester,
      store: MemoryStore(profile: const UserProfile(sampleConfirmed: true)),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _openTab(tester, 'Test');
    await tester.tap(find.text('Start test'));
    await tester.pump();
    final cue = app.study.active!.current!.cue;
    await tester.tap(find.text('Play cue'));
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(find.text('Cue 1 of 8'), findsOneWidget);
    expect(find.text('Playback stopped. Try this cue again.'), findsOneWidget);
    expect(app.study.active!.current!.cue, cue);
    expect(app.study.active!.score.unscored, 1);
  });

  testWidgets('history speaks plainly and keeps results after restart', (
    tester,
  ) async {
    final store = MemoryStore(
      profile: const UserProfile(sampleConfirmed: true),
    );
    var app = await pumpApp(tester, store: store);
    await _openTab(tester, 'History');
    expect(find.text('Your first test will appear here.'), findsOneWidget);
    await tester.tap(find.text('Start a test'));
    await tester.pumpAndSettle();

    await _runTest(
      tester,
      app,
      answer: (c) => Response(direction: c.direction.other, urgency: c.urgency),
    );
    await tester.tap(find.text('See details'));
    await tester.pumpAndSettle();
    expect(find.text('Both answers correct 0 of 8'), findsOneWidget);
    expect(find.textContaining('was answered as'), findsWidgets);
    expect(find.textContaining('felt like'), findsNothing);
    expect(find.text('Use spaced pulses'), findsOneWidget);

    // Restart on the same store: profile and results are reloaded.
    app = await pumpApp(tester, store: store);
    await _openTab(tester, 'History');
    expect(find.text('Both answers correct 0 of 8'), findsOneWidget);
    expect(app.study.history, hasLength(1));
  });

  testWidgets('settings: placement and spacing persist; diagnostics apart', (
    tester,
  ) async {
    final app = await pumpApp(tester, caps: Hardware.capableAndroid);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Where is your phone?'), findsOneWidget);
    expect(find.text('Pulse spacing'), findsOneWidget);

    await tester.tap(find.text('In pocket'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Spaced'));
    await tester.tap(find.text('Spaced'));
    await tester.pumpAndSettle();
    expect(app.profile.profile.context, CarryContext.inPocket);
    expect(app.profile.profile.pace, Pace.spaced);
    expect(app.store.profileWrites, 2);

    await tester.ensureVisible(find.text('Device details'));
    await tester.tap(find.text('Device details'));
    await tester.pumpAndSettle();
    expect(find.text('60–300 Hz, resonant 170 Hz'), findsOneWidget);
    expect(
      find.textContaining('Vibration with frequency control'),
      findsWidgets,
    );
  });

  testWidgets('fixed-strength phone hides strength choices', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(
      find.text('This phone uses one fixed vibration strength.'),
      findsOneWidget,
    );
    expect(find.text('Gentle'), findsNothing);
  });

  testWidgets('paste cue validates and explains errors', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PasteCueDialog(initialText: '{"version":1.0}')),
      ),
    );
    await tester.tap(find.text('Open cue'));
    await tester.pump();
    expect(find.textContaining('Missing field'), findsOneWidget);
  });

  for (final textScale in const [1.0, 2.0]) {
    testWidgets('duration label ends at the last pulse (text ×$textScale)', (
      tester,
    ) async {
      await pumpApp(tester, textScale: textScale);
      final spec = TimingSpec.forProfile(const UserProfile());
      final scale = longestCueMs(spec);

      Future<void> expectAligned(Cue cue) async {
        final view = tester.getRect(find.byType(RhythmView).first);
        final label = tester.getRect(
          find.byKey(const ValueKey('rhythm-end-time')).first,
        );
        final spanEnd =
            view.left + view.width * encodeCue(cue, spec).totalMs / scale;
        expect(label.right, moreOrLessEquals(spanEnd, epsilon: 0.5));
        expect(label.left, greaterThanOrEqualTo(view.left));
      }

      // Longest cue: label ends at the full drawing width.
      await expectAligned(openingCue);
      // Shorter cue: label moves left with the last pulse, not the middle.
      // (At 200% text the timing control is below the fold.)
      await tester.ensureVisible(find.text('Soon'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Soon'));
      await tester.pump();
      await expectAligned(
        const Cue(direction: Direction.left, urgency: Urgency.soon),
      );
      expect(find.text('1.0 s'), findsOneWidget);
    });
  }

  testWidgets('on-screen practice history uses neutral answer wording', (
    tester,
  ) async {
    final app = await pumpApp(tester, caps: Hardware.absent);
    await _openTab(tester, 'Test');
    await tester.tap(find.text('Start practice round'));
    await tester.pump();
    for (var i = 1; i <= 8; i++) {
      await tester.tap(find.text('Play cue'));
      await tester.pump();
      expect(find.text('Watch the rhythm…'), findsOneWidget);
      await tester.pump(_pastCue);
      final c = app.study.active!.current!.cue;
      await tester.tap(
        find.widgetWithText(OutlinedButton, c.direction.other.label),
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(OutlinedButton, c.urgency.label));
      await tester.pump();
    }
    await tester.tap(find.text('See details'));
    await tester.pumpAndSettle();
    expect(find.text('Latest on-screen practice'), findsOneWidget);
    expect(find.textContaining('was answered as'), findsWidgets);
    expect(find.textContaining('felt'), findsNothing);
    expect(find.text('On-screen practice'), findsOneWidget);
  });

  testWidgets('engine stop during a test cue retries it without scoring', (
    tester,
  ) async {
    final app = await pumpApp(
      tester,
      caps: Hardware.iphone,
      store: MemoryStore(profile: const UserProfile(sampleConfirmed: true)),
    );
    await _openTab(tester, 'Test');
    await tester.tap(find.text('Start test'));
    await tester.pump();
    final cue = app.study.active!.current!.cue;
    await tester.tap(find.text('Play cue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    app.output.interruptNatively(app.output.lastToken);
    await tester.pump();
    expect(find.text('Cue 1 of 8'), findsOneWidget);
    expect(find.text('Playback stopped. Try this cue again.'), findsOneWidget);
    expect(find.text('Which way?'), findsNothing);
    expect(app.study.active!.current!.cue, cue);
    expect(app.study.active!.score.scored, 0);

    // The stale timer cannot open the answer step.
    await tester.pump(_pastCue);
    expect(find.text('Which way?'), findsNothing);
    expect(find.text('Play cue'), findsOneWidget);
  });

  for (final size in const [Size(360, 780), Size(390, 844)]) {
    testWidgets('200% text fits at ${size.width.toInt()} px', (tester) async {
      await pumpApp(
        tester,
        size: size,
        textScale: 2,
        store: MemoryStore(profile: const UserProfile(sampleConfirmed: true)),
      );
      for (final tab in ['Test', 'History', 'Practice']) {
        await _openTab(tester, tab);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
