import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/app/playback_controller.dart';
import 'package:hapticlang/src/domain/cue.dart';
import 'package:hapticlang/src/domain/pace_profile.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart';
import 'package:hapticlang/src/platform/haptic_output.dart';

import '../support/fakes.dart';

const _leftNow = Cue(direction: Direction.left, urgency: Urgency.now);
const _rightSoon = Cue(direction: Direction.right, urgency: Urgency.soon);

void main() {
  late FakeHapticOutput output;
  late PlaybackController playback;

  void setUpWith(FakeHapticOutput o) {
    output = o;
    playback = PlaybackController(o);
  }

  test('completes after the plan duration and returns to idle', () {
    fakeAsync((async) {
      setUpWith(FakeHapticOutput());
      unawaited(playback.refreshCapabilities());
      async.flushMicrotasks();
      final req = playback.prepare(_leftNow, const UserProfile());
      PresentationOutcome? outcome;
      unawaited(playback.present(req).then((o) => outcome = o));
      async.flushMicrotasks();
      expect(playback.state, isA<PlaybackPlaying>());
      async.elapse(Duration(milliseconds: req.plan.totalMs));
      expect(outcome, PresentationOutcome.completed);
      expect(playback.state, isA<PlaybackIdle>());
      playback.dispose();
    });
  });

  test(
    'token is claimed before the native reply; stop during dispatch wins',
    () {
      fakeAsync((async) {
        setUpWith(FakeHapticOutput()..gate = Completer<void>());
        unawaited(playback.refreshCapabilities());
        async.flushMicrotasks();
        PresentationOutcome? outcome;
        unawaited(
          playback
              .present(playback.prepare(_leftNow, const UserProfile()))
              .then((o) => outcome = o),
        );
        async.flushMicrotasks();
        expect(playback.state, isA<PlaybackStarting>());
        final token = output.plays.single.$2;
        playback.stop();
        async.flushMicrotasks();
        expect(outcome, PresentationOutcome.interrupted);
        expect(output.cancels, [token]);
        // The late native reply for the stopped token is ignored.
        output.gate!.complete();
        async.flushMicrotasks();
        expect(playback.state, isA<PlaybackIdle>());
        playback.dispose();
      });
    },
  );

  test('an old cancel never stops a newer cue', () {
    fakeAsync((async) {
      setUpWith(FakeHapticOutput());
      unawaited(playback.refreshCapabilities());
      async.flushMicrotasks();
      unawaited(
        playback.present(playback.prepare(_leftNow, const UserProfile())),
      );
      async.flushMicrotasks();
      final first = output.plays.last.$2;
      unawaited(
        playback.present(playback.prepare(_rightSoon, const UserProfile())),
      );
      async.flushMicrotasks();
      final second = output.plays.last.$2;
      expect(second, isNot(first));
      // Replacing cancels only the first token.
      expect(output.cancels, [first]);
      expect(playback.activeCue, _rightSoon);
      // The first cue's timer must not end the second cue.
      async.elapse(const Duration(milliseconds: 900));
      expect(playback.state, isA<PlaybackPlaying>());
      playback.dispose();
    });
  });

  test('foreground interruption stops playback with a recovery message', () {
    fakeAsync((async) {
      setUpWith(FakeHapticOutput());
      unawaited(playback.refreshCapabilities());
      async.flushMicrotasks();
      PresentationOutcome? outcome;
      unawaited(
        playback
            .present(playback.prepare(_leftNow, const UserProfile()))
            .then((o) => outcome = o),
      );
      async.flushMicrotasks();
      playback.interrupt('The app left the foreground.');
      async.flushMicrotasks();
      expect(outcome, PresentationOutcome.interrupted);
      expect(playback.state, isA<PlaybackInterrupted>());
      expect(output.cancels, hasLength(1));
      playback.dispose();
    });
  });

  group('native engine interruption (iOS stoppedHandler/resetHandler)', () {
    test('ends the owning cue as interrupted, never completed', () {
      fakeAsync((async) {
        setUpWith(FakeHapticOutput(caps: Hardware.iphone));
        unawaited(playback.refreshCapabilities());
        async.flushMicrotasks();
        final req = playback.prepare(_leftNow, const UserProfile());
        PresentationOutcome? outcome;
        unawaited(playback.present(req).then((o) => outcome = o));
        async.flushMicrotasks();
        expect(playback.state, isA<PlaybackPlaying>());

        async.elapse(const Duration(milliseconds: 400));
        output.interruptNatively(
          output.lastToken,
          'The haptic engine was reset.',
        );
        async.flushMicrotasks();
        expect(outcome, PresentationOutcome.interrupted);
        expect(
          playback.state,
          isA<PlaybackInterrupted>().having(
            (s) => s.reason,
            'reason',
            'The haptic engine was reset.',
          ),
        );
        // The Dart timer can no longer complete the cue.
        async.elapse(Duration(milliseconds: req.plan.totalMs));
        expect(outcome, PresentationOutcome.interrupted);
        expect(playback.state, isA<PlaybackInterrupted>());
        playback.dispose();
      });
    });

    test('a report for a replaced cue does not stop the newer cue', () {
      fakeAsync((async) {
        setUpWith(FakeHapticOutput(caps: Hardware.iphone));
        unawaited(playback.refreshCapabilities());
        async.flushMicrotasks();
        unawaited(
          playback.present(playback.prepare(_leftNow, const UserProfile())),
        );
        async.flushMicrotasks();
        final old = output.lastToken;
        PresentationOutcome? outcome;
        unawaited(
          playback
              .present(playback.prepare(_rightSoon, const UserProfile()))
              .then((o) => outcome = o),
        );
        async.flushMicrotasks();
        output.interruptNatively(old);
        async.flushMicrotasks();
        expect(playback.state, isA<PlaybackPlaying>());
        expect(playback.activeCue, _rightSoon);
        async.elapse(const Duration(seconds: 2));
        expect(outcome, PresentationOutcome.completed);
        playback.dispose();
      });
    });

    test('reports after stop, after completion or while dispatching a '
        'later cue are ignored', () {
      fakeAsync((async) {
        setUpWith(FakeHapticOutput(caps: Hardware.iphone));
        unawaited(playback.refreshCapabilities());
        async.flushMicrotasks();
        final req = playback.prepare(_leftNow, const UserProfile());
        unawaited(playback.present(req));
        async.flushMicrotasks();
        final first = output.lastToken;
        async.elapse(Duration(milliseconds: req.plan.totalMs));
        expect(playback.state, isA<PlaybackIdle>());
        output.interruptNatively(first);
        expect(playback.state, isA<PlaybackIdle>());

        unawaited(playback.present(req));
        async.flushMicrotasks();
        final second = output.lastToken;
        playback.stop();
        output.interruptNatively(second);
        expect(playback.state, isA<PlaybackIdle>());

        output.gate = Completer<void>();
        unawaited(playback.present(req));
        async.flushMicrotasks();
        expect(playback.state, isA<PlaybackStarting>());
        output.interruptNatively(second);
        expect(playback.state, isA<PlaybackStarting>());
        output.gate!.complete();
        async.flushMicrotasks();
        expect(playback.state, isA<PlaybackPlaying>());
        playback.dispose();
      });
    });
  });

  test('unsupported and failed native replies surface as failures', () {
    fakeAsync((async) {
      setUpWith(
        FakeHapticOutput(reply: (_) => const NativeUnsupported('No motor.')),
      );
      unawaited(playback.refreshCapabilities());
      async.flushMicrotasks();
      PresentationOutcome? outcome;
      unawaited(
        playback
            .present(playback.prepare(_leftNow, const UserProfile()))
            .then((o) => outcome = o),
      );
      async.flushMicrotasks();
      expect(outcome, PresentationOutcome.failed);
      expect(playback.state, isA<PlaybackFailed>());
      playback.dispose();
    });
  });

  test('a native fallback fails a scored presentation that needs one mode', () {
    fakeAsync((async) {
      setUpWith(
        FakeHapticOutput(
          caps: Hardware.capableAndroid,
          reply: (_) => const NativeRequested(applied: Renderer.androidTiming),
        ),
      );
      unawaited(playback.refreshCapabilities());
      async.flushMicrotasks();
      final req = playback.prepare(_leftNow, const UserProfile());
      expect(req.renderer, Renderer.androidEnvelope);
      PresentationOutcome? outcome;
      unawaited(
        playback
            .present(req, requireRenderer: Renderer.androidEnvelope)
            .then((o) => outcome = o),
      );
      async.flushMicrotasks();
      expect(outcome, PresentationOutcome.failed);
      playback.dispose();
    });
  });

  test('visual playback never calls native output', () {
    fakeAsync((async) {
      setUpWith(FakeHapticOutput(caps: Hardware.absent));
      unawaited(playback.refreshCapabilities());
      async.flushMicrotasks();
      final req = playback.prepare(_leftNow, const UserProfile());
      expect(req.renderer, Renderer.visual);
      unawaited(playback.present(req));
      async.flushMicrotasks();
      expect(playback.state, isA<PlaybackPlaying>());
      playback.stop();
      expect(output.plays, isEmpty);
      expect(output.cancels, isEmpty);
      playback.dispose();
    });
  });

  test('dispose completes the pending presentation and cancels output', () {
    fakeAsync((async) {
      setUpWith(FakeHapticOutput());
      unawaited(playback.refreshCapabilities());
      async.flushMicrotasks();
      PresentationOutcome? outcome;
      unawaited(
        playback
            .present(playback.prepare(_leftNow, const UserProfile()))
            .then((o) => outcome = o),
      );
      async.flushMicrotasks();
      playback.dispose();
      async.flushMicrotasks();
      expect(outcome, PresentationOutcome.interrupted);
      expect(output.cancels, [null]);
    });
  });
}
