/// Every user-facing string, copied verbatim from the web prototype
/// (`index.html`). Screens reference these constants instead of literals.
class AfStrings {
  const AfStrings._();

  // ---------------------------------------------------------------- app level
  static const String appName = 'AtomicFit';
  static const String tagline = 'Log it. Keep going.';
  static const String appTitle = 'AtomicFit — Adaptive Workout Tracker';

  // ------------------------------------------------------- startup failure
  static const String startupErrorTitle = 'AtomicFit could not start';
  static const String startupErrorMessage =
      'Something went wrong while preparing the local data on this device.\n\n'
      'Your phone is fine — nothing was deleted. Try again, and if it keeps '
      'happening send this screen to the team.';
  static const String startupErrorDetailLabel = 'Technical detail';
  static const String startupErrorRetry = 'Try again';

  // ------------------------------------------------------------- screen titles
  static const String titleHome = 'AtomicFit';
  static const String titlePrograms = 'My Programs';
  static const String titleWorkout = 'Workout';
  static const String titleTimer = 'Rest Timer';
  static const String titleWorkoutComplete = 'Workout Complete';
  static const String titleHistory = 'History';
  static const String titleDiscover = 'Discover';
  static const String titleProfile = 'Profile';
  static const String titleSettings = 'Settings';
  static const String titleQuizPrompt = 'Adaptive Check-In';
  static const String titleQuizQuestion = 'Adaptive Quiz';
  static const String titleQuizExplainer = 'Program Adjustment';
  static const String titleQuizAdjusted = 'Adjusted Plan';

  // ------------------------------------------------------------------- login
  static const String loginEyebrow = 'Welcome back';
  static const String loginTitle = 'Log in to AtomicFit';
  static const String loginEmailLabel = 'Email';
  static const String loginEmailPlaceholder = 'alex@example.com';
  static const String loginPasswordLabel = 'Password';
  static const String loginPasswordPlaceholder = '••••••••';
  static const String loginForgotPassword = 'Forgot password?';
  static const String loginButton = 'Log in';
  static const String loginNoAccount = "Don't have an account?";
  static const String loginCreateAccount = 'Create account';
  static const String loginError = 'Incorrect email or password';
  static const String loginAccountNotFound =
      'No account found for that email or username';
  static const String loginNotFoundTitle = 'Account not found';
  static const String loginNotFoundBody =
      'No local account matches that email or username. Would you like to '
      'create one? Nothing on this device has been changed.';
  static const String loginNotFoundCreate = 'Create account';
  static const String loginNotFoundDismiss = 'Not now';
  static const String loginWelcomeToast = 'Welcome back, {name}!';
  static const String forgotTitle = 'Forgot password?';
  static const String forgotBody =
      'AtomicFit is offline and stores accounts only on this device, so it '
      'cannot send email or reset a password automatically. If you remember '
      'your password, log in as usual. Otherwise create a new local account.';
  static const String forgotClose = 'Got it';
  static const String cancel = 'Cancel';
  static const String close = 'Close';

  // ----------------------------------------------------------------- register
  static const String registerEyebrow = 'AtomicFit Onboarding';
  static const String registerTitle = 'Create your AtomicFit account';
  static const String registerUsername = 'Username';
  static const String registerUsernamePlaceholder = 'Your name';
  static const String registerEmailLabel = 'Email';
  static const String registerEmailPlaceholder = 'you@example.com';
  static const String registerPassword = 'Password';
  static const String registerConfirmPassword = 'Confirm password';
  static const String registerDob = 'Date of birth';
  static const String registerGender = 'Gender';
  static const String registerSelectOption = 'Select an option';
  static const String genderMale = 'Male';
  static const String genderFemale = 'Female';
  static const String genderPreferNot = 'Prefer not to say';
  static const String registerTerms = 'I accept the terms';
  static const String registerButton = 'Create account';
  static const String registerSubmit = 'Register';
  static const String registerInvalidEmail =
      'Please enter a valid email address';
  static const String registerPasswordRequired = 'Please enter a password';
  static const String registerPasswordRule =
      'Password must be at least 8 characters and include a letter and a number';
  static const String registerEmailTaken =
      'An account with this email already exists';
  static const String registerHasAccount = 'Already have an account?';
  static const String registerLogin = 'Log in';
  static const String registerPasswordMismatch = 'Passwords do not match';
  static const String registerTermsMissing = 'Please accept the terms';
  static const String registerCreatedToast = 'Account created for {name}!';

