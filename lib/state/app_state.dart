import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../data/db/catalogue.dart';
import '../data/db/exercise_repository.dart';
import '../data/db/password_hasher.dart';
import '../data/seed_data.dart';
import '../data/store.dart';
import '../models/app_account.dart';
import '../models/app_models.dart';
import '../services/personal_details_validation.dart';
import '../services/notifications.dart';
import '../services/rest_alerts.dart';
import '../services/speech_source.dart';
import '../strings.dart';
import 'calendar.dart';
import 'micro_classifier.dart';
import 'rules.dart';
import 'voice_commands.dart';

enum ToastKind { success, info, danger }

/// What [AppState.applyVoiceCommand] did with one voice-log line.
enum VoiceOutcome {
  /// The rep count changed (added, removed or set) and nothing was saved.
  adjusted,

  /// The set was saved through the single Save-Set path.
  saved,

  /// The line was not one of the instruction strings; nothing changed.
  unknown,

  /// The line was understood but the set could not be saved (see `error`).
  rejected,
}

/// The outcome of [AppState.applyVoiceCommand].
class VoiceCommandResult {
  const VoiceCommandResult(this.outcome, {this.error});

  final VoiceOutcome outcome;

  /// Validation message for [VoiceOutcome.rejected], otherwise `null`.
  final String? error;
}

/// The demo line older drafts kept in the voice box. It is dropped on restore
/// so a resumed workout starts with an empty input.
const String _legacyVoiceText = 'add 10 reps';

/// The application state, ported 1:1 from the web prototype's global
/// `appState` object (`index.html` lines 667-764) plus its handlers.
///
/// Screens read from this object and call the methods below; nothing else
/// mutates application data.
///
/// Every mutating method follows the same shape: change the field, call
/// [persist] (usually through `unawaited`), then [notifyListeners] and — when
/// the user needs feedback — [showToast].
///
/// Debugging pointers:
/// * a screen that does not update usually misses `notifyListeners()`;
/// * a change that disappears after a restart is missing from [persist] or
///   from `SqliteStore.write`;
/// * "nothing happens" on a tap is often an early return guarded by
///   [activeWorkout] being empty or a validation error string.
class AppState extends ChangeNotifier {
  AppState({
    required this.store,
    ExerciseRepository? exercises,
    DateTime? now,
  })  : _exercises = exercises,
        _now = now ?? DateTime.now();

  final AtomFitStore store;

  /// The exercise catalogue backed by the database. When it is `null` the
  /// state falls back to the seeded catalogue (used by the widget tests).
  final ExerciseRepository? _exercises;

  final PasswordHasher _hasher = const PasswordHasher();
  final DateTime _now;

  // ------------------------------------------------------------- persisted
  AppUser user = AppUser.defaultUser();
  AppSettings settings = AppSettings.defaults(SeedData.userId);
  bool isDarkMode = false;
  List<Exercise> catalogue = <Exercise>[];
  List<Program> programs = <Program>[];
  List<WorkoutSession> history = <WorkoutSession>[];
  ActiveWorkout activeWorkout = const ActiveWorkout(
    programId: 'p_push',
    sessionName: 'Push Day',
    sessionType: 'full',
    exercises: <ProgramExercise>[],
    currentExercise: '',
    weightInput: '0',
    repsInput: 0,
    inputMethod: 'manual',
    restTotalSeconds: 120,
    restSeconds: 120,
    sets: <LoggedSet>[],
  );
  bool isProgramAdjusted = false;
  double adjustmentFactor = 0.9;

  // --------------------------------------------------------------- accounts
  /// The local accounts (`appState.accounts[]` in the prototype).
  List<AppAccount> accounts = <AppAccount>[];

  /// Whether a user is signed in (`appState.isLoggedIn`).
  bool isLoggedIn = false;

  /// Whether the signed-in account finished the personal-details step.
  bool personalDetailsComplete = true;

  /// The exercise the Discover detail screen is showing.
  String? selectedExerciseId;

  /// How many Discover results are currently rendered (`discoverVisibleLimit`).
  int discoverVisibleLimit = 60;

  // ------------------------------------------------------------- ui state
  bool showQuizBannerOnHome = true;
  int quizStepIndex = 0;
  final Map<String, String> quizAnswers = <String, String>{};
  String catalogueFilter = 'All';
  String catalogueSearch = '';
  String historyFilter = 'All';
  String historySearch = '';
  WorkoutSummary? lastCompletedWorkout;

  // ------------------------------------------------------- rest timer state
  bool restRunning = false;
  bool restCompleted = false;
  DateTime? restEndTime;
  DateTime? _lastRestEndNotifiedAt;
  int timerRunId = 0;
  bool sensorSimActive = false;
  Timer? _ticker;
  Timer? _sensorTicker;

  /// Mirrors the countdown into the OS notification. Left null in tests, which
  /// makes every notification call a no-op.
  RestTimerNotifier? restTimerNotifications;

  /// The microphone behind the voice log. Boot replaces it with the real
  /// recognizer; tests leave the [UnavailableSpeechSource] default in place or
  /// inject their own fake.
  SpeechSource speech = const UnavailableSpeechSource();

  /// Whether the microphone explanation has been shown. The OS only prompts
  /// once, so this lives for the session and is not persisted.
  bool micExplained = false;

  // ------------------------------------------------------------------ toast
  String? toastText;
  ToastKind toastKind = ToastKind.success;
  Timer? _toastTimer;

  bool _loaded = false;

  /// Whether the persisted state has been loaded (or seeded) already.
  bool get isLoaded => _loaded;

  // ------------------------------------------------------------------ setup

  /// Loads persisted state, seeding the demo data on first launch.
  Future<void> load() async {
    final Map<String, dynamic>? document = await store.read();
    if (document == null) {
      _seed();
      await _loadCatalogue();
      await persist();
    } else {
      _restore(document);
      await _loadCatalogue();
    }
    _loaded = true;
    notifyListeners();
  }

  /// Reads the exercise catalogue from the database.
  ///
  /// Custom exercises come first, mirroring the prototype's
  /// `customExercises.concat(DEFAULT_CATALOGUE)`.
  Future<void> _loadCatalogue() async {
    final ExerciseRepository? repository = _exercises;
    if (repository == null) return;
    final List<Exercise> stored = await repository.loadAll();
    if (stored.isEmpty) return;
    catalogue = stored;
  }

  /// Per-account persisted state, keyed by account id.
  ///
  /// The flat fields above always hold the currently loaded account. Switching
  /// accounts snapshots the flat fields here first, then restores the target
  /// account's snapshot. This keeps history, programs, settings, schedules and
  /// the active draft isolated per local account.
  final Map<String, Map<String, dynamic>> _userStates =
      <String, Map<String, dynamic>>{};

  String get _currentUserId => user.id.isEmpty ? SeedData.userId : user.id;

  Map<String, dynamic> _snapshotCurrentUser() => <String, dynamic>{
        'settings': settings.toJson(),
        'programs': programs.map((Program p) => p.toJson()).toList(),
        'history': history.map((WorkoutSession s) => s.toJson()).toList(),
        'activeWorkout': activeWorkout.toJson(),
        'scheduledWorkouts':
            scheduledWorkouts.map((ScheduledWorkout s) => s.toJson()).toList(),
        'quizAnswers': Map<String, dynamic>.from(quizAnswers),
        'showQuizBannerOnHome': showQuizBannerOnHome,
        'quizStepIndex': quizStepIndex,
        'isProgramAdjusted': isProgramAdjusted,
        'adjustmentFactor': adjustmentFactor,
      };

  void _stashCurrentUser() {
    _userStates[_currentUserId] = _snapshotCurrentUser();
  }

  void _seed() {
    final DateTime now = _now;
    user = AppUser.defaultUser();
    isDarkMode = false;
    catalogue = SeedData.catalogue(now, userId: SeedData.userId);
    isLoggedIn = false;
    personalDetailsComplete = true;
    accounts = _demoAccounts();
    _userStates.clear();
    _initializeUserState(SeedData.userId, seedDemoHistory: true);
    _userStates[SeedData.userId] = _snapshotCurrentUser();
  }

  /// The demo accounts the prototype seeds (`index.html` lines 735-766).
  ///
  /// The passwords are stored as precomputed PBKDF2 hashes — never in clear
  /// text. The demo credentials are intentionally public in the README.
  List<AppAccount> _demoAccounts() {
    final String now = _now.toUtc().toIso8601String();
    final String createdAt = DateFormat('MMMM yyyy').format(_now);

    AppAccount make(
      String id,
      String username,
      String email,
      String salt,
      String hash,
    ) {
      return AppAccount(
        id: id,
        userId: id,
        email: email,
        username: username,
        passwordHash: hash,
        passwordSalt: salt,
        gender: 'Prefer not to say',
        dobDay: '14',
        dobMonth: 'May',
        dobYear: '1998',
        weightKg: '74',
        heightCm: '178',
        personalDetailsComplete: true,
        createdAt: createdAt,
        createdAtUtc: now,
        updatedAtUtc: now,
      );
    }

    return <AppAccount>[
      make(
        'u_joe_01',
        'Joe123',
        'joe@example.com',
        SeedData.demoJoeSalt,
        SeedData.demoJoeHash,
      ),
      make(
        'u_alex_01',
        'Alex',
        'alex@example.com',
        SeedData.demoAlexSalt,
        SeedData.demoAlexHash,
      ),
    ];
  }

  /// Initialises an empty per-user workspace (built-in programs only).
  void _initializeUserState(String userId, {bool seedDemoHistory = false}) {
    final DateTime now = _now;
    settings = AppSettings.defaults(userId);
    programs = SeedData.programs(now, userId: userId);
    history = seedDemoHistory
        ? SeedData.history(now, userId: userId)
        : <WorkoutSession>[];
    scheduledWorkouts = <ScheduledWorkout>[];
    quizAnswers.clear();
    showQuizBannerOnHome = true;
    quizStepIndex = 0;
    isProgramAdjusted = false;
    adjustmentFactor = 0.9;
    restRunning = false;
    restCompleted = false;
    restEndTime = null;
    _ticker?.cancel();
    activeWorkout = const ActiveWorkout(
      programId: '',
      sessionName: '',
      sessionType: 'full',
      exercises: <ProgramExercise>[],
      currentExercise: '',
      weightInput: '0',
      repsInput: 0,
      inputMethod: 'manual',
      restTotalSeconds: 120,
      restSeconds: 120,
      sets: <LoggedSet>[],
    );
    final Program active = programs.first;
    activeWorkout = _workoutFor(active, 'full', clearSets: true);
  }

