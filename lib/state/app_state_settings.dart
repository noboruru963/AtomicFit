part of 'app_state.dart';

/// Theme, device behaviour, and input-method actions for [AppState].
extension AppStateSettings on AppState {
  // -------------------------------------------------------------- settings

  void setThemeExplicit(bool dark) {
    isDarkMode = dark;
    unawaited(persist());
    notifyStateChanged();
  }

  void toggleDeviceSetting(String key) {
    switch (key) {
      case 'bellSound':
        settings = settings.copyWith(bellSound: !settings.bellSound);
        break;
      case 'restNotifications':
        settings = settings.copyWith(
          restNotifications: !settings.restNotifications,
        );
        break;
      case 'openAppOnRestEnd':
        settings = settings.copyWith(
          openAppOnRestEnd: !settings.openAppOnRestEnd,
        );
        break;
      case 'sensorAutoDetect':
        settings = settings.copyWith(
          sensorAutoDetect: !settings.sensorAutoDetect,
        );
        break;
      case 'voiceLogging':
        settings = settings.copyWith(voiceLogging: !settings.voiceLogging);
        break;
      case 'lockscreenWidget':
        settings = settings.copyWith(
          lockscreenWidget: !settings.lockscreenWidget,
        );
        break;
      case 'hapticFeedback':
        settings = settings.copyWith(hapticFeedback: !settings.hapticFeedback);
        break;
      case 'autoMicroClassifier':
        settings = settings.copyWith(
          autoMicroClassifier: !settings.autoMicroClassifier,
        );
        break;
    }
    unawaited(persist());
    showToast('Updated $key preference', kind: ToastKind.info);
  }

  void switchInputMethod(String method) {
    activeWorkout = activeWorkout.copyWith(inputMethod: method);
    unawaited(persist());
    notifyStateChanged();
  }
}