  // -------------------------------------------------------------------- home
  static const String homeWelcome = 'Welcome back, {name}';
  static const String homeCurrentProgram = 'Current Program:';
  static const String homeNoExercises = 'No exercises configured';
  static const String homeStartProgram = 'Start {program}';
  static const String homeContinueProgram = 'Continue {program} ({sets} sets)';
  static const String homeEmptyWorkout = 'Empty Workout';
  static const String homeQuizTitle = "Let's restart at your pace";
  static const String homeQuizSubtitle =
      'Take a short quiz to adjust your program load.';
  static const String homeQuizButton = 'Quiz';
  static const String homeDismiss = '✕';
  static const String homeWorkoutsLogged = 'Workouts logged:';
  static const String homeHistoryLink = 'History →';
  static const String homeMyPrograms = 'My Programs';
  static const String homeManageAll = 'Manage all ({count})';
  static const String badgeCurrent = 'Current';
  static const String badgeAdjusted = 'Adjusted';
  static const String homeSelect = 'Select';
  static const String homeStart = 'Start';
  static const String calendarRestDayToast =
      '{month} {day}: Rest day (No logged session)';
  static const String calendarDayTitle = '{month} {day} • {name}';
  static const String calendarToday = 'Today';
  static const String calendarTotalReps = 'Total Reps: {reps}';
  static const String calendarTotalVolume = 'Total Volume: {volume} kg';
  static const String openInHistory = 'Open in History';
  static const String quizSnoozedToast =
      'Quiz reminder snoozed. You can launch it anytime from Settings.';

  // -------------------------------------------------------------- quiz prompt
  static const String quizNonDiagnostic =
      'Non-diagnostic quiz · used only to adjust your workouts';
  static const String quizPromptTitle = "Let's restart at your pace";
  static const String quizPromptBody =
      "It's been a while since your last workout. Take a short quiz so we can "
      'adjust your program to your current level.';
  static const String quizTuningHeader = 'What the Adaptive Engine tunes:';
  static const String quizTuningVolume = 'Set volume & target weight';
  static const String quizTuningVolumeValue = '-10% to -15%';
  static const String quizTuningDuration = 'Session duration target';
  static const String quizTuningDurationValue = '25 min (-10 min)';
  static const String quizTuningRest = 'Rest timer intervals';
  static const String quizTuningRestValue = 'Auto-adjusted';
  static const String quizStartFull = 'Start quiz (Full 10 Questions)';
  static const String quizNotNow = 'Not now';

  // ------------------------------------------------------------- quiz question
  static const String quizQuestionIndex = 'Question {index} / {total}';
  static const String quizNext = 'Next question →';
  static const String quizSeeWhatChanged = 'See what changed →';
  static const String quizBack = '← Back';

  // ------------------------------------------------------------ quiz explainer
  static const String quizWhyTitle = 'Why we changed your program';
  static const String quizWhyBody =
      "Based on your answers, we're suggesting an adjusted program that fits "
      'your current energy, motivation, and time.';
  static const String quizSessionLength = 'Session length';
  static const String quizIntensity = 'Intensity';
  static const String quizFrequency = 'Frequency';
  static const String quizWeightAdjustment = 'Weight adjustment';
  static const String quizSeeAdjustedPlan = 'See Adjusted Plan →';
  static const String quizBackToQuiz = '← Back to Quiz';

  // ----------------------------------------------------------- quiz adjusted
  static const String quizPlanReady = 'Adaptive Plan Ready';
  static const String quizAdjustedTitle = 'Adjusted program';
  static const String quizAdjustedBody =
      'Review your modified sets and working weights before starting your session.';
  static const String quizAdjustedSets = '{sets} Sets × {reps} Reps';
  static const String quizAccept = 'Accept program & Start Workout';
  static const String quizKeepOld = 'Keep my old program';
  static const String quizAdjustedBodyUnchanged =
      'Your answers point to no load change, so your program stays exactly as '
      'it is.';
  static const String quizAcceptUnchanged = 'Keep my program & Start Workout';
  static const String quizAcceptedToast =
      'Adjusted program accepted ({pct} load applied)!';
  static const String quizKeptOldToast = 'Kept original program weights.';

