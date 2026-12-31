/// The AtomFit relational schema.
///
/// Every table is plain SQLite: user scoped rows, client generated UUIDs,
/// `created_at_utc` / `updated_at_utc` timestamps and an optional
/// `deleted_at_utc` soft delete — so a future Firebase implementation can
/// mirror the same shape without touching the UI.
library;

/// Legacy marker from the first schema draft; nothing reads it.
///
/// The version the database is actually opened with is
/// [initialSchemaVersion] (= `migrationSteps.length`). Adding a migration step
/// therefore bumps the version automatically — do not bump this constant.
const int kSchemaVersion = 1;

/// Name of the SQLite file inside the app's database directory.
const String kDatabaseName = 'atomfit.db';

/// The tables, in creation order.
const List<String> kTables = <String>[
  'accounts',
  'exercises',
  'programs',
  'sessions',
  'set_logs',
  'settings',
  'app_state',
];

/// `CREATE TABLE` statements for schema version 1.
const List<String> kCreateStatements = <String>[
  '''
CREATE TABLE accounts (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  email TEXT NOT NULL,
  username TEXT NOT NULL DEFAULT '',
  password_hash TEXT NOT NULL,
  password_salt TEXT NOT NULL,
  gender TEXT NOT NULL DEFAULT 'Prefer not to say',
  dob_day TEXT NOT NULL DEFAULT '',
  dob_month TEXT NOT NULL DEFAULT '',
  dob_year TEXT NOT NULL DEFAULT '',
  weight_kg TEXT NOT NULL DEFAULT '',
  height_cm TEXT NOT NULL DEFAULT '',
  personal_details_complete INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT '',
  created_at_utc TEXT NOT NULL,
  updated_at_utc TEXT NOT NULL,
  deleted_at_utc TEXT
)''',
  '''
CREATE TABLE exercises (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL DEFAULT '',
  name TEXT NOT NULL,
  name_en TEXT NOT NULL DEFAULT '',
  description TEXT NOT NULL DEFAULT '',
  description_en TEXT NOT NULL DEFAULT '',
  body_part TEXT NOT NULL DEFAULT '',
  body_part_label TEXT NOT NULL DEFAULT '',
  category TEXT NOT NULL DEFAULT '',
  exercise_category TEXT NOT NULL DEFAULT '',
  equipment TEXT NOT NULL DEFAULT '',
  difficulty TEXT NOT NULL DEFAULT '',
  primary_muscles TEXT NOT NULL DEFAULT '[]',
  secondary_muscles TEXT NOT NULL DEFAULT '[]',
  goals TEXT NOT NULL DEFAULT '[]',
  tags TEXT NOT NULL DEFAULT '[]',
  instructions TEXT NOT NULL DEFAULT '[]',
  tips TEXT NOT NULL DEFAULT '[]',
  images TEXT NOT NULL DEFAULT '{}',
  is_bodyweight INTEGER NOT NULL DEFAULT 0,
  is_unilateral INTEGER NOT NULL DEFAULT 0,
  met REAL,
  mechanic TEXT NOT NULL DEFAULT '',
  force_type TEXT NOT NULL DEFAULT '',
  variation_group TEXT NOT NULL DEFAULT '',
  default_kg REAL NOT NULL DEFAULT 0,
  default_reps INTEGER NOT NULL DEFAULT 10,
  default_sets INTEGER NOT NULL DEFAULT 3,
  is_custom INTEGER NOT NULL DEFAULT 0,
  search_index TEXT NOT NULL DEFAULT '',
  created_at_utc TEXT NOT NULL,
  updated_at_utc TEXT NOT NULL,
  deleted_at_utc TEXT
)''',
  '''
CREATE TABLE programs (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL DEFAULT '',
  name TEXT NOT NULL,
  split_group TEXT NOT NULL DEFAULT '',
  type TEXT NOT NULL DEFAULT '',
  duration TEXT NOT NULL DEFAULT '',
  frequency TEXT NOT NULL DEFAULT '',
  difficulty TEXT NOT NULL DEFAULT '',
  active INTEGER NOT NULL DEFAULT 0,
  exercises TEXT NOT NULL DEFAULT '[]',
  created_at_utc TEXT NOT NULL,
  updated_at_utc TEXT NOT NULL,
  deleted_at_utc TEXT
)''',
  '''
CREATE TABLE sessions (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL DEFAULT '',
  name TEXT NOT NULL DEFAULT '',
  program_id TEXT NOT NULL DEFAULT '',
  type TEXT NOT NULL DEFAULT 'full',
  date_label TEXT NOT NULL DEFAULT '',
  day_of_month INTEGER NOT NULL DEFAULT 1,
  started_at_utc TEXT NOT NULL DEFAULT '',
  duration_min INTEGER NOT NULL DEFAULT 0,
  reps INTEGER NOT NULL DEFAULT 0,
  volume REAL NOT NULL DEFAULT 0,
  sets_count INTEGER NOT NULL DEFAULT 0,
  methods TEXT NOT NULL DEFAULT '[]',
  note TEXT NOT NULL DEFAULT '',
  parent_id TEXT,
  created_at_utc TEXT NOT NULL,
  updated_at_utc TEXT NOT NULL,
  deleted_at_utc TEXT
)''',
  '''
CREATE TABLE set_logs (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL DEFAULT '',
  session_id TEXT,
  exercise_name TEXT NOT NULL DEFAULT '',
  set_no INTEGER NOT NULL DEFAULT 1,
  exercise_set_no INTEGER NOT NULL DEFAULT 1,
  weight_kg REAL NOT NULL DEFAULT 0,
  reps INTEGER NOT NULL DEFAULT 0,
  rest_s INTEGER NOT NULL DEFAULT 0,
  input_method TEXT NOT NULL DEFAULT 'manual',
  logged_at_utc TEXT NOT NULL DEFAULT '',
  created_at_utc TEXT NOT NULL,
  updated_at_utc TEXT NOT NULL,
  deleted_at_utc TEXT
)''',
  '''
CREATE TABLE settings (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL DEFAULT '',
  sensor_auto_detect INTEGER NOT NULL DEFAULT 1,
  voice_logging INTEGER NOT NULL DEFAULT 1,
  haptic_feedback INTEGER NOT NULL DEFAULT 1,
  lockscreen_widget INTEGER NOT NULL DEFAULT 1,
  bell_sound INTEGER NOT NULL DEFAULT 1,
  rest_notifications INTEGER NOT NULL DEFAULT 1,
  open_app_on_rest_end INTEGER NOT NULL DEFAULT 0,
  auto_micro_classifier INTEGER NOT NULL DEFAULT 0,
  is_dark_mode INTEGER NOT NULL DEFAULT 0,
  is_logged_in INTEGER NOT NULL DEFAULT 0,
  current_account_id TEXT,
  is_program_adjusted INTEGER NOT NULL DEFAULT 0,
  adjustment_factor REAL NOT NULL DEFAULT 0.9,
  created_at_utc TEXT NOT NULL,
  updated_at_utc TEXT NOT NULL,
  deleted_at_utc TEXT
)''',
  '''
CREATE TABLE app_state (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at_utc TEXT NOT NULL
)''',
];

