import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/main.dart';
import 'package:hapticlang/src/app/local_store.dart';
import 'package:hapticlang/src/app/playback_controller.dart';
import 'package:hapticlang/src/app/profile_controller.dart';
import 'package:hapticlang/src/app/study_controller.dart';
import 'package:hapticlang/src/domain/device_capabilities.dart';
import 'package:hapticlang/src/lab/app/lab_controller.dart';
import 'package:hapticlang/src/lab/app/sequence_player.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart' show Renderer;
import 'package:hapticlang/src/lab/domain/grammar.dart';
import 'package:hapticlang/src/lab/domain/semantic.dart';
import 'package:hapticlang/src/lab/domain/touch_profile.dart';
import 'package:hapticlang/src/lab/ui/lab_shell.dart';
import 'package:hapticlang/src/lab/ui/sequence_view.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

/// Runs a whole blind session of [count] messages, answering the first
/// option of every field. With [doubleTapFinish], "See results" is tapped
/// twice before the save completes.
Future<void> answerSession(
  WidgetTester tester,
  int count, {
  bool alreadyStarted = false,
  bool doubleTapFinish = false,
}) async {
  if (!alreadyStarted) {
    await tester.tap(find.text('$count'));
    await tester.pump();
    await tester.tap(find.text('Start blind session'));
    await tester.pump();
  }
  for (var i = 0; i < count; i++) {
    await tester.ensureVisible(find.text('Play message'));
    await tester.tap(find.text('Play message'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    await tester.pump();
    expect(
      find.text('Play again'),
      findsOneWidget,
      reason: 'message ${i + 1} should have played to the end',
    );
    for (final slot in Slot.values) {
      final first = SemanticMessage.valuesFor(
        MessageDomain.navigation,
        slot,
      ).first;
      final chip = find.widgetWithText(ChoiceChip, first.label).first;
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pump();
    }
    await tester.ensureVisible(find.text('Check answer'));
    await tester.tap(find.text('Check answer'));
    await tester.pump();
    final last = i == count - 1;
    final next = find.text(last ? 'See results' : 'Next message');
    await tester.ensureVisible(next);
    await tester.tap(next);
    if (last && doubleTapFinish) await tester.tap(next, warnIfMissed: false);
    await tester.pump();
  }
}

typedef LabApp = ({
  LabController lab,
  FakeHapticOutput output,
  MemoryStore store,
});

Future<LabApp> pumpLab(
  WidgetTester tester, {
  DeviceCapabilities caps = Hardware.amplitudeAndroid,
  LabSection initial = LabSection.communicate,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final store = MemoryStore();
  final output = FakeHapticOutput(caps: caps);
  final playback = PlaybackController(output);
  final profile = ProfileController(store);
  final study = StudyController(
    store,
    random: Random(1),
    clock: () => DateTime.utc(2026, 12, 5, 9),
  );
  final player = SequencePlayer(output);
  final lab = LabController(store: store, player: player, playback: playback);
  await playback.refreshCapabilities();
  await profile.load();
  await study.load();
  await lab.load();
  addTearDown(playback.dispose);
  addTearDown(player.dispose);
  await tester.pumpWidget(
    HapticLangApp(
      playback: playback,
      profile: profile,
      study: study,
      lab: lab,
      labInitial: initial,
    ),
  );
  await tester.pump();
  return (lab: lab, output: output, store: store);
}

void main() {
  testWidgets('opens on Communicate with five sections', (tester) async {
    await pumpLab(tester);
    for (final s in LabSection.values) {
      expect(
        find.widgetWithText(NavigationDestination, s.navLabel),
        findsOneWidget,
      );
    }
    expect(find.text('Feel message'), findsOneWidget);
    expect(find.text('Decoding check'), findsOneWidget);
  });

  testWidgets('feeling a message sends one native sequence', (tester) async {
    final app = await pumpLab(tester);
    await tester.ensureVisible(find.text('Feel message'));
    await tester.tap(find.text('Feel message'));
    await tester.pump();
    expect(app.output.rawPlays, hasLength(1));
    final args = app.output.rawPlays.single.$1;
    expect(args['token'], greaterThan(SequencePlayer.tokenBase));
    expect(find.text('Stop'), findsOneWidget);
    await tester.pump(const Duration(seconds: 31));
    expect(find.text('Feel message'), findsOneWidget);
  });

  testWidgets('changing a field updates the message', (tester) async {
    final app = await pumpLab(tester);
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Right'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Right'));
    await tester.pump();
    final m = app.lab.message as NavigationMessage;
    expect(m.direction, NavDirection.right);
  });

  testWidgets('every section renders', (tester) async {
    await pumpLab(tester);
    for (final s in LabSection.values) {
      await tester.tap(find.widgetWithText(NavigationDestination, s.navLabel));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, s.label), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  for (final (name, caps) in [
    ('no motor (on-screen fallback)', Hardware.absent),
    ('iOS simulator', Hardware.iosSimulator),
    ('fixed-strength Android', Hardware.limitedAndroid),
    ('iPhone', Hardware.iphone),
  ]) {
    testWidgets('every section fits at 200% text on a 320 pt phone and meets '
        'tap-target and label guidelines: $name', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpLab(
        tester,
        caps: caps,
        size: const Size(320, 568),
        textScale: 2,
      );
      for (final s in LabSection.values) {
        await tester.tap(
          find.widgetWithText(NavigationDestination, s.navLabel),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: s.label);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        // Scroll each page to the end to lay out every control.
        final scrollable = find.byType(Scrollable).first;
        await tester.drag(scrollable, const Offset(0, -20000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${s.label} end');
      }
      await tester.tap(find.byTooltip('Device'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Device');
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });
  }

  testWidgets('without a motor Communicate previews on screen and the '
      'adapter reports every dimension as approximated', (tester) async {
    final app = await pumpLab(tester, caps: Hardware.absent);
    expect(find.text('Feel message'), findsNothing);
    final request = app.lab.requestFor(app.lab.message);
    expect(request.renderer, Renderer.visual);
    expect(
      find.textContaining('Approximated', findRichText: true),
      findsNWidgets(4),
    );
    await tester.ensureVisible(find.byType(FilledButton).first);
    await tester.tap(find.byType(FilledButton).first);
    await tester.pump();
    expect(app.output.rawPlays, isEmpty, reason: 'nothing sent natively');
    expect(app.lab.player.isBusy, isTrue);
    await tester.pump(const Duration(seconds: 31));
    expect(app.lab.player.isBusy, isFalse);
  });

  testWidgets('a session whose messages need different renderers finishes '
      'and records every renderer used', (tester) async {
    // capableAndroid's envelope limits hold short routine messages but not
    // long critical ones, so the adapter picks per message.
    final app = await pumpLab(
      tester,
      caps: Hardware.capableAndroid,
      initial: LabSection.decode,
    );
    await answerSession(tester, 4);
    expect(app.lab.sessions, hasLength(1));
    final session = app.lab.sessions.single;
    expect(session.trials, hasLength(4));
    expect(session.felt, isTrue);
    final used = {for (final p in app.output.rawPlays) p.$2};
    expect(used, contains(Renderer.androidEnvelope));
    expect(used, contains(Renderer.androidAmplitude));
    for (final r in used) {
      expect(session.renderer, contains(r.label));
    }
  });

  testWidgets('an interrupted play is never scored as heard', (tester) async {
    final app = await pumpLab(tester, initial: LabSection.decode);
    await tester.tap(find.text('4'));
    await tester.pump();
    await tester.tap(find.text('Start blind session'));
    await tester.pump();
    await tester.tap(find.text('Play message'));
    await tester.pump();
    app.output.interruptNatively(app.output.rawPlays.last.$1['token']! as int);
    await tester.pump();
    // Answers stay locked and the button offers the first play again.
    expect(find.text('Play message'), findsOneWidget);
    final first = SemanticMessage.valuesFor(
      MessageDomain.navigation,
      Slot.identity,
    ).first;
    final chip = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, first.label).first,
    );
    expect(chip.onSelected, isNull);
    // The stale timer cannot complete the interrupted presentation.
    await tester.pump(const Duration(seconds: 31));
    expect(find.text('Play message'), findsOneWidget);
  });

  testWidgets('leaving the foreground stops a decode play unscored', (
    tester,
  ) async {
    final app = await pumpLab(tester, initial: LabSection.decode);
    await tester.tap(find.text('Start blind session'));
    await tester.pump();
    await tester.tap(find.text('Play message'));
    await tester.pump();
    expect(app.lab.player.isBusy, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(app.lab.player.isBusy, isFalse);
    expect(app.output.cancels, contains(app.output.rawPlays.last.$1['token']));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 31));
    expect(find.text('Play message'), findsOneWidget);
  });

  testWidgets('finishing twice records one session', (tester) async {
    final app = await pumpLab(tester, initial: LabSection.decode);
    await answerSession(tester, 4, doubleTapFinish: true);
    expect(app.lab.sessions, hasLength(1));
  });

  testWidgets('the session keeps the profile it started with', (tester) async {
    final app = await pumpLab(tester, initial: LabSection.decode);
    await tester.tap(find.text('4'));
    await tester.pump();
    await tester.tap(find.text('Start blind session'));
    await tester.pump();
    final startRevision = app.lab.profile.revision;
    final startTimings = app.output.rawPlays.length;
    await app.lab.saveProfile(
      app.lab.profile.copyWith(gapScale: app.lab.profile.gapScale + 0.2),
    );
    expect(app.lab.profile.revision, startRevision + 1);
    await answerSession(tester, 4, alreadyStarted: true);
    final session = app.lab.sessions.single;
    expect(session.profileRevision, startRevision);
    // Every played message used the starting profile's timing.
    for (final (i, play) in app.output.rawPlays.skip(startTimings).indexed) {
      final target = session.trials[i].target;
      expect(
        play.$1['timings'],
        app.lab.sequenceFor(target, const TouchProfile()).toWaveformTimings(),
      );
    }
  });

  group('Compose → Write', () {
    Future<void> openWrite(WidgetTester tester) async {
      // The switch must be reachable without scrolling.
      await tester.tap(find.text('Write'));
      await tester.pumpAndSettle();
      expect(find.text('Write freely'), findsOneWidget);
    }

    HapticSequence shownSequence(WidgetTester tester) => tester
        .widget<SequenceView>(find.byKey(const ValueKey('text-rhythm')))
        .sequence;

    Future<void> tapFeel(WidgetTester tester, String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
    }

    testWidgets('Fields stays the default and keeps directions and '
        'notifications one tap away', (tester) async {
      final app = await pumpLab(tester);
      expect(app.lab.composeMode, ComposeMode.fields);
      expect(find.text('Write'), findsOneWidget);
      expect(find.text('Fields'), findsOneWidget);
      for (final d in MessageDomain.values) {
        expect(find.text(d.label), findsOneWidget);
      }
      await openWrite(tester);
      expect(find.text('Feel message'), findsNothing);
      await tester.tap(find.text('Fields'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(MessageDomain.notification.label));
      await tester.pump();
      expect(app.lab.message.domain, MessageDomain.notification);
      expect(find.text('Feel message'), findsOneWidget);
    });

    testWidgets('empty text shows a calm empty state and nothing to play', (
      tester,
    ) async {
      final app = await pumpLab(tester);
      await openWrite(tester);
      expect(find.textContaining('Nothing to feel yet'), findsOneWidget);
      expect(find.byKey(const ValueKey('text-rhythm')), findsNothing);
      expect(await app.lab.feelTextPart(), PresentationOutcome.failed);
      expect(app.output.rawPlays, isEmpty);
    });

    testWidgets('emoji text draws its rhythm and plays the shown timeline', (
      tester,
    ) async {
      final app = await pumpLab(tester);
      await openWrite(tester);
      await tester.enterText(find.byType(TextField), 'Hi 👋');
      await tester.pump();
      expect(app.lab.text, 'Hi 👋');
      expect(find.textContaining('Reversible'), findsOneWidget);
      expect(find.textContaining('Part 1 of 2'), findsOneWidget);
      await tapFeel(tester, 'Feel part 1');
      expect(app.output.rawPlays, hasLength(1));
      expect(
        app.output.rawPlays.single.$1['timings'],
        shownSequence(tester).toWaveformTimings(),
      );
      expect(find.text('Stop'), findsOneWidget);
      await tester.pump(const Duration(seconds: 31));
      expect(app.lab.player.isBusy, isFalse);
    });

    testWidgets('editing while a part plays stops it and redraws the '
        'timeline', (tester) async {
      final app = await pumpLab(tester);
      await openWrite(tester);
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.pump();
      final before = shownSequence(tester);
      await tapFeel(tester, 'Feel text');
      final token = app.output.rawPlays.single.$1['token'];
      expect(app.lab.player.isBusy, isTrue);
      await tester.enterText(find.byType(TextField), 'abcd');
      await tester.pump();
      expect(app.lab.player.isBusy, isFalse);
      expect(app.output.cancels, contains(token));
      final after = shownSequence(tester);
      expect(after.pulseCount, before.pulseCount + 8);
      expect(
        after.toWaveformTimings(),
        app.lab.textRhythm.parts.single.sequence.toWaveformTimings(),
      );
      // The stale timer of the stopped part cannot end anything later.
      await tester.pump(const Duration(seconds: 31));
      expect(find.text('Feel text'), findsOneWidget);
    });

    testWidgets('Stop cancels a playing part', (tester) async {
      final app = await pumpLab(tester);
      await openWrite(tester);
      await tester.tap(find.text('Привет'));
      await tester.pump();
      await tapFeel(tester, 'Feel part 1');
      final token = app.output.rawPlays.single.$1['token'];
      await tester.tap(find.text('Stop'));
      await tester.pump();
      expect(app.lab.player.isBusy, isFalse);
      expect(app.output.cancels, contains(token));
    });

    testWidgets('long text is stepped through part by part', (tester) async {
      final app = await pumpLab(tester);
      await openWrite(tester);
      await tester.enterText(find.byType(TextField), 'a' * 40);
      await tester.pump();
      expect(find.textContaining('Part 1 of 10'), findsOneWidget);
      final prev = find.widgetWithIcon(IconButton, Icons.chevron_left);
      final next = find.widgetWithIcon(IconButton, Icons.chevron_right);
      expect(tester.widget<IconButton>(prev).onPressed, isNull);
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pump();
      expect(find.textContaining('Part 2 of 10'), findsOneWidget);
      await tapFeel(tester, 'Feel part 2');
      expect(
        app.output.rawPlays.single.$1['timings'],
        app.lab.textRhythm.parts[1].sequence.toWaveformTimings(),
      );
      // Moving to another part stops the one playing.
      await tester.ensureVisible(prev);
      await tester.tap(prev);
      await tester.pump();
      expect(app.lab.player.isBusy, isFalse);
      expect(find.textContaining('Part 1 of 10'), findsOneWidget);
      // Shortening the text keeps the selected part in range.
      app.lab.setTextPart(9);
      app.lab.setText('a' * 6);
      await tester.pump();
      expect(app.lab.textPart, 1);
      expect(find.textContaining('Part 2 of 2'), findsOneWidget);
    });

    testWidgets('pasted text over the limit is cut without splitting an '
        'emoji', (tester) async {
      final app = await pumpLab(tester);
      await openWrite(tester);
      await tester.enterText(find.byType(TextField), '${'a' * 157}👨‍👩‍👧');
      await tester.pump();
      expect(app.lab.text, 'a' * 157);
      expect(find.text('157 / 160 bytes'), findsOneWidget);
    });

    testWidgets('without a motor a part previews on screen only', (
      tester,
    ) async {
      final app = await pumpLab(tester, caps: Hardware.absent);
      await openWrite(tester);
      await tester.enterText(find.byType(TextField), '🙂');
      await tester.pump();
      await tapFeel(tester, 'Preview on screen');
      expect(app.output.rawPlays, isEmpty);
      expect(app.lab.player.isBusy, isTrue);
      expect(
        find.textContaining('Approximated', findRichText: true),
        findsWidgets,
      );
      await tester.pump(const Duration(seconds: 31));
      expect(app.lab.player.isBusy, isFalse);
    });

    testWidgets('a native stop or leaving the app interrupts a part', (
      tester,
    ) async {
      final app = await pumpLab(tester, caps: Hardware.iphone);
      await openWrite(tester);
      await tester.enterText(find.byType(TextField), 'ok');
      await tester.pump();
      await tapFeel(tester, 'Feel text');
      app.output.interruptNatively(
        app.output.rawPlays.last.$1['token']! as int,
      );
      await tester.pump();
      expect(app.lab.player.isBusy, isFalse);
      expect(find.text('Try again'), findsOneWidget);
      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(app.lab.player.isBusy, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(app.lab.player.isBusy, isFalse);
      expect(
        app.output.cancels,
        contains(app.output.rawPlays.last.$1['token']),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 31));
    });

    for (final (name, caps) in [
      ('no motor', Hardware.absent),
      ('iPhone', Hardware.iphone),
    ]) {
      testWidgets('Write fits at 200% text on a 320 pt phone: $name', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final app = await pumpLab(
          tester,
          caps: caps,
          size: const Size(320, 568),
          textScale: 2,
        );
        await openWrite(tester);
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        app.lab.setText('Long text 👨‍👩‍👧 مرحبا 你好');
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -20000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }
  });

  testWidgets('a blind decode session is recorded', (tester) async {
    final app = await pumpLab(tester, initial: LabSection.decode);
    await tester.tap(find.text('4'));
    await tester.pump();
    await tester.tap(find.text('Start blind session'));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Play message'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 31));
      await tester.pump();
      // Answer the first option for every field.
      for (final slot in Slot.values) {
        const domain = MessageDomain.navigation;
        final first = SemanticMessage.valuesFor(domain, slot).first;
        await tester.ensureVisible(
          find.widgetWithText(ChoiceChip, first.label).first,
        );
        await tester.tap(find.widgetWithText(ChoiceChip, first.label).first);
        await tester.pump();
      }
      await tester.ensureVisible(find.text('Check answer'));
      await tester.tap(find.text('Check answer'));
      await tester.pump();
      final next = i < 3 ? 'Next message' : 'See results';
      await tester.ensureVisible(find.text(next));
      await tester.tap(find.text(next));
      await tester.pump();
    }
    expect(app.lab.sessions, hasLength(1));
    expect(app.lab.sessions.single.trials, hasLength(4));
    expect(find.text('Session results'), findsOneWidget);
    expect(app.store.docs.containsKey(LabController.sessionsDoc), isTrue);
  });
}