  // ------------------------------------------------------------- scheduling
  static const String scheduleTitle = 'Schedule a workout';
  static const String scheduleBody =
      'Choose a time and a program. You will get a reminder on the day.';
  static const String scheduleDate = 'Date';
  static const String scheduleTime = 'Time';
  static const String scheduleHour = 'Hour (0-23)';
  static const String scheduleMinute = 'Minute (0-59)';
  static const String scheduleHourError = 'Hour must be between 0 and 23.';
  static const String scheduleMinuteError = 'Minutes must be between 0 and 59.';
  static const String scheduleProgram = 'Program';
  static const String scheduleSave = 'Schedule';
  static const String scheduleCancel = 'Cancel';
  static const String scheduleRemove = 'Remove';
  static const String scheduleSavedToast = 'Workout scheduled for {when}.';
  static const String scheduleRemovedToast = 'Scheduled workout removed.';
  static const String scheduleWhenTitle = '{month} {day} · {name} at {time}';
  static const String scheduleNoPrograms =
      'Create a program first, then you can schedule it.';
  static const String homeUpNext = 'Up next';
  static const String homeUpNextEmpty =
      'Nothing scheduled. Tap an empty day on the calendar to plan a workout.';
  static const String homeUpNextStart = 'Start';
  static const String homeUpNextCancel = 'Cancel';

  // ----------------------------------------------------------------- programs
  static const String programsIntro =
      'Select a program to load its exercises and targets into your workout.';
  static const String programsNew = '+ New Program';
  static const String programsStart = 'Start Workout';
  static const String programsSetCurrent = 'Set Current';
  static const String programsDelete = 'Delete';
  static const String programsMeta =
      '{duration} • {frequency} • {count} exercises';
  static const String programsExerciseRow =
      '{sets} sets × {reps} reps · {kg} kg';
  static const String programsNoExercises =
      'No exercises yet. Add exercises during workout.';
  static const String programsEmpty =
      'No programs yet. Click "+ New Program" to build one!';
  static const String programsDeleteTitle = 'Delete "{name}"?';
  static const String programsDeleteBody =
      'Are you sure you want to permanently delete {name}? This action will '
      'remove it from your programs and saved storage.';
  static const String programsDeleteActiveWarning =
      'This program is currently active. Deleting it will safely switch your '
      'active workout to another available program.';
  static const String programsSelectedToast =
      'Selected "{name}" as current program!';
  static const String programsLoadedToast = 'Loaded {name} ({count} exercises)';
  static const String programsNameLabel = 'Program Name';
  static const String programsNamePlaceholder = 'e.g. Upper Body Express';
  static const String programsTypeLabel = 'Type';
  static const String programsSetsLabel = 'Sets';
  static const String programsRepsLabel = 'Reps';
  static const String programsWeightLabel = 'Weight (kg)';
  static const String programsAddExercise = 'Add Exercise';
  static const String programsDoneSelecting = 'Done Selecting';
  static const String programsSelectedExercises =
      'Selected Exercises ({count})';
  static const String programsCreateTitle = 'Create Custom Program';
  static const String programsEditTitle = 'Edit Program';
  static const String programsEdit = 'Edit';
  static const String programsSave = 'Save Program';
  static const String programsSaveChanges = 'Save Changes';
  static const String programsUpdatedToast = '"{name}" updated.';
  static const String programsCreatedToast = '"{name}" created.';
  static const String programsPerExercise = 'Sets · Reps · Weight (kg)';
  static const String programsRemoveExercise = 'Remove exercise';
  static const String programsReorderHint =
      'Hold the handle and drag to change the exercise order.';
  static const String programsReorderTooltip = 'Reorder exercise';
  static const String programsReorderToast = 'Exercise order saved.';
  static const String programsNameRequired = 'Please enter a program name.';
  static const String programsExerciseRequired =
      'Please select at least one exercise from Discover.';

  // Programs sections: My programs / Pre-existing programs / Progression
  static const String programsSectionMine = 'My programs';
  static const String programsSectionPreExisting = 'Pre-existing programs';
  static const String programsSectionProgression = 'Progression';
  static const String programsProgress = 'Progress';
  static const String programsPreExistingIntro =
      'Ready-made programs you can add to your plans. New programs will be '
      'listed here as they become available.';
  static const String programsPreExistingEmptyTitle =
      'No pre-existing programs yet';
  static const String programsPreExistingEmptyBody =
      'This library is empty for now. Check back later for ready-made plans.';
  static const String programsProgressionByExercise = 'By exercise';
  static const String programsProgressionByProgram = 'By program';
  static const String programsProgressionExerciseLabel = 'Exercise';
  static const String programsProgressionProgramLabel = 'Program';
  static const String programsProgressionWindowRecent = 'Last 12';
  static const String programsProgressionWindowAll = 'All';
  static const String programsProgressionMetricHint =
      'Volume per session: weight × reps (kg)';
  static const String programsProgressionEmpty =
      'No workouts logged yet. Finish a workout to see your progression here.';
  static const String programsProgressionNoExerciseData =
      'No logged sets for "{name}" yet.';
  static const String programsProgressionNoProgramData =
      'No workouts logged for "{name}" yet.';
  static const String programsProgressionLatest = 'Latest: {volume} kg';
  static const String programsProgressionChange =
      '{delta} kg vs previous session';
  static const String programsProgressionSessions = '{count} sessions shown';
  static const String programsProgressionChartSemantics =
      'Progression chart for {name}: {count} sessions, from {first} kg to '
      '{last} kg.';
  static const String programsProgressionNoPrograms =
      'No programs to chart yet. Create a program in My programs first.';