/// Indexes created after the tables.
const List<String> kCreateIndexes = <String>[
  'CREATE INDEX IF NOT EXISTS idx_exercises_body_part ON exercises (body_part_label)',
  'CREATE INDEX IF NOT EXISTS idx_exercises_name ON exercises (name)',
  'CREATE INDEX IF NOT EXISTS idx_exercises_custom ON exercises (is_custom)',
  'CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions (user_id)',
  'CREATE INDEX IF NOT EXISTS idx_sessions_parent ON sessions (parent_id)',
  'CREATE INDEX IF NOT EXISTS idx_set_logs_session ON set_logs (session_id)',
  'CREATE INDEX IF NOT EXISTS idx_programs_user ON programs (user_id)',
];

/// Migration steps applied when the stored schema version is older than
/// [initialSchemaVersion].
///
/// Index `i` upgrades a database from version `i` to version `i + 1`:
///
/// * step 0 — creates every table (see [kCreateStatements]).
/// * step 1 — BA-011, renames the back exercise to "Lat pulldown".
/// * step 2 — adds the personal workout note to `sessions`.
/// * step 3 — adds `program_id` to `sessions` (program progression graphs) and
///   backfills it from the program name for sessions logged before it existed.
/// * step 4 — adds `auto_micro_classifier` to `settings` (Preferences toggle,
///   off by default for existing installs).
/// * step 5 — adds `open_app_on_rest_end` to `settings` (Preferences toggle,
///   off by default for existing installs).
///
/// A fresh install runs only [kCreateStatements], so any column added by a
/// later step must also exist in the matching `CREATE TABLE` above.
const List<List<String>> migrationSteps = <List<String>>[
  kCreateStatements,

  // Step 2 — BA-011 renames the back exercise to "Lat pulldown". Existing
  // installs already hold the old name in the seeded catalogue, in the
  // built-in program definitions and in the sets logged so far.
  <String>[
    '''
UPDATE exercises
   SET name = 'Lat pulldown',
       category = 'Back',
       description = 'Cable lat pulldown for the lats and upper back.',
       search_index = REPLACE(
         search_index, 'lateral pushdown', 'lat pulldown')
 WHERE name = 'Lateral pushdown'
''',
    '''
UPDATE programs
   SET exercises = REPLACE(exercises, 'Lateral pushdown', 'Lat pulldown')
 WHERE exercises LIKE '%Lateral pushdown%'
''',
    '''
UPDATE set_logs
   SET exercise_name = 'Lat pulldown'
 WHERE exercise_name = 'Lateral pushdown'
''',
    '''
UPDATE app_state
   SET value = REPLACE(value, 'Lateral pushdown', 'Lat pulldown')
 WHERE key = 'activeWorkout' AND value LIKE '%Lateral pushdown%'
''',
  ],

  // Step 3 — the Workout complete screen lets the user write a personal note
  // on the session. Older rows read back as "no note" thanks to the default.
  <String>[
    "ALTER TABLE sessions ADD COLUMN note TEXT NOT NULL DEFAULT ''",
  ],

  // Step 4 — sessions remember the program they came from so the Progression
  // view can chart one program. Existing rows keep the program whose name
  // matches the session name (or its "Name (…)" prefix, as in the seeded
  // micro sessions); anything else stays unattributed and simply does not
  // appear in program graphs.
  <String>[
    "ALTER TABLE sessions ADD COLUMN program_id TEXT NOT NULL DEFAULT ''",
    '''
UPDATE sessions
   SET program_id = COALESCE(
     (SELECT id FROM programs
       WHERE programs.name = sessions.name
         AND programs.deleted_at_utc IS NULL
       LIMIT 1),
     (SELECT id FROM programs
       WHERE sessions.name LIKE programs.name || ' (%'
         AND programs.deleted_at_utc IS NULL
       LIMIT 1),
     '')
 WHERE program_id = ''
   AND type != 'stitched'
   AND deleted_at_utc IS NULL
''',
  ],

  // Step 5 — Preferences toggle for the automatic micro session classifier.
  // Existing installs start with the option off, so their behaviour is
  // unchanged until the user turns it on.
  <String>[
    "ALTER TABLE settings ADD COLUMN auto_micro_classifier INTEGER NOT NULL DEFAULT 0",
  ],

  // Step 6 — Preferences toggle for opening AtomicFit when the rest timer
  // ends in the background. Existing installs start with it off.
  <String>[
    "ALTER TABLE settings ADD COLUMN open_app_on_rest_end INTEGER NOT NULL DEFAULT 0",
  ],
];

/// The schema version a freshly created database starts at.
int get initialSchemaVersion => migrationSteps.length;
