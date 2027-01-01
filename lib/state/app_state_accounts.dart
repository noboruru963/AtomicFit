part of 'app_state.dart';

/// Local account and profile actions for [AppState].
extension AppStateAccounts on AppState {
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
    notifyStateChanged();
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
    notifyStateChanged();
    return null;
  }

  /// Signs the current user out.
  void logout() {
    _endRest();
    _stashCurrentUser();
    isLoggedIn = false;
    unawaited(persist());
    notifyStateChanged();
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
    notifyStateChanged();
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
    notifyStateChanged();
    showToast('Profile updated!');
  }
}