  // ------------------------------------------------------------ active workout
  static const String workoutCurrentExercise = 'Current Exercise';
  static const String workoutNoneSelected = 'None Selected';
  static const String workoutTarget =
      'Target: {sets} sets × {reps} reps @ {kg} kg';
  static const String workoutLogged = 'Logged: {done}/{total}';
  static const String workoutNoExerciseHint =
      'Select a program or add an exercise from Discover to begin logging.';
  static const String workoutWeightLabel = 'Weight (kg)';
  static const String workoutRepsLabel = 'Reps';
  static const String workoutMinusOneRep = '-1 reps';
  static const String workoutPlusOneRep = '+1 reps';
  static const String workoutAddSet = 'Add Set';
  static const String workoutLoggedSets = 'Logged Sets ({count})';
  static const String workoutTotalVolume = 'Total Vol: {volume} kg';
  static const String workoutNoSets =
      'No sets logged yet. Tap "Add Set" above to record your first set.';
  static const String workoutInputChannel =
      'Input channel: {method} (Change in Settings)';
  static const String workoutOpenExerciseInfo = 'Exercise info';
  static const String workoutRenameTooltip = 'Rename exercise';
  static const String workoutRenameTitle = 'Rename exercise';
  static const String workoutRenameHint = 'Exercise name';
  static const String workoutRenameSave = 'Save';
  static const String workoutRenameEmpty = 'Please enter an exercise name.';
  static const String workoutRenameDuplicate =
      'Another exercise in this workout already uses that name.';
  static const String workoutRenameTooLong =
      'Keep the name to {max} characters or fewer.';
  static const String workoutRenameNoExercise = 'Select an exercise first.';
  static const String workoutRecentCommands = 'Recent commands';
  static const String workoutTapToExpand = 'Tap a group to see its sets';
  static const String workoutGroupedSets = '{reps}';
  static const String workoutRemoveGroup = 'Remove these logged sets';
  static const String workoutRemoveGroupTitle = 'Remove this group?';
  static const String workoutRemoveGroupBody =
      'This removes {count} logged sets for {exercise}.';
  static const String remove = 'Remove';
  static const String lockWidgetLabel = 'LOCK SCREEN';
  static const String lockWidgetBrand = 'ATOMFIT';
  static const String lockWidgetSet = 'Set {n} of {total}';
  static const String lockWidgetReps = 'reps';
  static const String lockWidgetAddSet = 'Add set';
  static const String lockWidgetNext = 'Next exercise';
  static const String lockWidgetRest = 'Rest';
  static const String lockWidgetRestOver = 'Rest over — next set ready';
  static const String lockWidgetSkip = 'Skip rest';
  static const String lockWidgetOpen = 'Open widget';
  static const String lockWidgetPreviewNote =
      'In-app preview of the lock-screen panel.';
  static const String lockWidgetEmpty =
      'Start a workout to use the lock screen widget.';
  static const String workoutFinish = 'Finish Workout';
  static const String workoutFinishConfirmTitle = 'Finish workout?';
  static const String workoutFinishConfirmBody =
      'Your logged sets will be saved to History.';
  static const String workoutFinishConfirmAction = 'Finish Workout';
  static const String workoutAutoMicroToast = 'Saved as a micro session.';
  static const String workoutSetNumber = 'Set {number}';
  static const String workoutSetSummary = '{kg} kg × {reps} reps';
  static const String workoutVoicePlaceholder = 'type a command';
  static const String workoutVoiceHint =
      'Say or type a command: "add 10 reps" · "subtract 5 reps" · '
      '"set reps to 12" · "finished set"';
  static const String workoutVoiceRun = 'Run';
  static const String workoutVoiceSpeak = 'Speak';
  static const String workoutVoiceStop = '⏹ Stop';
  static const String workoutVoiceListening =
      'Listening… say "add 10 reps", "set reps to 12" or "finished set".';
  static const String workoutVoiceSpeakTooltip = 'Speak a command';
  static const String workoutVoiceStopTooltip = 'Stop listening';
  static const String workoutMicExplainTitle = 'Microphone';
  static const String workoutMicExplainBody =
      'AtomicFit listens only while you hold the mic open, turns what you say '
      'into a set, and never stores the audio.';
  static const String workoutMicExplainContinue = 'Continue';
  static const String workoutMicExplainCancel = 'Not now';
  static const String workoutMicDenied =
      'Microphone access is off. Allow it in Android settings, or type the '
      'command instead.';
  static const String workoutMicUnavailable =
      'Speech recognition is not available on this device. Type the command '
      'instead.';
  static const String workoutMicFailed =
      'The microphone did not start. Try again, or type the command instead.';
  static const String workoutMicEmpty = 'I did not hear anything. Try again.';
  static const String workoutVoiceUnknown =
      'I did not catch that. Try "add 10 reps", "subtract 5 reps", '
      '"set reps to 12" or "finished set".';
  static const String voiceAddedToast =
      'Added {count} reps · {reps} in this set.';
  static const String voiceRemovedToast =
      'Removed {count} reps · {reps} in this set.';
  static const String voiceRepsSetToast = 'Reps set to {reps}.';
  static const String voiceRepsAtZero = 'Reps are already at 0.';
  static const String voiceRepsAtMax = 'Reps are already at 999.';
  static const List<String> voiceCommandExamples = <String>[
    'add 10 reps',
    'subtract 5 reps',
    'set reps to 12',
    'finished set',
  ];
  static const String workoutLockscreen = '🔒 Lockscreen Quick-Log:';
  static const String workoutWeightInvalid =
      'Please enter a valid weight in kg (0 or greater).';
  static const String workoutWeightNotNumber =
      'Weight (kg) must be a valid non-negative number.';
  static const String workoutWeightRange =
      'Weight (kg) must be between 0 and 1000.';
  static const String workoutNeedExercise =
      'Please add or select an exercise first.';
  static const String workoutLoggedToast =
      'Logged Set #{index} for {exercise} ({kg} kg × {reps} reps)';
  static const String workoutFinishEmptyToast =
      'Log at least one set before finishing your workout.';

