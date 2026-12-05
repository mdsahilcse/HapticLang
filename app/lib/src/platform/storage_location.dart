/// Finds the app's private storage directory through the same native
/// channel as the haptics adapter, so no extra plugin is needed.
///
/// Android: `Context.filesDir`. iOS: Application Support. Both are private
/// to the app; nothing is uploaded.
library;

import 'dart:io';

import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('dev.hapticlang/haptics');

/// Returns the private data directory, or null when no native host exists
/// (tests), in which case the caller keeps results for this session only.
Future<Directory?> appDataDirectory() async {
  try {
    final path = await _channel.invokeMethod<String>('storageDirectory');
    if (path == null || path.isEmpty) return null;
    return Directory('$path/hapticlang');
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}
