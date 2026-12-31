import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android bridge for the "Open AtomicFit when rest ends" preference.
///
/// The notifications channel handles the full-screen alert fallback; this
/// bridge owns the native `AlarmManager` launch (which needs the Display over
/// other apps permission to start an activity from the background) and the
/// incoming "rest ended" intent that brings the app to Active workout.
class RestAutoOpen {
  RestAutoOpen._();

  static final RestAutoOpen instance = RestAutoOpen._();

  static const MethodChannel _channel =
      MethodChannel('com.example.atomfit/rest_auto_open');

  bool _initialized = false;
  bool _pendingRestEnd = false;

  /// Called when the native alarm launched or resumed the app at rest end.
  VoidCallback? onRestEnd;

  /// Wires the platform channel and consumes a cold-start rest-end intent.
  ///
  /// Safe to call more than once. On platforms or test hosts without the
  /// channel every method degrades to a no-op/false.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler(_handleMethodCall);
    try {
      final bool launched =
          await _channel.invokeMethod<bool>('consumeRestEndIntent') ?? false;
      if (launched) _pendingRestEnd = true;
    } on MissingPluginException {
      // Desktop/widget tests have no native side.
    } catch (error) {
      debugPrint('RestAutoOpen: init failed ($error)');
    }
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'restEnded') {
      final VoidCallback? callback = onRestEnd;
      if (callback != null) {
        callback();
      } else {
        _pendingRestEnd = true;
      }
    }
  }

  /// Returns and clears a rest-end intent that arrived before the UI was ready.
  bool takePendingRestEnd() {
    final bool pending = _pendingRestEnd;
    _pendingRestEnd = false;
    return pending;
  }

  Future<bool> hasOverlayPermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasOverlayPermission') ?? false;
    } catch (error) {
      debugPrint('RestAutoOpen: overlay check failed ($error)');
      return false;
    }
  }

  Future<bool> requestOverlayPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestOverlayPermission') ??
          false;
    } catch (error) {
      debugPrint('RestAutoOpen: overlay request failed ($error)');
      return false;
    }
  }

  Future<void> scheduleRestEnd({
    required String exercise,
    required DateTime when,
  }) async {
    try {
      await _channel.invokeMethod<void>('scheduleRestEnd', <String, Object?>{
        'whenMillis': when.millisecondsSinceEpoch,
        'exercise': exercise,
      });
    } catch (error) {
      debugPrint('RestAutoOpen: schedule failed ($error)');
    }
  }

  Future<void> cancelRestEnd() async {
    try {
      await _channel.invokeMethod<void>('cancelRestEnd');
    } catch (error) {
      debugPrint('RestAutoOpen: cancel failed ($error)');
    }
  }

  /// Permission snapshot used after the settings flow to explain the fallback.
  Future<Map<String, bool>> permissionStatus() async {
    try {
      final dynamic raw =
          await _channel.invokeMethod<dynamic>('autoOpenPermissionStatus');
      if (raw is Map) {
        return <String, bool>{
          for (final MapEntry<dynamic, dynamic> entry in raw.entries)
            entry.key.toString(): entry.value == true,
        };
      }
    } catch (error) {
      debugPrint('RestAutoOpen: permission status failed ($error)');
    }
    return const <String, bool>{};
  }
}