  // ---------------------------------------------------------------- rest timer
  static const String timerTitle = 'Rest Countdown';
  static const String timerRunning = 'Running';
  static const String timerPaused = 'Paused';
  static const String timerReady = 'Ready';
  static const String timerMinutes = 'Minutes';
  static const String timerSeconds = 'Seconds';
  static const String timerTargetLine =
      'Target Duration: {duration} · Exercise: {exercise}';
  static const String timerGeneralRest = 'General Rest';
  static const String timerReset = 'Reset';
  static const String timerPause = 'Pause';
  static const String timerResume = 'Continue';
  static const String timerMinus15 = '-15s';
  static const String timerPlus15 = '+15s';
  static const String timerSkip = 'Skip Rest';
  static const String timerBackToWorkout = 'Back to Workout';
  static const String timerErrorEmpty =
      'Please enter a duration in minutes or seconds.';
  static const String timerErrorNotWhole =
      'Invalid input: minutes and seconds must be whole numbers.';
  static const String timerErrorNegative = 'Timer duration cannot be negative.';
  static const String timerErrorSeconds = 'Seconds must be between 0 and 59.';
  static const String timerErrorZero =
      'Timer duration must be greater than 0 seconds.';
  static const String timerErrorTooLong =
      'Timer duration cannot exceed 180 minutes.';
  static const String timerCompleteToast =
      '🔔 Rest complete! Ready for your next set.';
  static const String timerDonePill = '🔔 Rest Done';

  // ---------------------------------------------------------- workout complete
  static const String completeBadge = '{type} session saved';
  static const String completeTitle = 'Workout completed';
  static const String completeSubtitle = 'Log it. Keep going. • {name}';
  static const String completeTotalTime = 'Total time';
  static const String completeTotalSets = 'Total sets';
  static const String completeTotalVolume = 'Total Volume';
  static const String completeTotalReps = 'Total Reps';
  static const String completeChannelsUsed = 'Input channels used:';
  static const String completeGoHome = 'Go to home page';
  static const String completeViewHistory = 'View in Workout History';
  static const String completeNoteLabel = 'Add a note (optional)';
  static const String completeNoteHint =
      'How did it feel? Anything worth remembering.';
  static const String completeNoteSave = 'Save note';
  static const String completeNoteSaved = 'Note saved.';
  static const String completeNoteRemoved = 'Note removed.';

