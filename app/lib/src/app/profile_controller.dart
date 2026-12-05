/// User-controlled learning profile, persisted locally.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../domain/pace_profile.dart';
import 'local_store.dart';
import 'playback_controller.dart';
import 'study_controller.dart';

class ProfileController extends ChangeNotifier {
  ProfileController(this._store);

  final LocalStore _store;

  UserProfile _profile = const UserProfile();
  String? _problem;
  bool _loaded = false;

  UserProfile get profile => _profile;
  bool get loaded => _loaded;

  /// A load or save problem to show in Settings, if any.
  String? get problem => _problem;

  Future<void> load() async {
    final result = await _store.loadProfile();
    _profile = result.value ?? const UserProfile();
    _problem = result.problem;
    _loaded = true;
    notifyListeners();
  }

  Future<void> setPace(Pace pace) => _update(_profile.copyWith(pace: pace));

  Future<void> setContext(CarryContext context) =>
      _update(_profile.copyWith(context: context));

  Future<void> setStrength(Strength strength) =>
      _update(_profile.copyWith(strength: strength));

  Future<void> confirmSample({required bool comfortable}) =>
      _update(_profile.copyWith(sampleConfirmed: comfortable));

  Future<void> _update(UserProfile next) async {
    if (next == _profile) return;
    _profile = next;
    notifyListeners();
    try {
      await _store.saveProfile(next);
      if (_problem != null) {
        _problem = null;
        notifyListeners();
      }
    } on Exception catch (e) {
      _problem = 'Your settings could not be saved: $e';
      notifyListeners();
    }
  }
}

/// Makes the app controllers available to the widget tree.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.playback,
    required this.profile,
    required this.study,
    required super.child,
  });

  final PlaybackController playback;
  final ProfileController profile;
  final StudyController study;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope missing above $context');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      playback != oldWidget.playback ||
      profile != oldWidget.profile ||
      study != oldWidget.study;
}

/// Fire-and-forget helper for UI callbacks that start async work.
void fireAndForget(Future<void> future) => unawaited(future);
