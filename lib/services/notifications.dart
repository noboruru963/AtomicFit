import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'rest_auto_open.dart';

/// The seam [AppState] uses to keep the rest-timer notification in step with
/// the countdown.
///
/// The app wires [AfNotifications] in `main.dart`; tests leave it unset, which
/// makes every call a no-op.
abstract class RestTimerNotifier {
  /// Shows, or refreshes, the ongoing notification for a running countdown.
  ///
  /// When [openAppOnRestEnd] is true the rest-over alert is an alarm-style
  /// full-screen notification, so it can bring the app forward even when the
  /// phone is locked and the native background-launch fallback is unavailable.
  void showProgress({
    required String exercise,
    required DateTime endTime,
    bool openAppOnRestEnd = false,
  });

  /// Replaces the ongoing notification with the "rest over" alert.
  void showFinished({
    required String exercise,
    bool openAppOnRestEnd = false,
  });

  /// Removes the ongoing notification and its pending alert.
  void cancelProgress();

  /// Removes only the "Rest over" alert, so a running countdown notification
  /// is left alone. Called when the app comes back to the foreground.
  void cancelFinished();

  /// Schedules the native Android alarm that launches AtomicFit at rest end.
  /// Called while the timer is running and the app moves to the background.
  void scheduleAutoOpen({
    required String exercise,
    required DateTime endTime,
  });

  /// Cancels the native auto-open alarm.
  void cancelAutoOpen();
}

/// The seam [AppState] uses to keep reminders for planned workouts in the
/// operating system's alarm list.
abstract class WorkoutReminderScheduler {
  /// Schedules, or replaces, the reminder for one planned workout.
  Future<void> scheduleWorkoutReminder({
    required String scheduleId,
    required String programName,
    required DateTime when,
  });

  /// Cancels the reminder for a planned workout.
  Future<void> cancelWorkoutReminder(String scheduleId);
}

/// Local notifications: the live rest countdown, the rest-over alert and the
/// reminders for workouts scheduled from the Home calendar.
///
/// Everything here is local to the device — nothing is sent anywhere.
class AfNotifications implements RestTimerNotifier, WorkoutReminderScheduler {
  AfNotifications._();

  static final AfNotifications instance = AfNotifications._();

  static const int _restProgressId = 1002;
  static const int _restFinishedId = 1001;
  static const int _reminderBaseId = 2000;

  static const String _restProgressChannel = 'rest_timer_progress';
  // Android channels are immutable once created, so the vibration pattern
  // needs a new id to reach installs that already have the old channel.
  static const String _restFinishedChannel = 'rest_timer_v2';
  static const String _restAlarmChannel = 'rest_timer_open_app';
  static const String _reminderChannel = 'workout_reminder';
  static const String _restOverPayload = 'rest_over';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _ready = false;
  bool _pendingRestOver = false;

  /// Called when the user taps a rest-over alert or a full-screen alert opens
  /// the app. Read by `AtomFitApp` to land on Active workout.
  VoidCallback? onRestOver;

  /// Whether the plugin initialised, i.e. whether notifications can be shown.
  bool get isReady => _ready;