  // ------------------------------------------------------------------ history
  static const String historySearchPlaceholder = 'Search by program name';
  static const String historyStitchEnter = 'Stitch sessions';
  static const String historyStitchCancel = 'Cancel';
  static const String historyStitchHint =
      'Pick two sessions from the same day to combine them into one.';
  static const String historyStitchSelected = '{count}/2 selected';
  static const String historyStitchAction = 'Stitch {count}';
  static const String historyStitchSameSession = 'Pick two different sessions.';
  static const String historyStitchStitched =
      'A stitched session cannot be stitched again.';
  static const String historyStitchDifferentDay =
      'Both sessions must be from the same day.';
  static const String historyStitchPreviewTitle = 'Stitch these two?';
  static const String historyStitchPreviewBody =
      'The combined session keeps every set. Your history shows one stitched '
      'card with both sessions inside, and Unstitch puts them back.';
  static const String historyStitchConfirm = 'Stitch';
  static const String historyStitchBreakdown =
      '{sets} sets · {reps} reps · {volume} kg · {duration} min';
  static const String historyStitchedFrom = 'Stitched from {count} sessions:';
  static const String historyUnstitch = 'Unstitch';
  static const String historyUnstitchTitle = 'Unstitch this session?';
  static const String historyUnstitchBody =
      'The two original sessions come back as they were, with their own sets '
      'and totals. This cannot be undone.';
  static const String historyUnstitchConfirm = 'Unstitch';
  static const String historyDetail = 'Detail';
  static const String historyDelete = 'Delete';
  static const String historyEmpty = 'No workouts found';
  static const String historyTotalVolume = 'Total Volume: {volume} kg';
  static const String historyTotalReps = 'Total Reps: {reps}';
  static const String historyNoSetDetail =
      'Total {reps} reps across {count} logged sets.';
  static const String historyDeleteTitle = 'Delete this session?';
  static const String historyDeleteBody =
      'This removes the session from your history. This cannot be undone.';
  static const String historyUnstitchedToast =
      'Unstitched into {count} individual sessions.';
  static const String historyStitchedToast = 'Stitched {count} sessions.';
  static const String historyStitchIneligible =
      'Those two sessions cannot be stitched.';
  static const String historyStitchTwoOnly =
      'Two sessions are already picked. Remove one to change the pair.';
  static const String historyStitchPicked = '✓ Picked for stitching';
  static const String historyStitchTapToPick = 'Tap to pick this session';
  static const String historyNoteLabel = 'Your note';
  static const String historyNoteEdit = 'Edit note';
  static const String historyNoteAdd = 'Add note';
  static const String historyNoteEditTitle = 'Note about this workout';
  static const String historyCopy = 'Copy';
  static const String historyCopied = 'Workout copied to clipboard.';

  // ----------------------------------------------------------------- discover
  static const String discoverCustomTitle = 'Add Custom Exercise';
  static const String discoverManualEntry = 'Manual Entry';
  static const String discoverCustomNamePlaceholder =
      'Enter exercise name (e.g. Dumbbell Floor Press)';
  static const String discoverWeightPlaceholder = 'Weight kg';
  static const String discoverRepsPlaceholder = 'Reps';
  static const String discoverAddCustom = 'Add Custom Exercise';
  static const String discoverTarget = 'Target: {kg} kg × {reps} reps';
  static const String discoverAdd = 'Add';
  static const String discoverEmpty =
      'No matching exercises in catalogue. Use "Add Custom Exercise" above!';
  static const String discoverNameRequired =
      'Please enter an exercise name before adding.';
  static const String discoverCustomNameRequired =
      'Please enter a valid exercise name.';
  static const String discoverNameRequiredToast =
      'Please enter an exercise name.';
  static const String discoverAddedToast = 'Added "{name}" to Active Workout!';
  static const String discoverCustomAddedToast =
      'Added custom exercise "{name}"!';

  // ------------------------------------------------------------------ profile
  static const String profileMemberSince = 'Member since {date}';
  static const String profileSessions = 'Sessions';
  static const String profileVolume = 'Volume';
  static const String profileDetails = 'Personal Details';
  static const String profileUsername = 'Username';
  static const String profileEmail = 'Email';
  static const String profileGender = 'Gender';
  static const String profileDobMonth = 'Date of birth (Month)';
  static const String profileWeight = 'Weight (kg)';
  static const String profileHeight = 'Height (cm)';
  static const String profileUpdate = 'Update profile';
  static const String profileUpdatedToast = 'Profile updated!';

