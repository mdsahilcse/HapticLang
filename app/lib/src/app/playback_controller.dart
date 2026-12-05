/// One playback controller for practice, samples and scored presentations.
///
/// Race rules:
/// - A presentation claims its token *before* awaiting native dispatch.
/// - Stop, replacement, lifecycle interruption and disposal invalidate the
///   token; a late native reply for an old token is ignored.
/// - Native cancel is token-scoped, so an old stop cannot end a newer cue.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/cue.dart';
import '../domain/device_capabilities.dart';
import '../domain/pace_profile.dart';
import '../domain/playback_adapter.dart';
import '../domain/timing_plan.dart';
import '../platform/haptic_output.dart';

enum PresentationOutcome { completed, interrupted, failed }

sealed class PlaybackState {
  const PlaybackState();
}

final class PlaybackIdle extends PlaybackState {
  const PlaybackIdle();
}

/// Token claimed; waiting for the native adapter to accept the request.
final class PlaybackStarting extends PlaybackState {
  const PlaybackStarting(this.token, this.request);
  final int token;
  final PlaybackRequest request;
}

final class PlaybackPlaying extends PlaybackState {
  const PlaybackPlaying(this.token, this.request, this.applied);
  final int token;
  final PlaybackRequest request;

  /// Renderer actually used (native may fall back).
  final Renderer applied;
}

final class PlaybackInterrupted extends PlaybackState {
  const PlaybackInterrupted(this.reason);
  final String reason;
}

final class PlaybackFailed extends PlaybackState {
  const PlaybackFailed(this.message);
  final String message;
}

class PlaybackController extends ChangeNotifier {
  PlaybackController(this._output) {
    _nativeStops = _output.interruptions.listen(_onNativeInterruption);
  }

  final HapticOutput _output;
  late final StreamSubscription<NativeInterruption> _nativeStops;

  DeviceCapabilities _caps = const DeviceCapabilities.none();
  bool _capsLoaded = false;
  PlaybackState _state = const PlaybackIdle();
  int _token = 0;
  Timer? _timer;
  Completer<PresentationOutcome>? _pending;
  bool _disposed = false;

  PlaybackRequest? _lastRequest;
  Renderer? _lastApplied;
  String? _lastDetail;

  DeviceCapabilities get capabilities => _caps;
  bool get capabilitiesLoaded => _capsLoaded;
  PlaybackState get state => _state;
  bool get isBusy =>
      _state is PlaybackStarting || _state is PlaybackPlaying;

  /// The cue currently starting or playing, if any.
  Cue? get activeCue => switch (_state) {
    PlaybackStarting(:final request) ||
    PlaybackPlaying(:final request) => request.plan.cue,
    _ => null,
  };

  /// Requested vs applied settings of the last dispatched cue (debugging).
  PlaybackRequest? get lastRequest => _lastRequest;
  Renderer? get lastApplied => _lastApplied;
  String? get lastDetail => _lastDetail;

  /// Reads capabilities from the native adapter. Called at launch and on
  /// resume, since output can change (e.g. haptics disabled in settings).
  Future<void> refreshCapabilities() async {
    final caps = await _output.capabilities();
    if (_disposed) return;
    _caps = caps;
    _capsLoaded = true;
    notifyListeners();
  }

  /// Encodes [cue] for [profile] and adapts it to [caps] (default: current).
  PlaybackRequest prepare(
    Cue cue,
    UserProfile profile, {
    DeviceCapabilities? caps,
  }) => adaptPlayback(
    encodeCue(cue, TimingSpec.forProfile(profile)),
    profile,
    caps ?? _caps,
  );

  /// Presents [request]. Completes when it ends, is interrupted, or fails.
  /// With [requireRenderer], a native fallback to another renderer counts
  /// as a failure (scored blocks keep one output mode).
  ///
  /// The returned future is the claimed completer, so a stop or lifecycle
  /// interruption resolves it immediately even while the native reply is
  /// still outstanding.
  Future<PresentationOutcome> present(
    PlaybackRequest request, {
    Renderer? requireRenderer,
  }) {
    _stop(const PlaybackIdle());
    final token = ++_token;
    final completer = Completer<PresentationOutcome>();
    _pending = completer;
    _setState(PlaybackStarting(token, request));
    _lastRequest = request;
    _lastApplied = null;
    _lastDetail = null;
    if (request.renderer.vibrates) {
      unawaited(_dispatch(token, request, requireRenderer));
    } else {
      _startTimer(token, request, Renderer.visual);
    }
    return completer.future;
  }

  Future<void> _dispatch(
    int token,
    PlaybackRequest request,
    Renderer? requireRenderer,
  ) async {
    final NativeResult result;
    try {
      result = await _output.play(request, token);
    } on Exception catch (e) {
      if (token == _token && !_disposed) _fail('Vibration failed. $e');
      return;
    }
    // Stopped, replaced, interrupted or disposed while waiting: ignore.
    if (token != _token || _disposed) return;
    switch (result) {
      case NativeRequested(:final applied, :final detail):
        _lastApplied = applied;
        _lastDetail = detail;
        if (requireRenderer != null && applied != requireRenderer) {
          unawaited(_output.cancel(token: token));
          _fail('The vibration mode changed during the test.');
          return;
        }
        _startTimer(token, request, applied);
      case NativeUnsupported(:final reason):
        _fail('This phone did not vibrate. $reason');
      case NativeFailed(:final message):
        _fail('Vibration failed. $message');
    }
  }

  void _startTimer(int token, PlaybackRequest request, Renderer applied) {
    _lastApplied = applied;
    _setState(PlaybackPlaying(token, request, applied));
    _timer = Timer(Duration(milliseconds: request.plan.totalMs), () {
      if (token != _token) return;
      _complete(PresentationOutcome.completed, const PlaybackIdle());
    });
  }

  void _fail(String message) {
    _token++;
    _complete(PresentationOutcome.failed, PlaybackFailed(message));
  }

  /// User stop.
  void stop() => _stop(const PlaybackIdle());

  /// App backgrounded or otherwise interrupted.
  void interrupt(String reason) {
    if (!isBusy) return;
    _stop(PlaybackInterrupted(reason));
  }

  /// The native side stopped the cue itself (e.g. the iOS haptic engine was
  /// stopped or reset). Only the presentation that owns [event.token] is
  /// ended, and it ends as interrupted, never completed. Reports for a
  /// stopped, replaced or finished cue are ignored.
  void _onNativeInterruption(NativeInterruption event) {
    if (_disposed || !isBusy || event.token != _token) return;
    _token++;
    _complete(
      PresentationOutcome.interrupted,
      PlaybackInterrupted(event.reason),
    );
  }

  void clearMessage() {
    if (_state is PlaybackFailed || _state is PlaybackInterrupted) {
      _setState(const PlaybackIdle());
    }
  }

  void _stop(PlaybackState next) {
    final current = _state;
    final vibrating = switch (current) {
      PlaybackStarting(:final request) ||
      PlaybackPlaying(:final request) => request.renderer.vibrates,
      _ => false,
    };
    if (!isBusy) {
      if (next is! PlaybackIdle) _setState(next);
      return;
    }
    final token = _token;
    _token++;
    _complete(PresentationOutcome.interrupted, next);
    if (vibrating) unawaited(_output.cancel(token: token));
  }

  void _complete(PresentationOutcome outcome, PlaybackState next) {
    _timer?.cancel();
    _timer = null;
    final pending = _pending;
    _pending = null;
    _setState(next);
    if (pending != null && !pending.isCompleted) pending.complete(outcome);
  }

  void _setState(PlaybackState next) {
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