  /// Prepares the plugin, the time zone database and the notification
  /// channels. Safe to call more than once.
  Future<void> init() async {
    if (_ready) return;
    try {
      await _configureTimeZone();
      const InitializationSettings settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: _handleNotificationResponse,
      );
      final NotificationAppLaunchDetails? launchDetails =
          await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true &&
          launchDetails?.notificationResponse?.payload == _restOverPayload) {
        _pendingRestOver = true;
      }
      _ready = true;
    } catch (error) {
      debugPrint('AfNotifications: unavailable ($error)');
    }
  }

  void _handleNotificationResponse(NotificationResponse response) {
    if (response.payload != _restOverPayload) return;
    final VoidCallback? callback = onRestOver;
    if (callback != null) {
      callback();
    } else {
      _pendingRestOver = true;
    }
  }

  /// Returns and clears a rest-over launch that arrived during startup.
  bool takePendingRestOver() {
    final bool pending = _pendingRestOver;
    _pendingRestOver = false;
    return pending;
  }

  /// Asks for the notification permission the first time something needs it,
  /// rather than at launch, so the prompt arrives with context.
  Future<void> _ensurePermission() async {
    try {
      final AndroidFlutterLocalNotificationsPlugin? android = _android;
      if (android == null) return;
      await android.requestNotificationsPermission();
    } catch (error) {
      debugPrint('AfNotifications: permission request failed ($error)');
    }
  }

  /// Uses the device's IANA zone so scheduled reminders land on the right
  /// wall-clock time, including after a time-zone change.
  Future<void> _configureTimeZone() async {
    tz_data.initializeTimeZones();
    try {
      final TimezoneInfo info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (error) {
      debugPrint('AfNotifications: local time zone unavailable ($error)');
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  /// Requests the permissions needed by "Open AtomicFit when rest ends":
  /// notifications, full-screen alerts, exact alarms and Display over other
  /// apps (for the native background launch fallback). Each request degrades
  /// independently so a refusal never blocks the others.
  Future<void> requestAutoOpenPermissions() async {
    final AndroidFlutterLocalNotificationsPlugin? android = _android;
    if (android != null) {
      try {
        await android.requestNotificationsPermission();
      } catch (error) {
        debugPrint('AfNotifications: notification permission failed ($error)');
      }
      try {
        await android.requestFullScreenIntentPermission();
      } catch (error) {
        debugPrint('AfNotifications: full-screen permission failed ($error)');
      }
      try {
        await android.requestExactAlarmsPermission();
      } catch (error) {
        debugPrint('AfNotifications: exact-alarm permission failed ($error)');
      }
    }
    await RestAutoOpen.instance.requestOverlayPermission();
  }

  /// Whether every permission needed for the full alarm-style experience is
  /// currently granted. Used only for the explanatory toast after the flow.
  Future<bool> allAutoOpenPermissionsGranted() async {
    final Map<String, bool> status =
        await RestAutoOpen.instance.permissionStatus();
    return status['notifications'] == true &&
        status['fullScreenIntent'] == true &&
        status['exactAlarm'] == true &&
        status['overlay'] == true;
  }

  /// Exact alarms when Android allows them, otherwise the closest inexact
  /// mode, so a denied permission degrades instead of failing.
  Future<AndroidScheduleMode> _scheduleMode() async {
    try {
      final bool exact =
          await _android?.canScheduleExactNotifications() ?? false;
      return exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
    } catch (error) {
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
  }

  // ------------------------------------------------------------- rest timer

  @override
  void showProgress({
    required String exercise,
    required DateTime endTime,
    bool openAppOnRestEnd = false,
  }) {
    unawaited(_showProgress(exercise, endTime, openAppOnRestEnd));
  }

  Future<void> _showProgress(
    String exercise,
    DateTime endTime,
    bool openAppOnRestEnd,
  ) async {
    if (!_ready) return;
    try {
      await _ensurePermission();
      await _plugin.show(
        _restProgressId,
        'Rest timer',
        '$exercise · tap to go back to your workout',
        NotificationDetails(
          android: AndroidNotificationDetails(
            _restProgressChannel,
            'Rest timer (running)',
            channelDescription:
                'Live rest countdown while the app is in the background.',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            silent: true,
            showWhen: true,
            // A countdown driven by the OS: no per-second work in Dart and it
            // keeps ticking when the app is backgrounded or killed.
            when: endTime.millisecondsSinceEpoch,
            usesChronometer: true,
            chronometerCountDown: true,
            category: AndroidNotificationCategory.stopwatch,
          ),
        ),
      );
      await _scheduleRestFinished(exercise, endTime, openAppOnRestEnd);
    } catch (error) {
      debugPrint('AfNotifications: rest notification failed ($error)');
    }
  }

  /// Backstop for when Android kills the app before the countdown ends: the
  /// alert still fires at the right time.
  Future<void> _scheduleRestFinished(
    String exercise,
    DateTime endTime,
    bool openAppOnRestEnd,
  ) async {
    if (!endTime.isAfter(DateTime.now())) return;
    // The native AlarmManager launches the app exactly at rest end when the
    // preference is on. Keep this notification as a delayed fallback for when
    // Display over other apps was not granted, so it cannot race the launch.
    final DateTime scheduleAt =
        openAppOnRestEnd ? endTime.add(const Duration(seconds: 2)) : endTime;
    await _plugin.zonedSchedule(
      _restFinishedId,
      'Rest over',
      'Time for your next set of $exercise.',
      tz.TZDateTime.from(scheduleAt, tz.local),
      _finishedDetails(openAppOnRestEnd),
      androidScheduleMode: await _scheduleMode(),
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: _restOverPayload,
    );
  }

  @override
  void showFinished({
    required String exercise,
    bool openAppOnRestEnd = false,
  }) {
    unawaited(_showFinished(exercise, openAppOnRestEnd));
  }

  Future<void> _showFinished(String exercise, bool openAppOnRestEnd) async {
    if (!_ready) return;
    final bool background =
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;
    try {
      // The scheduled backstop is no longer needed: either this call shows the
      // alert, or the screen is on top and shows the toast instead.
      await _plugin.cancel(_restProgressId);
      if (openAppOnRestEnd && background) {
        // The native alarm is launching the app right now. Leave the delayed
        // notification fallback in place; resuming the app cancels it, and it
        // only fires if the native launch was blocked.
        return;
      }
      await _plugin.cancel(_restFinishedId);
      if (!background) return;
      await _ensurePermission();
      await _plugin.show(
        _restFinishedId,
        'Rest over',
        'Time for your next set of $exercise.',
        _finishedDetails(openAppOnRestEnd),
        payload: _restOverPayload,
      );
    } catch (error) {
      debugPrint('AfNotifications: rest alert failed ($error)');
    }
  }

  NotificationDetails _finishedDetails(bool openAppOnRestEnd) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          openAppOnRestEnd ? _restAlarmChannel : _restFinishedChannel,
          openAppOnRestEnd ? 'Rest timer (open app)' : 'Rest timer',
          channelDescription: 'Alerts when a rest period finishes.',
          importance: openAppOnRestEnd ? Importance.max : Importance.high,
          priority: openAppOnRestEnd ? Priority.max : Priority.high,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: openAppOnRestEnd,
          // Background rest has to be felt too: a short vibration pattern on
          // the channel, independent of whether the in-app haptics fired.
          enableVibration: true,
          vibrationPattern: Int64List.fromList(<int>[0, 400, 200, 400]),
        ),
      );

  @override
  void scheduleAutoOpen({
    required String exercise,
    required DateTime endTime,
  }) {
    unawaited(
      RestAutoOpen.instance.scheduleRestEnd(
        exercise: exercise,
        when: endTime,
      ),
    );
  }

  @override
  void cancelAutoOpen() {
    unawaited(RestAutoOpen.instance.cancelRestEnd());
  }

  @override
  void cancelProgress() {
    unawaited(_cancelProgress());
  }

  Future<void> _cancelProgress() async {
    if (!_ready) return;
    try {
      await _plugin.cancel(_restProgressId);
      await _plugin.cancel(_restFinishedId);
    } catch (error) {
      debugPrint('AfNotifications: cancel failed ($error)');
    }
  }

  @override
  void cancelFinished() {
    unawaited(_cancelFinished());
  }

  Future<void> _cancelFinished() async {
    if (!_ready) return;
    try {
      await _plugin.cancel(_restFinishedId);
    } catch (error) {
      debugPrint('AfNotifications: cancel finished failed ($error)');
    }
  }

  // ------------------------------------------------------- workout reminder

  /// Schedules (or reschedules) the reminder for one planned workout.
  @override
  Future<void> scheduleWorkoutReminder({
    required String scheduleId,
    required String programName,
    required DateTime when,
  }) async {
    if (!_ready || !when.isAfter(DateTime.now())) return;
    try {
      await _ensurePermission();
      await _plugin.zonedSchedule(
        _reminderId(scheduleId),
        'Time to train',
        '$programName is scheduled for now. Log it. Keep going.',
        tz.TZDateTime.from(when, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _reminderChannel,
            'Workout reminders',
            channelDescription: 'Reminders for the workouts you scheduled.',
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
          ),
        ),
        androidScheduleMode: await _scheduleMode(),
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'workout:$scheduleId',
      );
    } catch (error) {
      debugPrint('AfNotifications: reminder failed ($error)');
    }
  }

  /// Cancels the reminder for a planned workout.
  @override
  Future<void> cancelWorkoutReminder(String scheduleId) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(_reminderId(scheduleId));
    } catch (error) {
      debugPrint('AfNotifications: reminder cancel failed ($error)');
    }
  }

  /// A stable notification id for a scheduled workout.
  int _reminderId(String scheduleId) =>
      _reminderBaseId + (scheduleId.hashCode & 0x7fffffff);
}
