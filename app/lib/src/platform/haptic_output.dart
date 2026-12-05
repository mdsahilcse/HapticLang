/// Small platform-output adapter. Everything native sits behind
/// [HapticOutput]; the rest of the app never touches a channel directly.
///
/// Channel `dev.hapticlang/haptics` (StandardMethodCodec):
/// - `capabilities` → map parsed by [DeviceCapabilities.fromNative]
/// - `play` → [PlaybackRequest.toChannelArgs] (includes `token`), returns
///   `{status: requested|unsupported, applied: <Renderer.name>, detail}`
/// - `cancel` `{token: int?}` → null. Native ignores a token that is not
///   the one currently playing, so an old stop cannot end a newer cue.
///   A null token stops everything (lifecycle).
/// - Native → Dart `playbackInterrupted` `{token, reason}`: the system
///   stopped the cue (iOS engine stop or reset). Sent on the main thread.
///
/// A successful `play` is a software playback request only. Physical output
/// and latency need observation on a real phone.
library;

import 'dart:async';

import 'package:flutter/services.dart';

import '../domain/device_capabilities.dart';
import '../domain/playback_adapter.dart';

sealed class NativeResult {
  const NativeResult();
}

final class NativeRequested extends NativeResult {
  const NativeRequested({required this.applied, this.detail = ''});

  /// Renderer the native side actually used (may be a fallback).
  final Renderer applied;
  final String detail;
}

final class NativeUnsupported extends NativeResult {
  const NativeUnsupported(this.reason);
  final String reason;
}

final class NativeFailed extends NativeResult {
  const NativeFailed(this.message);
  final String message;
}

/// The native side stopped the cue for [token] on its own (for example the
/// iOS haptic engine was stopped or reset by the system).
final class NativeInterruption {
  const NativeInterruption({required this.token, required this.reason});
  final int token;
  final String reason;
}

abstract interface class HapticOutput {
  Future<DeviceCapabilities> capabilities();
  Future<NativeResult> play(PlaybackRequest request, int token);

  /// Sends prepared `play` arguments (used by full haptic sequences, which
  /// carry per-pulse arrays). [requested] is the renderer asked for.
  Future<NativeResult> playArgs(Map<String, Object?> args, Renderer requested);
  Future<void> cancel({int? token});

  /// System-initiated stops reported by the native adapter.
  Stream<NativeInterruption> get interruptions;
}

final class MethodChannelHapticOutput implements HapticOutput {
  MethodChannelHapticOutput({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('dev.hapticlang/haptics') {
    _channel.setMethodCallHandler(_onNativeCall);
  }

  final MethodChannel _channel;
  final StreamController<NativeInterruption> _interruptions =
      StreamController.broadcast();

  @override
  Stream<NativeInterruption> get interruptions => _interruptions.stream;

  /// Native → Dart: `playbackInterrupted {token: int, reason: String}`.
  /// Malformed calls are ignored; they can never mark a cue as played.
  Future<void> _onNativeCall(MethodCall call) async {
    if (call.method != 'playbackInterrupted') {
      throw MissingPluginException('Unknown native call ${call.method}');
    }
    final event = parseNativeInterruption(call.arguments);
    if (event != null) _interruptions.add(event);
  }

  @override
  Future<DeviceCapabilities> capabilities() async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'capabilities',
      );
      return DeviceCapabilities.fromNative(raw);
    } on MissingPluginException {
      return const DeviceCapabilities.none();
    } on PlatformException {
      return const DeviceCapabilities.none();
    }
  }

  @override
  Future<NativeResult> play(PlaybackRequest request, int token) =>
      playArgs(request.toChannelArgs(token), request.renderer);

  @override
  Future<NativeResult> playArgs(
    Map<String, Object?> args,
    Renderer requested,
  ) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'play',
        args,
      );
      return parseNativeResult(raw, requested);
    } on MissingPluginException {
      return const NativeUnsupported('No vibration support on this device.');
    } on PlatformException catch (e) {
      return NativeFailed(e.message ?? e.code);
    }
  }

  @override
  Future<void> cancel({int? token}) async {
    try {
      await _channel.invokeMethod<void>('cancel', {'token': token});
    } on MissingPluginException {
      // Nothing native to cancel.
    } on PlatformException {
      // Best effort; the controller already stopped the presentation.
    }
  }
}

/// Validates a native interruption report. Exposed for tests.
NativeInterruption? parseNativeInterruption(Object? raw) {
  if (raw is! Map) return null;
  final token = raw['token'];
  final reason = raw['reason'];
  if (token is! int) return null;
  return NativeInterruption(
    token: token,
    reason: reason is String && reason.isNotEmpty
        ? reason
        : 'The phone stopped the vibration.',
  );
}

/// Validates the native play reply. Exposed for tests.
NativeResult parseNativeResult(Map<Object?, Object?>? raw, Renderer requested) {
  final status = raw?['status'];
  final detail = raw?['detail'];
  final text = detail is String ? detail : '';
  switch (status) {
    case 'requested':
      final applied = Renderer.values
          .where((r) => r.name == raw?['applied'])
          .firstOrNull;
      return NativeRequested(applied: applied ?? requested, detail: text);
    case 'unsupported':
      return NativeUnsupported(text.isEmpty ? 'Vibration unavailable.' : text);
    default:
      return NativeFailed('Unexpected reply from the vibration service.');
  }
}