  // ----------------------------------------------------------------- settings
  static const String settingsInputChannel = 'Input Channel (Save-Set Service)';
  static const String settingsInputChannelBody =
      'Select how sets are logged during workouts (Manual, Sensor Auto-count, '
      'Voice, or Lockscreen).';
  static const String settingsActiveChannel = 'Active: {method}';
  static const String settingsManual = '⌨️ Manual';
  static const String settingsSensor = '⌚ Auto-count';
  static const String settingsVoice = '🎙️ Voice logging';
  static const String settingsLockscreen = '🔒 Lockscreen';
  static const String settingsTheme = 'Theme & Appearance';
  static const String settingsThemeBody =
      'Switch between Light Mode and Dark Mode';
  static const String settingsSectionAppearance = 'Appearance';
  static const String settingsSectionAppearanceBody = 'Light mode or dark mode';
  static const String settingsSectionDevice = 'Device';
  static const String settingsSectionDeviceBody =
      'Notifications, sensors, lock screen and haptics';
  static const String settingsSectionPreferences = 'Preferences';
  static const String settingsSectionPreferencesBody =
      'Timer sound and the adaptive engine';
  static const String settingsSectionAbout = 'About us';
  static const String settingsSectionAboutBody =
      'Version, credits and exercise data';
  static const String settingsBack = 'All settings';
  static const String settingsLightActive = 'Light Active';
  static const String settingsDarkActive = 'Dark Active';
  static const String settingsLightMode = '☀️ Light Mode';
  static const String settingsDarkMode = '🌙 Dark Mode';
  static const String settingsDevice = 'Device, Timer & Sensor Preferences';
  static const String settingsOpenOnRestEndTitle =
      'Open AtomicFit when rest ends';
  static const String settingsOpenOnRestEndDesc =
      'Bring AtomicFit to the front when the rest timer finishes while you are '
      'on the home screen, in another app, or the screen is locked.';
  static const String settingsOpenOnRestEndExplainTitle =
      'Open AtomicFit when rest ends?';
  static const String settingsOpenOnRestEndExplainBody =
      'AtomicFit needs notifications, alarms, and permission to display over '
      'other apps so it can come to the front when your rest finishes. You can '
      'change these later in system settings. If a permission is denied, '
      'AtomicFit falls back to a rest-complete notification.';
  static const String settingsOpenOnRestEndContinue = 'Continue';
  static const String settingsOpenOnRestEndPermissionsMissing =
      'Rest-end auto-open is on. Some permissions were not granted, so '
      'AtomicFit will use a notification instead until they are allowed.';
  static const String settingsAutoMicroTitle =
      'Automatic micro session classifier';
  static const String settingsAutoMicroDesc =
      'Save a finished workout as a micro session when it has fewer sets than '
      'planned, its exercises do not match the plan, and its volume is more '
      'than 500 kg below your last session of the same program.';
  static const String settingsBellTitle = 'Timer Completion Bell Sound';
  static const String settingsBellDesc =
      'Play a bell chime when the rest timer reaches 00:00';
  static const String settingsNotifTitle =
      'Background Rest-Timer Notifications';
  static const String settingsNotifDesc =
      'Show a local notification if rest ends after leaving the app';
  static const String settingsSensorTitle =
      'Sensor Auto-Detect (Accelerometer)';
  static const String settingsSensorDesc =
      'Automatically count reps during active sets';
  static const String settingsVoiceTitle = 'Voice Logging (Speech-to-Set)';
  static const String settingsVoiceDesc =
      'Log weight and reps hands-free via voice commands';
  static const String settingsLockscreenTitle = 'Lock Screen Quick-Log Widget';
  static const String settingsLockscreenDesc =
      'Enable 1-tap micro-workout set logging from lock screen';
  static const String settingsHapticTitle = 'Haptic Rest Timer Alerts';
  static const String settingsHapticDesc =
      'Vibrate when rest timer reaches 00:00';
  static const String settingsHapticTest = 'Test vibration';
  static const String settingsHapticTestToast =
      'Check your phone: three pulses should have played.';
  static const String settingsAdaptive = 'Adaptive Engine & State';
  static const String settingsTriggerQuiz = 'Trigger Inactivity Quiz';
  static const String settingsResetSeed = 'Reset Seeded Data';
  static const String settingsAboutCredits = 'About & Credits';
  static const String settingsAboutVersion =
      'AtomicFit v2.1 · Log it. Keep going.';
  static const String settingsAboutDevelopers = 'Developed by:';
  static const List<String> settingsAboutDeveloperNames = <String>[
    'Jonathan Gouw Alexandrio',
    'Alexander Marchiano',
    'Luiesrelio',
  ];
  static const String settingsAboutExerciseData = 'Exercise data by';
  static const String settingsLogOut = 'Log out';
  static const String settingsUpdatedToast = 'Updated {key} preference';
  static const String settingsNotificationsUnsupported =
      'System notifications are not supported on this device. In-app bell & '
      'visual alerts remain active.';
  static const String settingsNotificationsDenied =
      'Notification permission was denied. Enable notifications in system '
      'settings to receive rest timer alerts.';