  void _restore(Map<String, dynamic> document) {
    final Object? userJson = document['user'];
    if (userJson is Map<String, dynamic>) {
      user = AppUser.fromJson(userJson);
    }
    isDarkMode = document['isDarkMode'] == true;
    isLoggedIn = document['isLoggedIn'] == true;

    accounts = _mapList(document['accounts'])
        .map(AppAccount.fromJson)
        .where((AppAccount a) => a.email.isNotEmpty && a.deletedAtUtc == null)
        .toList();

    _userStates.clear();
    final Object? rawStates = document['userStates'];
    if (rawStates is Map) {
      for (final MapEntry<dynamic, dynamic> entry in rawStates.entries) {
        final String key = entry.key.toString();
        final Object? value = entry.value;
        if (key.isEmpty || value is! Map) continue;
        _userStates[key] = value.cast<String, dynamic>();
      }
    }

    final String userId = _currentUserId;
    personalDetailsComplete = _accountFor(userId)?.personalDetailsComplete ??
        (document['personalDetailsComplete'] == true);

    final List<Exercise> restoredCatalogue = _mapList(document['catalogue'])
        .map(Exercise.fromJson)
        .where((Exercise e) => e.name.isNotEmpty)
        .toList();
    catalogue = restoredCatalogue.isEmpty
        ? SeedData.catalogue(_now, userId: userId)
        : restoredCatalogue;

    if (_userStates.containsKey(userId)) {
      _applyUserSnapshot(userId, _userStates[userId]!);
    } else {
      // Older documents stored one flat workspace. Treat it as belonging to
      // the active account only; rows stamped with another user are dropped.
      _applyUserSnapshot(userId, <String, dynamic>{
        'settings': document['settings'],
        'programs': document['programs'],
        'history': document['history'],
        'activeWorkout': document['activeWorkout'],
        'scheduledWorkouts': document['scheduledWorkouts'],
        'quizAnswers': document['quizAnswers'],
        'showQuizBannerOnHome': document['showQuizBannerOnHome'],
        'quizStepIndex': document['quizStepIndex'],
        'isProgramAdjusted': document['isProgramAdjusted'],
        'adjustmentFactor': document['adjustmentFactor'],
      });
      _userStates[userId] = _snapshotCurrentUser();
    }
  }

  /// Loads one account's workspace into the flat fields.
  void _applyUserSnapshot(String userId, Map<String, dynamic> snapshot) {
    final Object? settingsJson = snapshot['settings'];
    if (settingsJson is Map) {
      final AppSettings parsed =
          AppSettings.fromJson(settingsJson.cast<String, dynamic>());
      settings =
          parsed.userId == userId ? parsed : parsed.copyWith(userId: userId);
    } else {
      settings = AppSettings.defaults(userId);
    }

    final List<Program> loadedPrograms = _mapList(snapshot['programs'])
        .map(Program.fromJson)
        .where((Program p) => p.userId == userId)
        .toList();
    if (loadedPrograms.isEmpty) {
      programs = SeedData.programs(_now, userId: userId);
    } else if (!loadedPrograms.any((Program p) => p.active)) {
      programs = <Program>[
        loadedPrograms.first.copyWith(active: true),
        ...loadedPrograms.skip(1),
      ];
    } else {
      programs = loadedPrograms;
    }

    history = _mapList(snapshot['history'])
        .map(WorkoutSession.fromJson)
        .where((WorkoutSession s) =>
            s.id.isNotEmpty && s.name.isNotEmpty && s.userId == userId)
        .toList();

    scheduledWorkouts = _mapList(snapshot['scheduledWorkouts'])
        .map(ScheduledWorkout.fromJson)
        .where((ScheduledWorkout s) => s.id.isNotEmpty && s.userId == userId)
        .toList();
    _purgePastSchedules();

    quizAnswers
      ..clear()
      ..addAll(_stringMap(snapshot['quizAnswers']));
    showQuizBannerOnHome = snapshot['showQuizBannerOnHome'] != false;
    quizStepIndex = (snapshot['quizStepIndex'] as num?)?.toInt() ?? 0;
    isProgramAdjusted = snapshot['isProgramAdjusted'] == true;
    adjustmentFactor =
        (snapshot['adjustmentFactor'] as num?)?.toDouble() ?? 0.9;

    restRunning = false;
    restCompleted = false;
    restEndTime = null;
    _ticker?.cancel();
    _restoreActiveWorkout(snapshot['activeWorkout']);
  }

  void _restoreActiveWorkout(Object? draft) {
    if (draft is Map) {
      final ActiveWorkout restored =
          ActiveWorkout.fromJson(draft.cast<String, dynamic>());
      final Program? active = getActiveProgram();
      activeWorkout = ActiveWorkout(
        programId: restored.programId.isEmpty
            ? (active?.id ?? '')
            : restored.programId,
        sessionName: restored.sessionName.isEmpty
            ? (active?.name ?? 'Empty Workout')
            : restored.sessionName,
        sessionType: restored.sessionType,
        exercises: restored.exercises.isEmpty
            ? (active?.exercises ?? const <ProgramExercise>[])
            : restored.exercises,
        currentExercise: restored.currentExercise.isEmpty
            ? (active?.exercises.isNotEmpty == true
                ? active!.exercises.first.name
                : '')
            : restored.currentExercise,
        weightInput: restored.weightInput,
        repsInput: restored.repsInput,
        inputMethod: restored.inputMethod,
        restTotalSeconds: restored.restTotalSeconds,
        restSeconds: restored.restSeconds,
        sets: restored.sets,
        // Older drafts carried a demo line in the voice box; it is not
        // something the user typed, so it starts empty again.
        voiceSimText: restored.voiceSimText == _legacyVoiceText
            ? ''
            : restored.voiceSimText,
      );
    } else {
      final Program? active = getActiveProgram();
      if (active != null) {
        activeWorkout = _workoutFor(active, 'full', clearSets: true);
      }
    }
  }

  Map<String, String> _stringMap(Object? value) {
    if (value is! Map) return <String, String>{};
    return <String, String>{
      for (final MapEntry<dynamic, dynamic> entry in value.entries)
        entry.key.toString(): entry.value.toString(),
    };
  }

  /// Writes the current state back to the store.
  ///
  /// Every mutating method calls this (usually through `unawaited`), so the
  /// document is always the whole state. If a field is missing from this map,
  /// it is not persisted — add it here **and** in `SqliteStore.write`.
  ///
  /// The write is tracked in [_pendingWrite] so tests can await it and a slow
  /// write cannot overwrite a newer one.
  Future<void> persist() async {
    _stashCurrentUser();
    final Future<void> write = store.write(<String, dynamic>{
      'schemaVersion': 1,
      'seedVersion': 1,
      'user': user.toJson(),
      'accounts': accounts.map((AppAccount a) => a.toJson()).toList(),
      'isLoggedIn': isLoggedIn,
      'personalDetailsComplete': personalDetailsComplete,
      'settings': settings.toJson(),
      'isDarkMode': isDarkMode,
      'isProgramAdjusted': isProgramAdjusted,
      'adjustmentFactor': adjustmentFactor,
      'programs': programs.map((Program p) => p.toJson()).toList(),
      'history': history.map((WorkoutSession s) => s.toJson()).toList(),
      'activeWorkout': activeWorkout.toJson(),
      'scheduledWorkouts':
          scheduledWorkouts.map((ScheduledWorkout s) => s.toJson()).toList(),
      'quizAnswers': Map<String, dynamic>.from(quizAnswers),
      'showQuizBannerOnHome': showQuizBannerOnHome,
      'quizStepIndex': quizStepIndex,
      'userStates': <String, dynamic>{
        for (final MapEntry<String, Map<String, dynamic>> entry
            in _userStates.entries)
          entry.key: entry.value,
      },
    });
    _pendingWrite = write;
    try {
      await write;
    } finally {
      if (identical(_pendingWrite, write)) _pendingWrite = null;
    }
  }

  Future<void>? _pendingWrite;

  /// Completes when the last background write has finished.
  ///
  /// The app writes in the background; tests use this to wait for it.
  Future<void> get pendingWrite => _pendingWrite ?? Future<void>.value();

  /// The account record matching [userId], if any.
  AppAccount? _accountFor(String userId) {
    for (final AppAccount account in accounts) {
      if (account.id == userId || account.userId == userId) return account;
    }
    return null;
  }

  // --------------------------------------------------------------- accounts

  /// Registers a local account.
  ///
  /// Returns an error message, or `null` when the account was created. The
  /// new account starts with `personalDetailsComplete = false`, so the flow
  /// continues on the personal-details screen.
  String? registerAccount({required String email, required String password}) {
    final String cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty ||
        cleanEmail.length > 254 ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(cleanEmail)) {
      return AfStrings.registerInvalidEmail;
    }
    if (password.isEmpty) {
      return AfStrings.registerPasswordRequired;
    }
    if (password.length < 8 ||
        !RegExp(r'[A-Za-z]').hasMatch(password) ||
        !RegExp(r'[0-9]').hasMatch(password)) {
      return AfStrings.registerPasswordRule;
    }
    for (final AppAccount account in accounts) {
      if (account.email.toLowerCase() == cleanEmail) {
        return AfStrings.registerEmailTaken;
      }
    }

    final String now = DateTime.now().toUtc().toIso8601String();
    final String id = 'u_${DateTime.now().millisecondsSinceEpoch}';
    final String salt = _hasher.newSalt();
    final AppAccount account = AppAccount(
      id: id,
      userId: id,
      email: cleanEmail,
      username: '',
      passwordHash: _hasher.hash(password, salt),
      passwordSalt: salt,
      gender: 'Prefer not to say',
      dobDay: '',
      dobMonth: '',
      dobYear: '',
      weightKg: '',
      heightCm: '',
      personalDetailsComplete: false,
      createdAt: DateFormat('MMMM yyyy').format(DateTime.now()),
      createdAtUtc: now,
      updatedAtUtc: now,
    );

