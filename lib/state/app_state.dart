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

part 'app_state_accounts.dart';
part 'app_state_settings.dart';
part 'app_state_programs.dart';
part 'app_state_workout.dart';
part 'app_state_history.dart';
part 'app_state_scheduling.dart';
part 'app_state_quiz.dart';
part 'app_state_catalogue.dart';
part 'app_state_rest_timer.dart';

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

  /// The longest exercise name the rename dialog accepts.
  static const int maxExerciseNameLength = 40;

  /// The longest note a workout can carry.
  static const int maxSessionNoteLength = 500;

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

  /// Invoked when the countdown reaches zero. The screen reacts to it.
  void Function()? onRestTimerFinished;

  /// The microphone behind the voice log. Boot replaces it with the real
  /// recognizer; tests leave the [UnavailableSpeechSource] default in place or
  /// inject their own fake.
  SpeechSource speech = const UnavailableSpeechSource();

  /// Whether the microphone explanation has been shown. The OS only prompts
  /// once, so this lives for the session and is not persisted.
  bool micExplained = false;

  // ----------------------------------------------------------- scheduling
  /// Workouts the user planned from the Home calendar.
  List<ScheduledWorkout> scheduledWorkouts = <ScheduledWorkout>[];

  /// Keeps the operating system's reminder list in step with
  /// [scheduledWorkouts]. Left null in tests, where scheduling stays in-app.
  WorkoutReminderScheduler? reminders;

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

  // ------------------------------------------------------------------ toast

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

  /// Lets the feature part files notify listeners while keeping
  /// [ChangeNotifier.notifyListeners] protected to this class.
  void notifyStateChanged() {
    notifyListeners();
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