  // --------------------------------------------------------- personal details
  static const String titlePersonalDetails = 'Personal details';
  static const String personalDetailsTitle = 'Personal details';
  static const String personalDetailsSubtitle =
      'Tell us a bit about yourself before heading to Home.';
  static const String personalDetailsUsername = 'Username';
  static const String personalDetailsUsernamePlaceholder =
      'Enter your username';
  static const String personalDetailsDob = 'Date of birth';
  static const String personalDetailsGender = 'Gender';
  static const String personalDetailsWeight = 'Weight (kg)';
  static const String personalDetailsWeightPlaceholder = 'e.g. 74.5';
  static const String personalDetailsHeight = 'Height (cm)';
  static const String personalDetailsHeightPlaceholder = 'e.g. 178';
  static const String personalDetailsContinue = 'Continue';
  static const String personalDetailsDay = 'Day';
  static const String personalDetailsMonth = 'Month';
  static const String personalDetailsYear = 'Year';
  static const String personalDetailsSavedToast =
      'Personal details saved! Welcome, {name}!';

  // ------------------------------------------------------ discover (new UI)
  static const String discoverTitle = 'Discover Exercises';
  static const String discoverSubtitle =
      'Browse all {count} exercises by body part and learn step-by-step form.';
  static const String discoverCustom = '+ Custom';
  static const String discoverSearchPlaceholder =
      'Search exercise, muscle, body part, or equipment...';
  static const String discoverClear = 'All / Clear';
  static const String discoverResultCount = '{count} exercises';
  static const String discoverResultCountOne = '1 exercise';
  static const String discoverShowAll = 'Show All ({count})';
  static const String discoverEmptyTitle =
      'No exercises found. Try another name or body part.';
  static const String discoverResetFilters = 'Reset filters to All';
  static const String discoverShowMore =
      'Show more exercises ({count} remaining)';
  static const String discoverViewInstructions = 'View instructions';
  static const String discoverAddToWorkout = '+ Add to Workout';
  static const String discoverTargetMuscles = 'Target: {muscles}';
  static const String discoverRepDbFooter = 'Exercise data by';
  static const String discoverRepDbLink = 'RepDB (repdb.co)';
  static const String discoverDeleteTooltip = 'Delete custom exercise';
  static const String discoverDeleteTitle = 'Delete "{name}"?';
  static const String discoverDeleteBody =
      'This removes "{name}" from Discover and from every program that uses '
      'it. Your logged history stays.';
  static const String discoverDeletedToast =
      'Removed "{name}" from your exercises and programs.';
  static const String discoverDeleteNotCustom =
      'Only custom exercises can be deleted.';

  // ------------------------------------------------- exercise detail (new)
  static const String titleExerciseGuide = 'Exercise Guide';
  static const String detailBackToDiscover = '← Back to Discover';
  static const String detailTargetMuscles = 'Target muscles';
  static const String detailPrimaryMuscles = 'Primary muscles';
  static const String detailSecondaryMuscles = 'Secondary muscles';
  static const String detailNone = 'None';
  static const String detailDescription = 'Description & Movement Purpose';
  static const String detailGoals = 'Goals:';
  static const String detailFormTips = 'Form tips';
  static const String detailNoInstructions =
      'Instructions are not available for this exercise yet';
  static const String detailNoTips = 'Form tips are not available yet.';
  static const String detailIllustrationPlaceholder =
      'Illustration placeholder';
  static const String detailStartPosition = 'Start position';
  static const String detailPeakPosition = 'Peak position';
  static const String detailExercisePosition = 'Exercise position';
  static const String detailUnilateral = 'Unilateral';
  static const String detailMet = '{value} MET';

  // ------------------------------------------------------------------ shared
  static const String delete = 'Delete';
  static const String removeSet = 'Remove set';
  static const String previousExercise = 'Previous exercise';
  static const String nextExercise = 'Next exercise';
  static const String openInSettings = 'Change in Settings';

  /// Replaces `{key}` placeholders in [template] with [values].
  static String fill(String template, Map<String, Object?> values) {
    String out = template;
    values.forEach((key, value) {
      out = out.replaceAll('{$key}', value?.toString() ?? '');
    });
    return out;
  }
}