    // Keep the previous account's workspace before switching to the new one.
    // A new account starts with its own built-in programs and an empty history;
    // accounts that already exist on the device are never cleared.
    _endRest();
    _stashCurrentUser();
    accounts = <AppAccount>[...accounts, account];
    user = _profileFor(account);
    isLoggedIn = true;
    personalDetailsComplete = false;
    _initializeUserState(account.id);
    _userStates[account.id] = _snapshotCurrentUser();
    unawaited(persist());
    notifyListeners();
    return null;
  }

  /// Signs an account in.
  ///
  /// The identifier may be the e-mail address or the username. Returns an
  /// error message, or `null` on success.
  String? login({required String identifier, required String password}) {
    final String key = identifier.trim().toLowerCase();
    if (key.isEmpty || password.isEmpty) {
      return AfStrings.loginError;
    }

    AppAccount? found;
    for (final AppAccount account in accounts) {
      if (account.email.toLowerCase() == key ||
          account.username.toLowerCase() == key) {
        found = account;
        break;
      }
    }

    if (found == null) {
      // Never create an account silently from a typo on the sign-in screen.
      return AfStrings.loginAccountNotFound;
    }

    AppAccount match = found;
    if (!_hasher.verify(
      password: password,
      salt: match.passwordSalt,
      expectedHash: match.passwordHash,
    )) {
      return AfStrings.loginError;
    }

    // Transparently upgrade accounts created by an older build that stored a
    // fast SHA-256 hash.
    if (_hasher.needsRehash(match.passwordHash)) {
      final String newSalt = _hasher.newSalt();
      final AppAccount upgraded = match.copyWith(
        passwordHash: _hasher.hash(password, newSalt),
        passwordSalt: newSalt,
        updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
      );
      final String matchId = match.id;
      accounts = accounts
          .map((AppAccount a) => a.id == matchId ? upgraded : a)
          .toList();
      match = upgraded;
    }

    _endRest();
    _stashCurrentUser();
    isLoggedIn = true;
    personalDetailsComplete = match.personalDetailsComplete;
    user = _profileFor(match);
    if (_userStates.containsKey(match.id)) {
      _applyUserSnapshot(match.id, _userStates[match.id]!);
    } else {
      _initializeUserState(match.id);
      _userStates[match.id] = _snapshotCurrentUser();
    }
    unawaited(persist());
    notifyListeners();
    return null;
  }

  /// Signs the current user out.
  void logout() {
    _endRest();
    _stashCurrentUser();
    isLoggedIn = false;
    unawaited(persist());
    notifyListeners();
    showToast('Logged out', kind: ToastKind.info);
  }

  /// Saves the personal details of the signed-in account.
  ///
  /// Returns the validation result; when it is valid the account is updated
  /// and `personalDetailsComplete` becomes `true`.
  PersonalDetailsCheck savePersonalDetails({
    required String username,
    required String dobDay,
    required String dobMonth,
    required String dobYear,
    required String gender,
    required String weightRaw,
    required String heightRaw,
  }) {
    final PersonalDetailsCheck check = validatePersonalDetails(
      username: username,
      dobDay: dobDay,
      dobMonth: dobMonth,
      dobYear: dobYear,
      gender: gender,
      weightRaw: weightRaw,
      heightRaw: heightRaw,
      now: DateTime.now(),
    );
    if (!check.isValid) return check;

    user = user.copyWith(
      username: check.username,
      gender: check.gender,
      dobDay: check.dobDay,
      dobMonth: check.dobMonth,
      dobYear: check.dobYear,
      weightKg: check.weightKg,
      heightCm: check.heightCm,
    );
    personalDetailsComplete = true;

    final AppAccount? account = _accountFor(user.id);
    if (account != null) {
      accounts = accounts
          .map(
            (AppAccount a) => a.id == account.id
                ? a.copyWith(
                    username: check.username,
                    gender: check.gender,
                    dobDay: check.dobDay,
                    dobMonth: check.dobMonth,
                    dobYear: check.dobYear,
                    weightKg: check.weightKg,
                    heightCm: check.heightCm,
                    personalDetailsComplete: true,
                  )
                : a,
          )
          .toList();
    }

    unawaited(persist());
    notifyListeners();
    return check;
  }

  /// The profile shown in the UI for an account record.
  AppUser _profileFor(AppAccount account) {
    final String now = DateTime.now().toUtc().toIso8601String();
    return AppUser(
      id: account.id,
      userId: account.userId,
      username: account.username,
      email: account.email,
      gender: account.gender,
      dobDay: account.dobDay,
      dobMonth: account.dobMonth,
      dobYear: account.dobYear,
      weightKg: account.weightKg,
      heightCm: account.heightCm,
      createdAt: account.createdAt,
      createdAtUtc: account.createdAtUtc.isEmpty ? now : account.createdAtUtc,
      updatedAtUtc: now,
    );
  }

  // ----------------------------------------------------------------- toast

  void showToast(String message, {ToastKind kind = ToastKind.success}) {
    toastText = message;
    toastKind = kind;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 2800), () {
      toastText = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void clearToast() {
    _toastTimer?.cancel();
    toastText = null;
    notifyListeners();
  }

  // -------------------------------------------------------------- settings

  void setThemeExplicit(bool dark) {
    isDarkMode = dark;
    unawaited(persist());
    notifyListeners();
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
    notifyListeners();
  }

  // -------------------------------------------------------------- programs

  Program? getActiveProgram() {
    for (final Program program in programs) {
      if (program.active) return program;
    }
    return programs.isEmpty ? null : programs.first;
  }

  void setActiveProgram(String programId) {
    Program? found;
    programs = programs.map((Program p) {
      final bool isTarget = p.id == programId;
      if (isTarget) found = p;
      return p.copyWith(active: isTarget);
    }).toList();
    if (found != null) {
      activeWorkout = _workoutFor(
        found!,
        found!.type == 'Micro' ? 'micro' : 'full',
        clearSets: true,
      );
    }
    unawaited(persist());
    notifyListeners();
    showToast(
      'Selected "${found?.name ?? 'Program'}" as current program!',
    );
  }

  /// Loads [programId] into the draft and makes it the Current program.
  ///
  /// [mode] is `full` or `micro`; an empty string infers it from the program
  /// type. Already logged sets are kept when the same program is re-opened and
  /// cleared when the user switches program, so "start again" needs an
  /// explicit discard.
  void startProgramWorkout(String programId, String mode) {
    Program? found;
    for (final Program program in programs) {
      if (program.id == programId) {
        found = program;
        break;
      }
    }
    found ??= getActiveProgram();
    if (found == null) return;

    final Program target = found;
    final bool switching = activeWorkout.programId != target.id;
    // A rest from the previous workout must not keep ticking (or sit in the
    // notification shade) behind the new one.
    _endRest();
    programs = programs
        .map((Program p) => p.copyWith(active: p.id == target.id))
        .toList();
    activeWorkout = _workoutFor(
      target,
      mode.isEmpty ? (target.type == 'Micro' ? 'micro' : 'full') : mode,
      clearSets: switching,
    );
    unawaited(persist());
    notifyListeners();
    showToast(
      'Loaded ${target.name} (${activeWorkout.exercises.length} exercises)',
    );
  }

  /// Starts an empty workout: no planned exercises, so the user adds them one
  /// by one. It is stored as a micro session, because it has no program behind
  /// it and is finished as a partial workout.
  void startEmptyWorkout() {
    _endRest();
    activeWorkout = const ActiveWorkout(
      programId: 'p_empty',
      sessionName: 'Empty Workout',
      sessionType: 'micro',
      exercises: <ProgramExercise>[],
      currentExercise: '',
      weightInput: '0',
      repsInput: 10,
      inputMethod: 'manual',
      restTotalSeconds: 120,
      restSeconds: 120,
      sets: <LoggedSet>[],
    );
    unawaited(persist());
    notifyListeners();
    showToast('Started Empty Workout. Add an exercise to begin!');
  }

  ActiveWorkout _workoutFor(
    Program program,
    String mode, {
    required bool clearSets,
  }) {
    final List<ProgramExercise> exercises = program.exercises;
    final ProgramExercise? first = exercises.isEmpty ? null : exercises.first;
    return ActiveWorkout(
      programId: program.id,
      sessionName: program.name,
      sessionType: mode,
      exercises: exercises,
      currentExercise: first?.name ?? '',
      weightInput: (first?.weightKg ?? 0).toString(),
      repsInput: first?.reps ?? 10,
      inputMethod: activeWorkout.inputMethod,
      restTotalSeconds: activeWorkout.restTotalSeconds,
      restSeconds: activeWorkout.restTotalSeconds,
      sets: clearSets ? <LoggedSet>[] : activeWorkout.sets,
    );
  }

  void deleteProgram(String programId) {
    final Program? target =
        programs.where((Program p) => p.id == programId).firstOrNull;
    programs = programs.where((Program p) => p.id != programId).toList();
    if (programs.isEmpty) {
      startEmptyWorkout();
    } else if (!programs.any((Program p) => p.active)) {
      programs = <Program>[
        programs.first.copyWith(active: true),
        ...programs.skip(1)
      ];
      final Program next = programs.first;
      activeWorkout = _workoutFor(next, 'full', clearSets: true);
    }
    unawaited(persist());
    notifyListeners();
    if (target != null) {
      showToast('Deleted "${target.name}"', kind: ToastKind.info);
    }
  }

  /// Creates a program from the editor and makes it the Current program.
  ///
  /// The new program is prepended to [programs] and every other program is
  /// marked inactive (there is exactly one Current program). The draft is
  /// rebuilt from it, so the Workout tab shows the new exercises immediately.
  Program createProgram({
    required String name,
    required List<ProgramExercise> exercises,
    String type = 'Custom',
  }) {
    final String now = _now.toUtc().toIso8601String();
    final Program program = Program(
      id: 'p_custom_${DateTime.now().millisecondsSinceEpoch}',
      userId: _currentUserId,
      name: name,
      splitGroup: type,
      type: type,
      duration: _programDuration(exercises),
      frequency: '3 days/wk',
      difficulty: 'Custom',
      active: true,
      // Each exercise carries its own sets, reps and weight from the editor;
      // nothing is overwritten with one global value.
      exercises: exercises,
      createdAtUtc: now,
      updatedAtUtc: now,
    );
    programs = <Program>[
      program,
      ...programs.map((Program p) => p.copyWith(active: false))
    ];
    activeWorkout = _workoutFor(program, 'full', clearSets: true);
    unawaited(persist());
    notifyListeners();
    return program;
  }

  /// Saves an edit of an existing program in place.
  ///
  /// The id and creation time survive, so history and schedules that point at
  /// the program keep working. When the edited program is the active one the
  /// workout draft is refreshed, which is what makes new weights and reps show
  /// up in the workout screen straight away.
  Program updateProgram({
    required String id,
    required String name,
    required List<ProgramExercise> exercises,
  }) {
    final int index = programs.indexWhere((Program p) => p.id == id);
    if (index < 0) {
      return createProgram(name: name, exercises: exercises);
    }
    final Program before = programs[index];
    final Program updated = before.copyWith(
      name: name,
      exercises: exercises,
      duration: _programDuration(exercises),
    );
    programs = <Program>[
      for (int i = 0; i < programs.length; i++)
        if (i == index) updated else programs[i],
    ];

    if (before.active) {
      final ActiveWorkout draft = activeWorkout;
      final bool keepsExercise = exercises.any(
        (ProgramExercise e) => e.name == draft.currentExercise,
      );
      activeWorkout = draft.copyWith(
        sessionName: name,
        exercises: exercises,
        currentExercise: keepsExercise
            ? draft.currentExercise
            : (exercises.isEmpty ? '' : exercises.first.name),
        weightInput: keepsExercise || exercises.isEmpty
            ? draft.weightInput
            : _weightText(exercises.first),
        repsInput: keepsExercise || exercises.isEmpty
            ? draft.repsInput
            : exercises.first.reps,
      );
    }

    unawaited(persist());
    notifyListeners();
    showToast(
      AfStrings.fill(AfStrings.programsUpdatedToast, <String, Object?>{
        'name': name,
      }),
    );
    return updated;
  }

  /// Moves one exercise inside a program and saves the new order.
  ///
  /// [oldIndex] and [newIndex] come straight from `ReorderableListView`'s
  /// `onReorderItem`, which already reports the destination index after the
  /// dragged row is removed.
  ///
  /// Reordering the active program also reorders the workout draft, so the
  /// workout screen and its exercise picker follow the new order right away.
  Program? reorderProgramExercises({
    required String programId,
    required int oldIndex,
    required int newIndex,
  }) {
    final int index = programs.indexWhere((Program p) => p.id == programId);
    if (index < 0) return null;
    final Program before = programs[index];
    final List<ProgramExercise> exercises = <ProgramExercise>[
      ...before.exercises,
    ];
    if (oldIndex < 0 || oldIndex >= exercises.length) return null;
    if (newIndex == oldIndex || newIndex < 0 || newIndex >= exercises.length) {
      return null;
    }

    exercises.insert(newIndex, exercises.removeAt(oldIndex));
    final Program updated = before.copyWith(exercises: exercises);
    programs = <Program>[
      for (int i = 0; i < programs.length; i++)
        if (i == index) updated else programs[i],
    ];
    if (before.active) {
      // The draft keeps its logged sets and the selected exercise; only the
      // planned order changes.
      activeWorkout = activeWorkout.copyWith(exercises: exercises);
    }
    unawaited(persist());
    notifyListeners();
    showToast(AfStrings.programsReorderToast);
    return updated;
  }

  /// A rough duration from the number of planned sets (3 minutes each).
  String _programDuration(List<ProgramExercise> exercises) {
    final int sets = exercises.fold<int>(
      0,
      (int total, ProgramExercise exercise) => total + exercise.sets,
    );
    return '${(sets * 3).clamp(10, 90)} min';
  }

  String _weightText(ProgramExercise exercise) {
    final String text = exercise.weightKg.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  // -------------------------------------------------------------- workout

  ProgramExercise? get currentTarget {
    final String name = activeWorkout.currentExercise.toLowerCase();
    for (final ProgramExercise exercise in activeWorkout.exercises) {
      if (exercise.name.toLowerCase() == name) return exercise;
    }
    return null;
  }

  int loggedCountFor(String exerciseName) {
    final String key = exerciseName.toLowerCase();
    return activeWorkout.sets
        .where((LoggedSet s) => s.exerciseName.toLowerCase() == key)
        .length;
  }

  double get activeVolume {
    double total = 0;
    for (final LoggedSet set in activeWorkout.sets) {
      total += set.weightKg * set.reps;
    }
    return double.parse(total.toStringAsFixed(1));
  }

  void changeActiveExercise(String name) {
    final ProgramExercise? target = activeWorkout.exercises
        .where(
            (ProgramExercise e) => e.name.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    activeWorkout = activeWorkout.copyWith(
      currentExercise: name,
      weightInput: (target?.weightKg ?? 0).toString(),
      repsInput: target?.reps ?? 0,
    );
    unawaited(persist());
    notifyListeners();
  }

  void stepActiveExercise(int delta) {
    final List<ProgramExercise> exercises = activeWorkout.exercises;
    if (exercises.isEmpty) return;
    int index = exercises.indexWhere(
      (ProgramExercise e) =>
          e.name.toLowerCase() == activeWorkout.currentExercise.toLowerCase(),
    );
    if (index < 0) index = 0;
    final int next = (index + delta).clamp(0, exercises.length - 1);
    changeActiveExercise(exercises[next].name);
  }

  /// The longest exercise name the rename dialog accepts.
  static const int maxExerciseNameLength = 40;

  /// Renames the exercise currently selected in the draft workout.
  ///
  /// The name changes for this workout only: the program and the exercise
  /// catalogue keep their own names, because an improvised swap (the machine
  /// was taken) is not a program edit. Sets already logged under the old name
  /// in this session move with it, so History and the copy-as-text output
  /// still show one exercise.
  ///
  /// Returns an error message for the dialog, or `null` when the name was
  /// accepted (including the no-op case of an unchanged name).
  String? renameActiveExercise(String raw) {
    final String previous = activeWorkout.currentExercise;
    if (previous.isEmpty) return AfStrings.workoutRenameNoExercise;
    final String name = raw.trim();
    if (name.isEmpty) return AfStrings.workoutRenameEmpty;
    if (name.length > maxExerciseNameLength) {
      return AfStrings.fill(
        AfStrings.workoutRenameTooLong,
        <String, Object?>{'max': maxExerciseNameLength},
      );
    }
    if (name.toLowerCase() == previous.toLowerCase()) return null;

    final String key = name.toLowerCase();
    final bool duplicate = activeWorkout.exercises.any(
      (ProgramExercise e) =>
          e.name.toLowerCase() == key &&
          e.name.toLowerCase() != previous.toLowerCase(),
    );
    if (duplicate) return AfStrings.workoutRenameDuplicate;

    final String oldKey = previous.toLowerCase();
    activeWorkout = activeWorkout.copyWith(
      exercises: activeWorkout.exercises
          .map((ProgramExercise e) =>
              e.name.toLowerCase() == oldKey ? e.copyWith(name: name) : e)
          .toList(growable: false),
      currentExercise: name,
      sets: activeWorkout.sets
          .map((LoggedSet s) => s.exerciseName.toLowerCase() == oldKey
              ? s.withExerciseName(name)
              : s)
          .toList(growable: false),
    );
    // The ongoing rest notification names the exercise; keep it in step.
    _syncRestNotification();
    unawaited(persist());
    notifyListeners();
    return null;
  }

  void updateWeightInput(String value) {
    activeWorkout = activeWorkout.copyWith(weightInput: value);
    notifyListeners();
  }

  void updateRepsInput(int value) {
    activeWorkout = activeWorkout.copyWith(repsInput: value < 0 ? 0 : value);
    notifyListeners();
  }

  void incrementRepCounter(int delta) {
    final int next = (activeWorkout.repsInput + delta) < 0
        ? 0
        : activeWorkout.repsInput + delta;
    activeWorkout = activeWorkout.copyWith(repsInput: next);
    notifyListeners();
  }

  /// Validates the current weight. Returns an error message, or `null` when
  /// the value is acceptable.
  String? validateWeight(String raw) {
    final String value = raw.trim();
    if (value.isEmpty) {
      return 'Please enter a valid weight in kg (0 or greater).';
    }
    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(value)) {
      return 'Weight (kg) must be a valid non-negative number.';
    }
    final double parsed = double.parse(value);
    if (parsed < 0 || parsed > 1000) {
      return 'Weight (kg) must be between 0 and 1000.';
    }
    return null;
  }

  /// The single write path for sets (manual, sensor, voice and lockscreen all
  /// funnel through here). Returns an error message when the set was rejected.
  ///
  /// [inputMethod] records how the set was produced; it defaults to `manual`
  /// because the screen buttons are the normal path now that the channel
  /// selector is gone.
  ///
  /// The set lands in the draft (`activeWorkout.sets`) — it only becomes part
  /// of a history record in [finishActiveWorkout]. That is why discarding a
  /// workout loses its sets, and why a micro session is just a finish with
  /// fewer sets. A successful save also resets the rest timer.
  String? logCurrentSet({String inputMethod = 'manual'}) {
    if (activeWorkout.currentExercise.isEmpty) {
      return 'Please add or select an exercise first.';
    }
    final String? error = validateWeight(activeWorkout.weightInput);
    if (error != null) return error;

    final double weight = double.parse(activeWorkout.weightInput.trim());
    final int reps = activeWorkout.repsInput;
    final int exerciseSetNo = loggedCountFor(activeWorkout.currentExercise) + 1;
    final String now = DateTime.now().toUtc().toIso8601String();
    final LoggedSet set = LoggedSet(
      id: 'ws_${DateTime.now().millisecondsSinceEpoch}_'
          '${DateTime.now().microsecondsSinceEpoch % 1000}',
      userId: _currentUserId,
      exerciseName: activeWorkout.currentExercise,
      setNo: activeWorkout.sets.length + 1,
      exerciseSetNo: exerciseSetNo,
      weightKg: weight,
      reps: reps,
      restS: activeWorkout.restTotalSeconds,
      inputMethod: inputMethod,
      loggedAtUtc: now,
      createdAtUtc: now,
      updatedAtUtc: now,
    );

    activeWorkout = activeWorkout.copyWith(
      sets: <LoggedSet>[...activeWorkout.sets, set],
      restSeconds: activeWorkout.restTotalSeconds,
    );
    restRunning = false;
    restCompleted = false;
    restEndTime = null;
    _ticker?.cancel();
    // The previous rest's notification must not outlive the set that ends it.
    _syncRestNotification();
    unawaited(persist());
    notifyListeners();
    showToast(
      'Logged Set #${set.setNo} for ${set.exerciseName} '
      '(${_trimWeight(set.weightKg)} kg × ${set.reps} reps)',
    );
    return null;
  }

  void removeLoggedSet(String setId) {
    removeLoggedSets(<String>[setId]);
  }

  /// Removes several logged sets at once, for deleting a whole exercise group.
  void removeLoggedSets(Iterable<String> setIds) {
    final Set<String> removing = setIds.toSet();
    if (removing.isEmpty) return;
    final List<LoggedSet> remaining = activeWorkout.sets
        .where((LoggedSet s) => !removing.contains(s.id))
        .toList();
    activeWorkout = activeWorkout.copyWith(sets: remaining);
    unawaited(persist());
    notifyListeners();
  }

  /// Applies one voice-log line through the fixed instruction table
  /// ([parseVoiceCommand]). Returns what happened so the screen can react:
  /// a saved set opens the rest timer, an unknown or rejected line does not.
  VoiceCommandResult applyVoiceCommand(String text) {
    final VoiceCommand? command = parseVoiceCommand(text);
    if (command == null) {
      return const VoiceCommandResult(VoiceOutcome.unknown);
    }
    _rememberVoiceCommand(text);
    switch (command.action) {
      case VoiceAction.addReps:
        return _shiftReps(command.reps);
      case VoiceAction.subtractReps:
        return _shiftReps(-command.reps);
      case VoiceAction.setReps:
        final int next = command.reps.clamp(0, kVoiceMaxReps);
        updateRepsInput(next);
        showToast(
          AfStrings.fill(
            AfStrings.voiceRepsSetToast,
            <String, Object?>{'reps': next},
          ),
        );
        return const VoiceCommandResult(VoiceOutcome.adjusted);
      case VoiceAction.finishSet:
        // Goes through the single Save-Set path, so the same validation and
        // the same idempotent write apply as manual logging.
        final String? error = logCurrentSet(inputMethod: 'voice');
        if (error != null) {
          return VoiceCommandResult(VoiceOutcome.rejected, error: error);
        }
        return const VoiceCommandResult(VoiceOutcome.saved);
    }
  }

  /// Keeps the newest three recognised commands on the draft, newest first.
  ///
  /// Only lines the instruction table understood are stored, so a misheard
  /// "hello there" never becomes a suggestion.
  void _rememberVoiceCommand(String text) {
    final String command = text.trim();
    if (command.isEmpty) return;
    final List<String> history = <String>[
      command,
      ...activeWorkout.voiceHistory.where(
        (String previous) => previous.toLowerCase() != command.toLowerCase(),
      ),
    ].take(3).toList(growable: false);
    activeWorkout = activeWorkout.copyWith(voiceHistory: history);
  }

  /// Applies a relative rep change, clamped to 0..[kVoiceMaxReps].
  VoiceCommandResult _shiftReps(int delta) {
    final int before = activeWorkout.repsInput;
    final int next = (before + delta).clamp(0, kVoiceMaxReps);
    final int applied = next - before;
    if (applied == 0) {
      if (delta != 0) {
        showToast(
          delta > 0 ? AfStrings.voiceRepsAtMax : AfStrings.voiceRepsAtZero,
          kind: ToastKind.info,
        );
      }
      return const VoiceCommandResult(VoiceOutcome.adjusted);
    }
    updateRepsInput(next);
    showToast(
      AfStrings.fill(
        applied > 0 ? AfStrings.voiceAddedToast : AfStrings.voiceRemovedToast,
        <String, Object?>{'count': applied.abs(), 'reps': next},
      ),
    );
    return const VoiceCommandResult(VoiceOutcome.adjusted);
  }

  /// Simulated auto-count: bumps the rep counter while the simulation runs.
  void toggleSensorSimulation() {
    sensorSimActive = !sensorSimActive;
    _sensorTicker?.cancel();
    if (sensorSimActive) {
      _sensorTicker = Timer.periodic(const Duration(milliseconds: 1100), (_) {
        incrementRepCounter(1);
      });
    }
    notifyListeners();
  }

  /// Finishes the workout and stores the session in history.
  ///
  /// Side effects, in order: the session is prepended to [history], the
  /// summary the complete screen reads is set, progression may bump the
  /// program, and the draft's sets are cleared (the program and inputs stay,
  /// so the next workout starts where this one ended). Returns `null` and
  /// shows a toast when no set was logged.
  ///
  /// The note is not written here: the complete screen calls
  /// [setSessionNote] with the id from [WorkoutSummary.sessionId].
  WorkoutSession? finishActiveWorkout() {
    if (activeWorkout.sets.isEmpty) {
      showToast(
        AfStrings.workoutFinishEmptyToast,
        kind: ToastKind.info,
      );
      return null;
    }

    int totalReps = 0;
    double totalVolume = 0;
    final Set<String> methods = <String>{};
    for (final LoggedSet set in activeWorkout.sets) {
      totalReps += set.reps;
      totalVolume += set.weightKg * set.reps;
      methods.add(set.inputMethod);
    }

    final DateTime now = DateTime.now();
    final int durationSec = _durationSeconds;
    final int durationMin = _durationMinutes;
    final String label = DateFormat('MMM d, HH:mm').format(now);
    final String nowIso = now.toUtc().toIso8601String();
    final List<String> methodList = methods.toList(growable: false);

    // A full workout that falls well short of its program can be saved as a
    // micro session when the user enabled the classifier in Preferences. The
    // draft keeps its original sessionType so the next workout starts full.
    final Program? plannedProgram = programs
        .where((Program p) => p.id == activeWorkout.programId)
        .firstOrNull;
    final bool autoMicro = activeWorkout.sessionType == 'full' &&
        shouldAutoClassifyMicro(
          enabled: settings.autoMicroClassifier,
          programId: activeWorkout.programId,
          plannedExercises:
              plannedProgram?.exercises ?? activeWorkout.exercises,
          loggedSets: activeWorkout.sets,
          history: history,
        );
    final String sessionType = autoMicro ? 'micro' : activeWorkout.sessionType;

    final WorkoutSession session = WorkoutSession(
      id: 's_${DateTime.now().millisecondsSinceEpoch}',
      userId: _currentUserId,
      name: activeWorkout.sessionName,
      // An empty workout is not tied to a program, so it stays out of the
      // per-program progression graph.
      programId:
          activeWorkout.programId == 'p_empty' ? '' : activeWorkout.programId,
      type: sessionType,
      dateLabel: label,
      dayOfMonth: now.day,
      startedAtUtc: nowIso,
      durationMin: durationMin,
      reps: totalReps,
      volume: double.parse(totalVolume.toStringAsFixed(1)),
      setsCount: activeWorkout.sets.length,
      methods: methodList,
      setsDetail: activeWorkout.sets,
      createdAtUtc: nowIso,
      updatedAtUtc: nowIso,
    );

    history = <WorkoutSession>[session, ...history];
    lastCompletedWorkout = WorkoutSummary(
      name: session.name,
      type: session.type,
      durationMin: session.durationMin,
      durationSec: durationSec,
      totalSets: session.setsCount,
      totalReps: session.reps,
      totalVolume: session.volume,
      methods: methodList,
      sessionId: session.id,
    );
    // Double progression: only a full session whose planned sets were all
    // completed at the planned reps moves the program forward.
    _applyProgression(
      programId: activeWorkout.programId,
      sets: activeWorkout.sets,
      sessionType: sessionType,
    );

    activeWorkout = activeWorkout.copyWith(sets: <LoggedSet>[]);
    // Finishing ends the workout: no countdown or notification may survive it.
    _endRest();
    unawaited(persist());
    notifyListeners();
    if (autoMicro) {
      showToast(AfStrings.workoutAutoMicroToast, kind: ToastKind.info);
    }
    return session;
  }

  /// Moves every earned exercise of [programId] one progression step.
  void _applyProgression({
    required String programId,
    required List<LoggedSet> sets,
    required String sessionType,
  }) {
    if (sessionType != 'full' || programId.isEmpty) return;
    programs = programs.map((Program program) {
      if (program.id != programId) return program;
      bool touched = false;
      final List<ProgramExercise> next =
          program.exercises.map((ProgramExercise exercise) {
        if (!earnedProgression(exercise, sets)) return exercise;
        final ProgramExercise updated = progressExercise(exercise);
        if (updated.reps != exercise.reps ||
            updated.weightKg != exercise.weightKg) {
          touched = true;
        }
        return updated;
      }).toList(growable: false);
      return touched ? program.copyWith(exercises: next) : program;
    }).toList(growable: false);
  }

  /// Elapsed workout time, measured from the first logged set of the session.
  int get _durationMinutes {
    final int seconds = _durationSeconds;
    if (seconds <= 0) return 0;
    return (seconds / 60).ceil();
  }

  /// Elapsed workout time in seconds, measured from the first logged set.
  int get _durationSeconds {
    if (activeWorkout.sets.isEmpty) return 0;
    final DateTime first = DateTime.parse(activeWorkout.sets.first.loggedAtUtc);
    final int seconds = DateTime.now().difference(first).inSeconds;
    return seconds <= 0 ? 1 : seconds;
  }

  // ---------------------------------------------------------------- history

  /// Removes a session from History.
  ///
  /// Deleting a stitched parent also removes its children: they only live
  /// inside the parent record, so there is nothing left to show afterwards.
  /// Unstitch first if the children should stay.
  void deleteSession(String sessionId) {
    history = history.where((WorkoutSession s) => s.id != sessionId).toList();
    unawaited(persist());
    notifyListeners();
  }

  /// Whether two sessions may become one stitched parent.
  ///
  /// The draft rule (TBD-17 default) keeps it strict: two different sessions,
  /// neither already stitched, started on the same local calendar day and
  /// either complete or micro. Anything else stays a separate workout.
  bool canStitch(WorkoutSession a, WorkoutSession b) {
    if (a.id == b.id) return false;
    if (a.isStitched || b.isStitched) return false;
    return _sameLocalDay(a, b);
  }

  /// Why [b] cannot join [a], for the "why is this disabled" hint.
  String? stitchBlockedReason(WorkoutSession a, WorkoutSession b) {
    if (a.id == b.id) return AfStrings.historyStitchSameSession;
    if (a.isStitched || b.isStitched) return AfStrings.historyStitchStitched;
    if (!_sameLocalDay(a, b)) return AfStrings.historyStitchDifferentDay;
    return null;
  }

  /// The local calendar day a session belongs to; see [sessionLocalDay].
  DateTime? _sessionDay(WorkoutSession session) => sessionLocalDay(session);

  bool _sameLocalDay(WorkoutSession a, WorkoutSession b) {
    final DateTime? dayA = _sessionDay(a);
    final DateTime? dayB = _sessionDay(b);
    if (dayA != null && dayB != null) return dayA == dayB;
    return a.dayOfMonth == b.dayOfMonth;
  }

  /// Combines the two selected sessions into one stitched parent.
  ///
  /// The children keep every set they had; the parent only references them, so
  /// each set still counts once in History and the calendar. Returns `null`
  /// when the selection is not eligible.
  ///
  /// The parent is a new record without a note of its own: notes stay on the
  /// children, and [unstitchSession] throws the parent (and any note added to
  /// it) away.
  WorkoutSession? stitchSessions(List<String> sessionIds) {
    if (sessionIds.length != 2) return null;
    final WorkoutSession? first = sessionById(sessionIds[0]);
    final WorkoutSession? second = sessionById(sessionIds[1]);
    if (first == null || second == null) return null;
    if (!canStitch(first, second)) return null;

    final String now = _now.toUtc().toIso8601String();
    final WorkoutSession stitched = WorkoutSession(
      id: 's_stitched_${DateTime.now().millisecondsSinceEpoch}',
      userId: _currentUserId,
      name: '${first.name} + ${second.name}',
      type: 'stitched',
      dateLabel: first.dateLabel,
      dayOfMonth: first.dayOfMonth,
      startedAtUtc: first.startedAtUtc,
      durationMin: first.durationMin + second.durationMin,
      reps: first.reps + second.reps,
      volume: double.parse((first.volume + second.volume).toStringAsFixed(1)),
      setsCount: first.setsCount + second.setsCount,
      methods: <String>{...first.methods, ...second.methods}.toList(),
      setsDetail: <LoggedSet>[...first.setsDetail, ...second.setsDetail],
      children: <WorkoutSession>[first, second],
      createdAtUtc: now,
      updatedAtUtc: now,
    );

    history = <WorkoutSession>[
      stitched,
      ...history.where(
        (WorkoutSession s) => s.id != first.id && s.id != second.id,
      ),
    ];
    unawaited(persist());
    notifyListeners();
    showToast(
      AfStrings.fill(AfStrings.historyStitchedToast, <String, Object?>{
        'count': 2,
      }),
    );
    return stitched;
  }

  /// Finds a stored session by id, or `null` when it no longer exists.
  WorkoutSession? sessionById(String id) {
    for (final WorkoutSession session in history) {
      if (session.id == id) return session;
    }
    return null;
  }

  /// Stores the user's own note on one workout.
  ///
  /// The note is plain text, trimmed and capped at [maxSessionNoteLength]; an
  /// empty note removes it. Totals, sets and timestamps of the workout itself
  /// are left alone.
  bool setSessionNote(String sessionId, String note) {
    final int index =
        history.indexWhere((WorkoutSession s) => s.id == sessionId);
    if (index < 0) return false;
    final String cleaned = _cleanNote(note);
    if (history[index].note == cleaned) return false;
    final List<WorkoutSession> next = <WorkoutSession>[...history];
    next[index] = next[index].copyWithNote(cleaned);
    history = next;
    unawaited(persist());
    notifyListeners();
    showToast(
      cleaned.isEmpty
          ? AfStrings.completeNoteRemoved
          : AfStrings.completeNoteSaved,
    );
    return true;
  }

  /// The longest note a workout can carry.
  static const int maxSessionNoteLength = 500;

  static String _cleanNote(String note) {
    final String trimmed = note.trim();
    return trimmed.length <= maxSessionNoteLength
        ? trimmed
        : trimmed.substring(0, maxSessionNoteLength).trimRight();
  }

  /// Replaces a stitched session with its children.
  ///
  /// Returns the number of sessions that came back (2 for a real parent, 0
  /// when the id is unknown). A parent restored from an old record that lost
  /// its children is split into two synthetic halves so the user never ends up
  /// with nothing.
  int unstitchSession(String sessionId) {
    final int index =
        history.indexWhere((WorkoutSession s) => s.id == sessionId);
    if (index < 0) return 0;
    final WorkoutSession item = history[index];
    final List<WorkoutSession> children = item.children.isNotEmpty
        ? item.children
        : <WorkoutSession>[
            _syntheticChild(item, 1),
            _syntheticChild(item, 2),
          ];
    history = <WorkoutSession>[
      ...history.take(index),
      ...children,
      ...history.skip(index + 1),
    ];
    unawaited(persist());
    notifyListeners();
    showToast(
      AfStrings.fill(AfStrings.historyUnstitchedToast, <String, Object?>{
        'count': children.length,
      }),
    );
    return children.length;
  }

  WorkoutSession _syntheticChild(WorkoutSession parent, int part) {
    final String now = _now.toUtc().toIso8601String();
    final int halfReps = parent.reps ~/ 2;
    final double halfVolume = (parent.volume / 2).roundToDouble();
    return WorkoutSession(
      id: '${parent.id}_$part',
      userId: parent.userId.isEmpty ? _currentUserId : parent.userId,
      name: '${parent.name} (Part $part)',
      type: 'micro',
      dateLabel: parent.dateLabel,
      dayOfMonth: parent.dayOfMonth,
      startedAtUtc: parent.startedAtUtc,
      durationMin: part == 1 ? 12 : 14,
      reps: part == 1 ? halfReps : parent.reps - halfReps,
      volume: part == 1 ? halfVolume : parent.volume - halfVolume,
      setsCount: 2,
      methods: part == 1 ? const <String>['manual'] : const <String>['voice'],
      setsDetail: const <LoggedSet>[],
      createdAtUtc: now,
      updatedAtUtc: now,
    );
  }

  // ----------------------------------------------------------- scheduling

  /// Workouts the user planned from the Home calendar.
  List<ScheduledWorkout> scheduledWorkouts = <ScheduledWorkout>[];

  /// Keeps the operating system's reminder list in step with
  /// [scheduledWorkouts]. Left null in tests, where scheduling stays in-app.
  WorkoutReminderScheduler? reminders;

  /// The workout planned for [day], if any.
  ScheduledWorkout? scheduledOn(DateTime day) {
    for (final ScheduledWorkout item in scheduledWorkouts) {
      if (item.isOn(day)) return item;
    }
    return null;
  }

  /// The next planned workout that has not happened yet.
  ScheduledWorkout? get nextScheduledWorkout {
    ScheduledWorkout? next;
    for (final ScheduledWorkout item in scheduledWorkouts) {
      if (item.isPast) continue;
      if (next == null || item.dateTime.isBefore(next.dateTime)) {
        next = item;
      }
    }
    return next;
  }

  /// Plans [program] for the given local [date], [hour] and [minute].
  ///
  /// One workout per day: planning the same day again replaces the earlier
  /// entry and its reminder. Returns the planned workout.
  ScheduledWorkout scheduleWorkout({
    required DateTime date,
    required int hour,
    required int minute,
    required Program program,
  }) {
    final String now = DateTime.now().toUtc().toIso8601String();
    final List<ScheduledWorkout> kept = <ScheduledWorkout>[];
    for (final ScheduledWorkout item in scheduledWorkouts) {
      if (item.isOn(date)) {
        unawaited(reminders?.cancelWorkoutReminder(item.id));
      } else {
        kept.add(item);
      }
    }
    final ScheduledWorkout planned = ScheduledWorkout(
      id: 'sch_${date.year}-${date.month}-${date.day}_${program.id}',
      userId: user.id,
      programId: program.id,
      programName: program.name,
      year: date.year,
      month: date.month,
      day: date.day,
      hour: hour,
      minute: minute,
      createdAtUtc: now,
      updatedAtUtc: now,
    );
    scheduledWorkouts = <ScheduledWorkout>[...kept, planned]..sort(
        (ScheduledWorkout a, ScheduledWorkout b) =>
            a.dateTime.compareTo(b.dateTime));
    _armReminder(planned);
    unawaited(persist());
    notifyListeners();
    return planned;
  }

  /// Removes a planned workout and its reminder.
  void cancelScheduledWorkout(String scheduledId) {
    final bool existed =
        scheduledWorkouts.any((ScheduledWorkout s) => s.id == scheduledId);
    if (!existed) return;
    scheduledWorkouts = scheduledWorkouts
        .where((ScheduledWorkout s) => s.id != scheduledId)
        .toList(growable: false);
    unawaited(reminders?.cancelWorkoutReminder(scheduledId));
    unawaited(persist());
    notifyListeners();
  }

  /// (Re)arms the OS reminder for [item], or clears a stale one.
  void _armReminder(ScheduledWorkout item) {
    final WorkoutReminderScheduler? scheduler = reminders;
    if (scheduler == null) return;
    if (item.isPast) {
      unawaited(scheduler.cancelWorkoutReminder(item.id));
      return;
    }
    unawaited(scheduler.scheduleWorkoutReminder(
      scheduleId: item.id,
      programName: item.programName,
      when: item.dateTime,
    ));
  }

  /// Drops plans whose moment has passed, so "Up next" stays meaningful.
  void _purgePastSchedules() {
    final List<ScheduledWorkout> live = scheduledWorkouts
        .where((ScheduledWorkout item) => !item.isPast)
        .toList(growable: false);
    if (live.length != scheduledWorkouts.length) {
      scheduledWorkouts = live;
    }
  }

  /// Re-arms every future reminder.
  ///
  /// Android drops pending alarms when the app is reinstalled or the time zone
  /// changes; this restores them at launch.
  Future<void> reconcileReminders() async {
    final WorkoutReminderScheduler? scheduler = reminders;
    if (scheduler == null) return;
    _purgePastSchedules();
    for (final ScheduledWorkout item in scheduledWorkouts) {
      await scheduler.scheduleWorkoutReminder(
        scheduleId: item.id,
        programName: item.programName,
        when: item.dateTime,
      );
    }
  }

  // ------------------------------------------------------------------- quiz

  List<QuizQuestion> get activeQuizQuestions => SeedData.quizQuestions;

  void selectQuizOption(String questionId, String value) {
    quizAnswers[questionId] = value;
    notifyListeners();
  }

  void setQuizStep(int index) {
    quizStepIndex = index;
    notifyListeners();
  }

  /// The quiz rule table, ported from `getComputedQuizAdjustment`
  /// (`index.html` lines 1885-1895) and extended so an all-high answer set can
  /// never cut the load (see [computeQuizAdjustment]).
  QuizAdjustment computedQuizAdjustment() => computeQuizAdjustment(quizAnswers);

  /// Applies the adjusted weights to the active program.
  ///
  /// The adjustment is written straight into the Current program (there is no
  /// separate version record in this build), the draft is rebuilt from it, and
  /// the Home banner is hidden. **Keep my old program** on the preview screen
  /// is the only way back, so nothing is applied before the user taps Accept.
  void acceptAdjustedProgram() {
    final QuizAdjustment adjustment = computedQuizAdjustment();
    final Program? active = getActiveProgram();
    if (active != null) {
      programs = programs.map((Program p) {
        if (p.id != active.id) return p;
        return p.copyWith(
          exercises: p.exercises
              .map(
                (ProgramExercise e) => e.copyWith(
                  weightKg: _roundToHalf(e.weightKg * adjustment.factor),
                ),
              )
              .toList(),
        );
      }).toList();
      activeWorkout = _workoutFor(active, 'full', clearSets: true);
    }
    isProgramAdjusted = true;
    adjustmentFactor = adjustment.factor;
    showQuizBannerOnHome = false;
    unawaited(persist());
    notifyListeners();
    showToast(
      'Adjusted program accepted (${adjustment.pctText} load applied)!',
    );
  }

  void keepOldProgram() {
    isProgramAdjusted = false;
    showQuizBannerOnHome = false;
    unawaited(persist());
    notifyListeners();
    showToast('Kept original program weights.', kind: ToastKind.info);
  }

  void dismissQuizBanner() {
    showQuizBannerOnHome = false;
    unawaited(persist());
    notifyListeners();
    showToast(
      'Quiz reminder snoozed. You can launch it anytime from Settings.',
      kind: ToastKind.info,
    );
  }

  void retriggerQuizBanner() {
    showQuizBannerOnHome = true;
    unawaited(persist());
    notifyListeners();
  }

  // -------------------------------------------------------------- catalogue

  /// The body-part filter pills offered by the Discover screen.
  ///
  /// "Other" is only offered when at least one exercise uses it — the same
  /// rule as the prototype's `getAvailableDiscoverFilters`.
  List<String> get availableCatalogueFilters {
    final bool hasOther = catalogue.any(
      (Exercise e) => _bodyPartLabel(e) == 'Other',
    );
    return discoverBodyPartFilters
        .where((String filter) => filter != 'Other' || hasOther)
        .toList(growable: false);
  }

  /// The display label of an exercise's body part.
  String _bodyPartLabel(Exercise exercise) {
    if (exercise.bodyPartLabel.isNotEmpty) return exercise.bodyPartLabel;
    return normalizeExerciseBodyPart(
      exercise.bodyPart.isEmpty ? exercise.category : exercise.bodyPart,
      primaryMuscles: exercise.primaryMuscles,
    );
  }

  /// The lower-cased search haystack of an exercise.
  String _searchIndexFor(Exercise exercise) {
    if (exercise.searchIndex.isNotEmpty) return exercise.searchIndex;
    return buildSearchIndex(
      id: exercise.id,
      name: exercise.nameEn.isEmpty ? exercise.name : exercise.nameEn,
      description: exercise.descriptionEn.isEmpty
          ? exercise.description
          : exercise.descriptionEn,
      bodyPart: exercise.bodyPart,
      bodyPartLabel: _bodyPartLabel(exercise),
      exerciseCategory: exercise.exerciseCategory,
      difficulty: exercise.difficulty,
      equipment: exercise.equipment,
      equipmentLabel: exercise.equipment,
      isBodyweight: exercise.isBodyweight,
      isUnilateral: exercise.isUnilateral,
      primaryMuscles: exercise.primaryMuscles,
      secondaryMuscles: exercise.secondaryMuscles,
      goals: exercise.goals,
      tags: exercise.tags,
    );
  }

  /// Whether an exercise passes the current Discover filter and search.
  bool matchesCatalogueFilters(Exercise exercise) {
    final bool filterMatches = matchesBodyPartFilter(
      bodyPartLabel: _bodyPartLabel(exercise),
      exerciseCategory: exercise.exerciseCategory,
      goals: exercise.goals,
      tags: exercise.tags,
      filter: catalogueFilter,
    );
    final bool searchMatches =
        matchesSearchIndex(_searchIndexFor(exercise), catalogueSearch);
    return filterMatches && searchMatches;
  }

  /// The Discover results for the current filter and search.
  ///
  /// The database answers the query; without a repository the state falls
  /// back to filtering the in-memory catalogue.
  Future<List<Exercise>> searchCatalogue(
      {int limit = 60, int offset = 0}) async {
    final ExerciseRepository? repository = _exercises;
    if (repository != null) {
      return repository.search(
        query: catalogueSearch,
        bodyPartFilter: catalogueFilter,
        limit: limit,
        offset: offset,
      );
    }
    final List<Exercise> filtered =
        catalogue.where(matchesCatalogueFilters).toList(growable: false);
    if (limit <= 0) return filtered;
    return filtered.skip(offset).take(limit).toList(growable: false);
  }

  /// How many exercises match the current filter and search.
  Future<int> countCatalogue() async {
    final ExerciseRepository? repository = _exercises;
    if (repository != null) {
      return repository.count(
        query: catalogueSearch,
        bodyPartFilter: catalogueFilter,
      );
    }
    return catalogue.where(matchesCatalogueFilters).length;
  }

  /// The exercise the Discover detail screen is showing.
  Exercise? get selectedExercise {
    final String? id = selectedExerciseId;
    if (id == null) return null;
    for (final Exercise exercise in catalogue) {
      if (exercise.id == id) return exercise;
    }
    return null;
  }

  /// Opens the detail screen of an exercise.
  void openExerciseDetail(String exerciseId) {
    selectedExerciseId = exerciseId;
    notifyListeners();
  }

  /// Clears the Discover search and body-part filter.
  void resetCatalogueFilters() {
    catalogueFilter = 'All';
    catalogueSearch = '';
    discoverVisibleLimit = 60;
    notifyListeners();
  }

  /// Reveals the next batch of Discover results.
  void showMoreCatalogue() {
    discoverVisibleLimit += 120;
    notifyListeners();
  }

  Exercise? findExercise(String name) {
    for (final Exercise exercise in catalogue) {
      if (exercise.name.toLowerCase() == name.toLowerCase()) return exercise;
    }
    return null;
  }

  /// Adds an exercise to the catalogue and to the active workout + program.
  Exercise addExerciseToWorkoutAndProgram({
    required String name,
    int sets = 3,
    int reps = 10,
    double weightKg = 15,
    String category = 'Custom',
  }) {
    Exercise? exercise = findExercise(name);
    if (exercise == null) {
      final String now = _now.toUtc().toIso8601String();
      final String bodyPartLabel =
          normalizeExerciseBodyPart(category, primaryMuscles: const <String>[]);
      exercise = Exercise(
        id: 'cat_custom_${DateTime.now().millisecondsSinceEpoch}',
        userId: _currentUserId,
        name: name,
        nameEn: name,
        category: bodyPartLabel,
        bodyPart: category,
        bodyPartLabel: bodyPartLabel,
        exerciseCategory: 'strength',
        difficulty: 'beginner',
        equipment: weightKg > 0 ? 'dumbbell' : 'none',
        isBodyweight: weightKg <= 0,
        defaultKg: weightKg,
        defaultReps: reps,
        defaultSets: sets,
        description: 'Custom exercise added manually.',
        descriptionEn: 'Custom exercise added manually.',
        isCustom: true,
        createdAtUtc: now,
        updatedAtUtc: now,
      );
      exercise = exercise.copyWith(
        searchIndex: buildSearchIndex(
          id: exercise.id,
          name: name,
          description: exercise.description,
          bodyPart: exercise.bodyPart,
          bodyPartLabel: bodyPartLabel,
          exerciseCategory: exercise.exerciseCategory,
          difficulty: exercise.difficulty,
          equipment: exercise.equipment,
          equipmentLabel: formatExerciseIdentifier(exercise.equipment),
          isBodyweight: exercise.isBodyweight,
          isUnilateral: exercise.isUnilateral,
          primaryMuscles: exercise.primaryMuscles,
          secondaryMuscles: exercise.secondaryMuscles,
          goals: exercise.goals,
          tags: exercise.tags,
        ),
      );
      catalogue = <Exercise>[exercise, ...catalogue];
      final ExerciseRepository? repository = _exercises;
      if (repository != null) {
        unawaited(repository.upsert(exercise));
      }
    } else {
      catalogue = catalogue.map((Exercise e) {
        if (e.id != exercise!.id) return e;
        return e.copyWith(
          defaultKg: weightKg,
          defaultReps: reps,
          defaultSets: sets,
        );
      }).toList();
    }

    final ProgramExercise programExercise = ProgramExercise(
      name: name,
      sets: sets,
      reps: reps,
      weightKg: weightKg,
      exerciseId: exercise.id,
    );

    final List<ProgramExercise> workoutExercises =
        List<ProgramExercise>.from(activeWorkout.exercises);
    final bool alreadyInWorkout = workoutExercises.any(
      (ProgramExercise e) => e.name.toLowerCase() == name.toLowerCase(),
    );
    if (!alreadyInWorkout) {
      workoutExercises.add(programExercise);
    }

    final String programId = activeWorkout.programId;
    programs = programs.map((Program p) {
      if (p.id != programId) return p;
      final bool already = p.exercises.any(
        (ProgramExercise e) => e.name.toLowerCase() == name.toLowerCase(),
      );
      if (already) return p;
      return p.copyWith(exercises: <ProgramExercise>[
        ...p.exercises,
        programExercise,
      ]);
    }).toList();

    activeWorkout = activeWorkout.copyWith(
      exercises: workoutExercises,
      currentExercise: name,
      weightInput: weightKg.toString(),
      repsInput: reps,
    );
    unawaited(persist());
    notifyListeners();
    return exercise;
  }

  /// Removes a user-created exercise from Discover, from every program and
  /// from the active workout draft.
  ///
  /// Seeded catalogue exercises cannot be deleted: the prototype keeps them
  /// available for every program. History is left untouched, so sets that
  /// were already logged stay in their sessions. The catalogue row is soft
  /// deleted through [ExerciseRepository.softDelete].
  ///
  /// Returns whether anything was removed.
  bool deleteCustomExercise(String exerciseId) {
    final Exercise? target =
        catalogue.where((Exercise e) => e.id == exerciseId).firstOrNull;
    if (target == null || !target.isCustom) {
      showToast(AfStrings.discoverDeleteNotCustom, kind: ToastKind.info);
      return false;
    }

    final String lowerName = target.name.trim().toLowerCase();
    bool isTarget(ProgramExercise exercise) =>
        exercise.exerciseId == exerciseId ||
        exercise.name.trim().toLowerCase() == lowerName;

    catalogue = catalogue
        .where((Exercise e) => e.id != exerciseId)
        .toList(growable: false);

    programs = programs.map((Program program) {
      final List<ProgramExercise> kept =
          program.exercises.where((ProgramExercise e) => !isTarget(e)).toList();
      if (kept.length == program.exercises.length) return program;
      return program.copyWith(exercises: kept);
    }).toList(growable: false);

    final List<ProgramExercise> workoutExercises = activeWorkout.exercises
        .where((ProgramExercise e) => !isTarget(e))
        .toList(growable: false);
    if (workoutExercises.length != activeWorkout.exercises.length) {
      final bool wasCurrent =
          activeWorkout.currentExercise.trim().toLowerCase() == lowerName;
      final ProgramExercise? next =
          workoutExercises.isEmpty ? null : workoutExercises.first;
      activeWorkout = activeWorkout.copyWith(
        exercises: workoutExercises,
        currentExercise:
            wasCurrent ? (next?.name ?? '') : activeWorkout.currentExercise,
        weightInput: wasCurrent
            ? (next == null ? '0' : _weightText(next))
            : activeWorkout.weightInput,
        repsInput: wasCurrent ? (next?.reps ?? 10) : activeWorkout.repsInput,
      );
    }

    final ExerciseRepository? repository = _exercises;
    if (repository != null) {
      unawaited(repository.softDelete(exerciseId));
    }
    unawaited(persist());
    notifyListeners();
    showToast(
      AfStrings.fill(AfStrings.discoverDeletedToast, <String, Object?>{
        'name': target.name,
      }),
    );
    return true;
  }

  // ---------------------------------------------------------------- profile

  void saveProfile({
    required String username,
    required String email,
    required String gender,
    required String dobMonth,
    required String weightKg,
    required String heightCm,
    String dobDay = '',
    String dobYear = '',
  }) {
    user = user.copyWith(
      username: username.trim().isEmpty ? 'Alex' : username.trim(),
      email: email.trim().isEmpty ? 'alex@example.com' : email.trim(),
      gender: gender,
      dobDay: dobDay,
      dobMonth: dobMonth,
      dobYear: dobYear,
      weightKg: weightKg,
      heightCm: heightCm,
    );
    final AppAccount? account = _accountFor(user.id);
    if (account != null) {
      accounts = accounts
          .map(
            (AppAccount a) => a.id == account.id
                ? a.copyWith(
                    username: user.username,
                    email: user.email,
                    gender: user.gender,
                    dobDay: user.dobDay,
                    dobMonth: user.dobMonth,
                    dobYear: user.dobYear,
                    weightKg: user.weightKg,
                    heightCm: user.heightCm,
                  )
                : a,
          )
          .toList();
    }
    unawaited(persist());
    notifyListeners();
    showToast('Profile updated!');
  }

  // ------------------------------------------------------------------ misc

  void setCatalogueFilter(String filter) {
    catalogueFilter = filter;
    discoverVisibleLimit = 60;
    notifyListeners();
  }

  void setCatalogueSearch(String value) {
    catalogueSearch = value;
    discoverVisibleLimit = 60;
    notifyListeners();
  }

  void setHistoryFilter(String filter) {
    historyFilter = filter;
    notifyListeners();
  }

  void setHistorySearch(String value) {
    historySearch = value;
    notifyListeners();
  }

  /// Restores the seeded demo data.
  ///
  /// Only reachable from Settings in debug builds (`kDebugMode`), after the
  /// confirmation dialog. It rewrites the in-memory demo data and persists it,
  /// so the next launch is back to the seed as well.
  void resetDemoState() {
    final DateTime now = _now;
    final String userId = _currentUserId;
    _endRest();
    catalogue = SeedData.catalogue(now, userId: userId);
    _initializeUserState(userId, seedDemoHistory: true);
    _userStates[userId] = _snapshotCurrentUser();
    unawaited(persist());
    unawaited(_loadCatalogue());
    notifyListeners();
    showToast('Seeded data restored.', kind: ToastKind.info);
  }

  // ------------------------------------------------------------- rest timer

  int get restTotalSeconds => activeWorkout.restTotalSeconds;

  /// Seconds left, always derived from the stored end time so the countdown
  /// stays correct while the app is backgrounded.
  int get restSecondsRemaining {
    if (restEndTime == null) return activeWorkout.restSeconds;
    final int remaining =
        (restEndTime!.difference(DateTime.now()).inMilliseconds / 1000).ceil();
    return remaining < 0 ? 0 : remaining;
  }

  bool get isTimerRunning => restRunning;

  /// Starts (or resumes) the countdown.
  ///
  /// Only the end time is stored; the 250 ms ticker just refreshes the UI, so
  /// the remaining time stays correct after the app was in the background.
  /// Reaching zero fires the bell, the vibration and [onRestTimerFinished]
  /// here (not on the screen), so the feedback still happens when the user
  /// navigated away.
  void startRestTimerCountdown() {
    timerRunId += 1;
    restRunning = true;
    restCompleted = false;
    // Resume from what is left, or restart the target when nothing is left.
    final int seconds = activeWorkout.restSeconds > 0
        ? activeWorkout.restSeconds
        : activeWorkout.restTotalSeconds;
    restEndTime = DateTime.now().add(Duration(seconds: seconds));
    restTimerNotifications?.cancelAutoOpen();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (restEndTime == null) return;
      final int remaining = restSecondsRemaining;
      activeWorkout = activeWorkout.copyWith(restSeconds: remaining);
      if (remaining <= 0) {
        _ticker?.cancel();
        restRunning = false;
        restCompleted = true;
        restEndTime = null;
        _lastRestEndNotifiedAt = DateTime.now();
        activeWorkout = activeWorkout.copyWith(restSeconds: 0);
        restTimerNotifications?.showFinished(
          exercise: _restExerciseLabel,
          openAppOnRestEnd: settings.openAppOnRestEnd,
        );
        // Feedback lives here rather than on the screen so it still fires when
        // the app is backgrounded or the user navigated away.
        if (settings.bellSound) {
          unawaited(RestAlerts.instance.playBell());
        }
        if (settings.hapticFeedback) {
          unawaited(RestAlerts.instance.vibrate());
        }
        onRestTimerFinished?.call();
      }
      notifyListeners();
    });
    _syncRestNotification();
    notifyListeners();
  }

  /// The exercise the ongoing rest notification talks about.
  String get _restExerciseLabel => activeWorkout.currentExercise.isEmpty
      ? 'your workout'
      : activeWorkout.currentExercise;

  /// Pushes the countdown into the OS notification, or clears it when nothing
  /// is running or the user switched rest notifications off.
  void _syncRestNotification() {
    final DateTime? end = restEndTime;
    if (!restRunning || end == null) {
      restTimerNotifications?.cancelProgress();
      restTimerNotifications?.cancelAutoOpen();
      return;
    }
    if (!settings.restNotifications) {
      restTimerNotifications?.cancelProgress();
      return;
    }
    restTimerNotifications?.showProgress(
      exercise: _restExerciseLabel,
      endTime: end,
      openAppOnRestEnd: settings.openAppOnRestEnd,
    );
  }

  /// Schedules the native alarm when the app goes to the background while a
  /// rest is running and the user opted into opening AtomicFit at rest end.
  void handleAppBackgrounded() {
    final DateTime? end = restEndTime;
    if (!settings.openAppOnRestEnd || !restRunning || end == null) {
      restTimerNotifications?.cancelAutoOpen();
      return;
    }
    restTimerNotifications?.scheduleAutoOpen(
      exercise: _restExerciseLabel,
      endTime: end,
    );
  }

  /// Cancels the native alarm when the user returns to the app; the in-app
  /// ticker takes over again and must not trigger a redundant launch.
  void handleAppForegrounded() {
    restTimerNotifications?.cancelAutoOpen();
  }

  /// Handles a rest-over event delivered by the native alarm or a notification
  /// tap. Stops the countdown, gives the rest-complete feedback and returns
  /// false when the same completion was already handled a moment ago.
  bool handleRestEndedByAlarm() {
    restTimerNotifications?.cancelProgress();
    restTimerNotifications?.cancelAutoOpen();
    final DateTime now = DateTime.now();
    final DateTime? last = _lastRestEndNotifiedAt;
    if (last != null && now.difference(last) < const Duration(seconds: 3)) {
      return false;
    }
    _lastRestEndNotifiedAt = now;
    final bool wasRunning = restRunning || restEndTime != null;
    _ticker?.cancel();
    restRunning = false;
    restCompleted = true;
    restEndTime = null;
    activeWorkout = activeWorkout.copyWith(restSeconds: 0);
    if (settings.bellSound) {
      unawaited(RestAlerts.instance.playBell());
    }
    if (settings.hapticFeedback) {
      unawaited(RestAlerts.instance.vibrate());
    }
    if (wasRunning) unawaited(persist());
    showToast(AfStrings.timerCompleteToast);
    return true;
  }

  /// Invoked when the countdown reaches zero. The screen reacts to it.
  void Function()? onRestTimerFinished;

  void pauseRestTimer() {
    if (!restRunning) return;
    restRunning = false;
    final int remaining = restSecondsRemaining;
    restEndTime = null;
    _ticker?.cancel();
    activeWorkout = activeWorkout.copyWith(restSeconds: remaining);
    _syncRestNotification();
    notifyListeners();
  }

  void resetRestTimer() {
    restRunning = false;
    restCompleted = false;
    restEndTime = null;
    _ticker?.cancel();
    activeWorkout = activeWorkout.copyWith(
      restSeconds: activeWorkout.restTotalSeconds,
    );
    _syncRestNotification();
    notifyListeners();
  }

  /// Stops the countdown and removes the OS notification, without notifying
  /// listeners. Used when a rest is over for good: Back to workout, finishing
  /// a workout, or starting another one.
  void _endRest() {
    restRunning = false;
    restCompleted = false;
    restEndTime = null;
    _ticker?.cancel();
    activeWorkout = activeWorkout.copyWith(restSeconds: 0);
    _syncRestNotification();
  }

  void skipRestTimer() {
    _endRest();
    notifyListeners();
  }

  /// Applies a ±15 second adjustment to the countdown.
  ///
  /// The new value also becomes the target duration, so every later set rests
  /// for the same time (the prototype keeps the last chosen duration).
  void adjustRestSeconds(int delta) {
    final int total = (activeWorkout.restTotalSeconds + delta).clamp(15, 10800);
    final int current =
        restRunning ? restSecondsRemaining : activeWorkout.restSeconds;
    final int next = (current + delta).clamp(0, total);
    activeWorkout = activeWorkout.copyWith(
      restSeconds: next,
      restTotalSeconds: total,
    );
    if (restRunning) {
      restEndTime = DateTime.now().add(Duration(seconds: next));
      _syncRestNotification();
    }
    notifyListeners();
  }

  /// Applies an edited minutes/seconds duration.
  String? setTimerDuration(int minutes, int seconds) {
    if (minutes < 0 || seconds < 0) {
      return 'Timer duration cannot be negative.';
    }
    if (seconds > 59) return 'Seconds must be between 0 and 59.';
    final int total = minutes * 60 + seconds;
    if (total <= 0) return 'Timer duration must be greater than 0 seconds.';
    if (total > 180 * 60) return 'Timer duration cannot exceed 180 minutes.';
    activeWorkout = activeWorkout.copyWith(
      restTotalSeconds: total,
      restSeconds: total,
    );
    restEndTime = null;
    restRunning = false;
    restCompleted = false;
    _ticker?.cancel();
    _syncRestNotification();
    notifyListeners();
    return null;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _sensorTicker?.cancel();
    _toastTimer?.cancel();
    super.dispose();
  }
}

double _roundToHalf(double value) => (value * 2).round() / 2;

String _trimWeight(double value) {
  final String text = value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

List<Map<String, dynamic>> _mapList(dynamic value) {
  if (value is! List) return const <Map<String, dynamic>>[];
  return value
      .whereType<Map<dynamic, dynamic>>()
      .map((Map<dynamic, dynamic> e) => e.cast<String, dynamic>())
      .toList(growable: false);
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final Iterator<T> it = iterator;
    return it.moveNext() ? it.current : null;
  }
}
