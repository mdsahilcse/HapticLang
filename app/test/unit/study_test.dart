import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/domain/cue.dart';
import 'package:hapticlang/src/domain/pace_profile.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart';
import 'package:hapticlang/src/domain/results_export.dart';
import 'package:hapticlang/src/domain/study.dart';

StudyBlock _block({int seed = 1, String id = 'b1', DateTime? at}) =>
    StudyBlock.start(
      id: id,
      startedAt: at ?? DateTime.utc(2026, 12, 5, 9),
      conditions: const BlockConditions(
        mode: StudyMode.vibration,
        profile: UserProfile(),
        renderer: Renderer.androidTiming,
      ),
      random: Random(seed),
    );

Response _correct(Trial t) =>
    Response(direction: t.cue.direction, urgency: t.cue.urgency);

/// Presents, completes and answers the current trial.
StudyBlock _step(StudyBlock b, Response Function(Trial) answer) {
  final (presenting, token) = b.beginPresentation()!;
  final ready = presenting.presentationCompleted(token);
  return ready.answer(token, answer(ready.current!));
}

void main() {
  test('block has eight trials, two of each cue', () {
    final b = _block();
    expect(b.trials, hasLength(8));
    for (final c in Cue.all) {
      expect(b.trials.where((t) => t.cue == c), hasLength(2));
    }
    expect(b.position, 1);
    expect(b.scoredSlots, 8);
  });

  test('a full block of correct answers scores 8 of 8 and completes', () {
    var b = _block();
    for (var i = 0; i < 8; i++) {
      b = _step(b, _correct);
    }
    expect(b.completion, BlockCompletion.complete);
    expect(b.score.both, 8);
    expect(b.score.scored, 8);
    expect(b.score.mixUps, isEmpty);
  });

  test('premature, foreign, late and duplicate answers are ignored', () {
    final (presenting, token) = _block().beginPresentation()!;
    final r = _correct(presenting.current!);
    // Premature: still presenting.
    expect(identical(presenting.answer(token, r), presenting), isTrue);
    final ready = presenting.presentationCompleted(token);
    // Foreign token.
    expect(identical(ready.answer(token + 99, r), ready), isTrue);
    final answered = ready.answer(token, r);
    expect(answered.score.scored, 1);
    // Duplicate / late for the same token.
    expect(identical(answered.answer(token, r), answered), isTrue);
    // A second presentation cannot open while one is presenting.
    expect(presenting.beginPresentation(), isNull);
  });

  test('a stale completion cannot open answers for a newer presentation', () {
    final (p1, t1) = _block().beginPresentation()!;
    final failed = p1.presentationFailed(t1);
    final (p2, t2) = failed.beginPresentation()!;
    expect(t2, isNot(t1));
    expect(identical(p2.presentationCompleted(t1), p2), isTrue);
  });

  test('a failed presentation retries the same cue, unscored', () {
    final (presenting, token) = _block().beginPresentation()!;
    final cue = presenting.current!.cue;
    final failed = presenting.presentationFailed(token);
    expect(failed.current!.cue, cue);
    expect(failed.current!.isReplacement, isTrue);
    expect(failed.score.unscored, 1);
    expect(failed.position, 1);
    expect(failed.completion, BlockCompletion.inProgress);
  });

  test('retries are bounded; the block then ends incomplete', () {
    var b = _block();
    for (var i = 0; i <= maxReplacements; i++) {
      final (p, t) = b.beginPresentation()!;
      b = p.presentationFailed(t);
    }
    expect(b.completion, BlockCompletion.incomplete);
    expect(b.beginPresentation(), isNull);
  });

  test('stop marks the block incomplete and keeps answers', () {
    var b = _step(_block(), _correct);
    b = b.stop();
    expect(b.completion, BlockCompletion.incomplete);
    expect(b.score.scored, 1);
  });

  test('mix-ups and suggestions reflect actual confusions', () {
    var b = _block();
    for (var i = 0; i < 8; i++) {
      b = _step(
        b,
        (t) =>
            Response(direction: t.cue.direction.other, urgency: t.cue.urgency),
      );
    }
    expect(b.score.direction, 0);
    expect(b.score.urgency, 8);
    expect(b.score.mixUps.first.count, 2);
    expect(suggestFor(b), Suggestion.trySpacedPace);
  });

  test('finished blocks round-trip through strict JSON', () {
    var b = _step(_block(), _correct);
    b = b.stop();
    final back = StudyBlock.fromJson(b.toJson());
    expect(back.toJson(), b.toJson());
    expect(
      () => StudyBlock.fromJson({...b.toJson(), 'version': 1.0}),
      throwsFormatException,
    );
    expect(
      () => StudyBlock.fromJson({...b.toJson(), 'completion': 'inProgress'}),
      throwsFormatException,
    );
  });

  test('CSV export is deterministic regardless of input order', () {
    StudyBlock done(String id, int hour) {
      var b = _block(id: id, at: DateTime.utc(2026, 12, 5, hour), seed: hour);
      for (var i = 0; i < 8; i++) {
        b = _step(b, _correct);
      }
      return b;
    }

    final a = done('a', 9);
    final c = done('c', 10);
    final csv = exportCsv([c, a]);
    expect(csv, exportCsv([a, c]));
    final lines = csv.trimRight().split('\n');
    expect(lines.first, csvHeader.join(','));
    expect(lines, hasLength(1 + 16));
    expect(lines[1], startsWith('a,'));
  });
}
