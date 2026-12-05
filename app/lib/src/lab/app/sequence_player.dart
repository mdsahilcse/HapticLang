/// Plays full haptic sequences through the shared native adapter.
///
/// Same race rules as the single-cue [PlaybackController]: a presentation
/// claims its token before awaiting native dispatch; stop, replacement and
/// lifecycle interruption invalidate it; late replies are ignored. Tokens
/// start at a high offset so they never collide with the cue controller's
/// tokens on the token-scoped native cancel.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/playback_controller.dart' show PresentationOutcome;
import '../../domain/playback_adapter.dart' show Renderer;
import '../../platform/haptic_output.dart';
import '../domain/sequence_adapter.dart';

sealed class SequenceState {
  const SequenceState();
}

final class SequenceIdle extends SequenceState {
  const SequenceIdle();
}

final class SequencePlaying extends SequenceState {
  const SequencePlaying(this.token, this.request, this.applied);
  final int token;
  final SequenceRequest request;

  /// Null while the native adapter has not answered yet.
  final Renderer? applied;
}

final class SequenceStopped extends SequenceState {
  const SequenceStopped(this.reason, {this.failed = false});
  final String reason;
  final bool failed;
}

class SequencePlayer extends ChangeNotifier {
  SequencePlayer(this._output) {
    _nativeStops = _output.interruptions.listen(_onNative);
  }

  static const int tokenBase = 1 << 24;

  final HapticOutput _output;
  late final StreamSubscription<NativeInterruption> _nativeStops;
  SequenceState _state = const SequenceIdle();
  int _token = tokenBase;
  Timer? _timer;
  Completer<PresentationOutcome>? _pending;
  bool _disposed = false;
  String? _lastDetail;

  SequenceState get state => _state;
  bool get isBusy => _state is SequencePlaying;
  String? get lastDetail => _lastDetail;

  /// Token of the active presentation, for drawing a moving cursor.
  int? get activeToken => switch (_state) {
    SequencePlaying(:final token) => token,
    _ => null,
  };

  SequenceRequest? get activeRequest => switch (_state) {
    SequencePlaying(:final request) => request,
    _ => null,
  };

  /// Presents [request]; completes when it ends, is stopped or fails.
  /// With [requireRenderer], a native fallback counts as a failure so a
  /// scored session keeps one output mode.
  Future<PresentationOutcome> present(
    SequenceRequest request, {
    Renderer? requireRenderer,
  }) {
    _stop(const SequenceIdle());
    final token = ++_token;
    final completer = Completer<PresentationOutcome>();
    _pending = completer;
    _lastDetail = null;
    if (request.renderer.vibrates) {
      _set(SequencePlaying(token, request, null));
      unawaited(_dispatch(token, request, requireRenderer));
    } else {
      _startTimer(token, request, Renderer.visual);
    }
    return completer.future;
  }

  Future<void> _dispatch(
    int token,
    SequenceRequest request,
    Renderer? requireRenderer,
  ) async {
    final NativeResult result;
    try {
      result = await _output.playArgs(
        request.toChannelArgs(token),
        request.renderer,
      );
    } on Exception catch (e) {
      if (token == _token && !_disposed) _fail('Vibration failed. $e');
      return;
    }
    if (token != _token || _disposed) return;
    switch (result) {
      case NativeRequested(:final applied, :final detail):
        _lastDetail = detail;
        if (requireRenderer != null && applied != requireRenderer) {
          unawaited(_output.cancel(token: token));
          _fail('The vibration mode changed during the session.');
          return;
        }
        _startTimer(token, request, applied);
      case NativeUnsupported(:final reason):
        _fail('This phone did not vibrate. $reason');
      case NativeFailed(:final message):
        _fail('Vibration failed. $message');
    }
  }

  void _startTimer(int token, SequenceRequest request, Renderer applied) {
    _set(SequencePlaying(token, request, applied));
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: request.totalMs), () {
      if (token != _token) return;
      _complete(PresentationOutcome.completed, const SequenceIdle());
    });
  }

  void _fail(String message) {
    _token++;
    _complete(
      PresentationOutcome.failed,
      SequenceStopped(message, failed: true),
    );
  }

  void stop() => _stop(const SequenceIdle());

  void interrupt(String reason) {
    if (!isBusy) return;
    _stop(SequenceStopped(reason));
  }

  void clearMessage() {
    if (_state is SequenceStopped) _set(const SequenceIdle());
  }

  void _onNative(NativeInterruption e) {
    if (_disposed || !isBusy || e.token != _token) return;
    _token++;
    _complete(PresentationOutcome.interrupted, SequenceStopped(e.reason));
  }

  void _stop(SequenceState next) {
    final current = _state;
    if (current is! SequencePlaying) {
      if (next is! SequenceIdle) _set(next);
      return;
    }
    final token = _token;
    _token++;
    _complete(PresentationOutcome.interrupted, next);
    if (current.request.renderer.vibrates) {
      unawaited(_output.cancel(token: token));
    }
  }

  void _complete(PresentationOutcome outcome, SequenceState next) {
    _timer?.cancel();
    _timer = null;
    final pending = _pending;
    _pending = null;
    _set(next);
    if (pending != null && !pending.isCompleted) pending.complete(outcome);
  }

  void _set(SequenceState next) {
    _state = next;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    final wasBusy = isBusy;
    _token++;
    _disposed = true;
    unawaited(_nativeStops.cancel());
    _timer?.cancel();
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.isCompleted) {
      pending.complete(PresentationOutcome.interrupted);
    }
    if (wasBusy) unawaited(_output.cancel());
    super.dispose();
  }
}
