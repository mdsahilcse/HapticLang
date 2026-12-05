/// Owns the active recognition block and the persisted history.
///
/// Presentation, answers and stops are bound to presentation tokens so a
/// late, foreign or duplicate event cannot change the score.
library;

import 'dart:math';

import 'package:flutter/foundation.dart';

import '../domain/pace_profile.dart';
import '../domain/playback_adapter.dart';
import '../domain/study.dart';
import 'local_store.dart';
import 'playback_controller.dart';

class StudyController extends ChangeNotifier {
  StudyController(this._store, {this.random, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final LocalStore _store;

  /// Injectable for deterministic trial order in tests.
  final Random? random;
  final DateTime Function() _clock;

  StudyBlock? _active;
  List<StudyBlock> _history = [];
  String? _problem;
  int _blockCounter = 0;

  /// Token of the presentation currently open, if any.
  int? _openToken;

  StudyBlock? get active => _active;
  int? get openToken => _openToken;
  String? get problem => _problem;

  /// Finished blocks, newest first.
  List<StudyBlock> get history => List.unmodifiable(_history.reversed);

  List<StudyBlock> historyFor(StudyMode mode) => [
    for (final b in history)
      if (b.conditions.mode == mode) b,
  ];

  StudyBlock? get latest => _history.isEmpty ? null : _history.last;

  Future<void> load() async {
    final result = await _store.loadBlocks();
    _history = List.of(result.value);
    _problem = result.problem;
    notifyListeners();
  }

  /// Starts a block, freezing [profile] and [renderer] for all eight cues.
  void start(UserProfile profile, Renderer renderer) {
    final mode = renderer.vibrates
        ? StudyMode.vibration
        : StudyMode.screenPractice;
    final now = _clock();
    _active = StudyBlock.start(
      id: 'b${now.microsecondsSinceEpoch}-${_blockCounter++}',
      startedAt: now,
      conditions: BlockConditions(
        mode: mode,
        profile: profile,
        renderer: renderer,
      ),
      random: random,
    );
    _openToken = null;
    notifyListeners();
  }

  /// Presents the current trial through [playback] and records the outcome.
  /// Returns false if no trial could be claimed (already presenting).
  Future<bool> presentCurrent(PlaybackController playback) async {
    final block = _active;
    if (block == null) return false;
    final claimed = block.beginPresentation();
    if (claimed == null) return false;
    final (next, token) = claimed;
    _active = next;
    _openToken = token;
    notifyListeners();

    final c = next.conditions;
    final trial = next.current!;
    final request = playback.prepare(trial.cue, c.profile);
    final outcome = await playback.present(
      request,
      requireRenderer: c.renderer,
    );

    final now = _active;
    if (now == null || _openToken != token) return true;
    switch (outcome) {
      case PresentationOutcome.completed:
        _active = now.presentationCompleted(token);
      case PresentationOutcome.interrupted || PresentationOutcome.failed:
        _openToken = null;
        _apply(now.presentationFailed(token));
        return true;
    }
    notifyListeners();
    return true;
  }

  /// Records one answer for the open presentation. Ignored unless the
  /// presentation finished and has not been answered yet.
  void answer(int token, Response response) {
    final block = _active;
    if (block == null || token != _openToken) return;
    final next = block.answer(token, response);
    if (identical(next, block)) return;
    _openToken = null;
    _apply(next);
  }

  void stop() {
    final block = _active;
    if (block == null) return;
    _openToken = null;
    _apply(block.stop());
  }

  Future<void> clearHistory() async {
    _history = [];
    notifyListeners();
    await _persist();
  }

  void _apply(StudyBlock next) {
    if (next.isFinished) {
      _active = null;
      _history = [..._history, next];
      notifyListeners();
      _persistAndReport();
    } else {
      _active = next;
      notifyListeners();
    }
  }

  void _persistAndReport() {
    _persist().then(
      (_) {},
      onError: (Object e) {
        _problem = 'Your result could not be saved: $e';
        notifyListeners();
      },
    );
  }

  Future<void> _persist() => _store.saveBlocks(_history);
}
