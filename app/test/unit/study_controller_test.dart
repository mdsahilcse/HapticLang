import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/app/local_store.dart';
import 'package:hapticlang/src/app/playback_controller.dart';
import 'package:hapticlang/src/app/study_controller.dart';
import 'package:hapticlang/src/domain/pace_profile.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart';
import 'package:hapticlang/src/domain/study.dart';

import '../support/fakes.dart';

void main() {
  test('a native engine stop mid-cue retries the same cue and cannot be '
      'answered or scored', () {
    fakeAsync((async) {
      final output = FakeHapticOutput(caps: Hardware.iphone);
      final playback = PlaybackController(output);
      final store = MemoryStore();
      final study = StudyController(store, random: Random(4));
      unawaited(playback.refreshCapabilities());
      async.flushMicrotasks();

      study.start(const UserProfile(), Renderer.coreHaptics);
      final cue = study.active!.current!.cue;
      bool? claimed;
      unawaited(study.presentCurrent(playback).then((c) => claimed = c));
      async.flushMicrotasks();
      final presentation = study.openToken!;
      expect(study.active!.current!.status, TrialStatus.presenting);

      // Engine stopped by the system part-way through the cue.
      async.elapse(const Duration(milliseconds: 300));
      output.interruptNatively(output.lastToken);
      async.flushMicrotasks();
      expect(claimed, isTrue);

      final block = study.active!;
      expect(block.score.unscored, 1);
      expect(block.score.scored, 0);
      expect(block.current!.cue, cue);
      expect(block.current!.isReplacement, isTrue);
      expect(block.current!.status, TrialStatus.pending);
      expect(block.position, 1);

      // The Dart timer firing later must not open answers, and an answer
      // bound to the interrupted presentation is rejected.
      async.elapse(const Duration(seconds: 3));
      study.answer(
        presentation,
        Response(direction: cue.direction, urgency: cue.urgency),
      );
      expect(study.active!.score.scored, 0);
      expect(study.active!.current!.status, TrialStatus.pending);

      // The retry plays and is scored normally.
      unawaited(study.presentCurrent(playback));
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 3));
      final retry = study.openToken!;
      expect(retry, isNot(presentation));
      study.answer(
        retry,
        Response(direction: cue.direction, urgency: cue.urgency),
      );
      expect(study.active!.score.both, 1);
      playback.dispose();
    });
  });
}
