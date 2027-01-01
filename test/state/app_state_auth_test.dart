import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/data/store.dart';
import 'package:atomfit/models/app_account.dart';
import 'package:atomfit/models/app_models.dart';
import 'package:atomfit/state/app_state.dart';
import 'package:atomfit/strings.dart';

class _MemoryStore implements AtomFitStore {
  Map<String, dynamic>? data;

  @override
  Future<Map<String, dynamic>?> read() async => data;

  @override
  Future<void> write(Map<String, dynamic> document) async {
    data = document;
  }
}

Future<AppState> _freshState([_MemoryStore? store]) async {
  final AppState state = AppState(store: store ?? _MemoryStore());
  await state.load();
  return state;
}

void main() {
  test('the demo accounts are seeded with hashed passwords', () async {
    final AppState state = await _freshState();
    expect(state.accounts, hasLength(2));
    expect(state.isLoggedIn, isFalse);

    final String hash = state.accounts.first.passwordHash;
    expect(hash, isNotEmpty);
    expect(hash.contains('password123'), isFalse,
        reason: 'the password must never be stored in clear text');
    expect(state.accounts.first.passwordSalt, isNotEmpty);
  });

  test('the seeded demo account can sign in', () async {
    final AppState state = await _freshState();
    final String? error = state.login(
      identifier: 'joe@example.com',
      password: 'password123',
    );
    expect(error, isNull);
    expect(state.isLoggedIn, isTrue);
    expect(state.personalDetailsComplete, isTrue);
    expect(state.user.username, 'Joe123');
  });

  test('the username also works as the sign-in identifier', () async {
    final AppState state = await _freshState();
    expect(
      state.login(identifier: 'Joe123', password: 'password123'),
      isNull,
    );
    expect(state.isLoggedIn, isTrue);
  });

  test('a wrong password is rejected', () async {
    final AppState state = await _freshState();
    final String? error = state.login(
      identifier: 'joe@example.com',
      password: 'nope',
    );
    expect(error, 'Incorrect email or password');
    expect(state.isLoggedIn, isFalse);
  });

  test('registering creates an account that needs personal details', () async {
    final _MemoryStore store = _MemoryStore();
    final AppState state = await _freshState(store);
    final String? error = state.registerAccount(
      email: 'new@example.com',
      password: 'secret123',
    );
    expect(error, isNull);
    expect(state.isLoggedIn, isTrue);
    expect(state.personalDetailsComplete, isFalse);
    expect(
        state.accounts.any(
          (AppAccount account) => account.email == 'new@example.com',
        ),
        isTrue);
    await state.persist();

    // The account can sign out, restart and sign in again with its password.
    final AppState second = await _freshState(store);
    expect(second.isLoggedIn, isTrue);
    second.logout();
    expect(
      second.login(identifier: 'new@example.com', password: 'secret123'),
      isNull,
    );
  });

  test('registering the same e-mail twice is rejected', () async {
    final AppState state = await _freshState();
    state.registerAccount(email: 'new@example.com', password: 'secret123');
    final String? error = state.registerAccount(
      email: 'new@example.com',
      password: 'other123',
    );
    expect(error, AfStrings.registerEmailTaken);
  });

  test('an invalid e-mail or weak password is rejected', () async {
    final AppState state = await _freshState();
    expect(
      state.registerAccount(email: 'not-an-email', password: 'secret123'),
      AfStrings.registerInvalidEmail,
    );
    expect(
      state.registerAccount(email: 'a@b.com', password: ''),
      AfStrings.registerPasswordRequired,
    );
    expect(
      state.registerAccount(email: 'a@b.com', password: 'abc123'),
      AfStrings.registerPasswordRule,
    );
    expect(
      state.registerAccount(email: 'a@b.com', password: 'abcdefgh'),
      AfStrings.registerPasswordRule,
    );
    expect(
      state.registerAccount(email: 'a@b.com', password: '12345678'),
      AfStrings.registerPasswordRule,
    );
  });

  test('an unknown sign-in never auto-registers an account', () async {
    final AppState state = await _freshState();
    final int accountCount = state.accounts.length;
    final List<WorkoutSession> historyBefore =
        List<WorkoutSession>.from(state.history);

    final String? error = state.login(
      identifier: 'ghost@example.com',
      password: 'secret123',
    );

    expect(error, AfStrings.loginAccountNotFound);
    expect(state.isLoggedIn, isFalse);
    expect(state.accounts, hasLength(accountCount));
    expect(state.accounts.any((AppAccount a) => a.email == 'ghost@example.com'),
        isFalse);
    expect(state.history, hasLength(historyBefore.length));
  });

  test('registering keeps the previous account history intact', () async {
    final _MemoryStore store = _MemoryStore();
    final AppState state = await _freshState(store);
    final List<String> alexHistoryIds =
        state.history.map((WorkoutSession s) => s.id).toList();
    expect(alexHistoryIds, hasLength(4));

    state.registerAccount(email: 'new@example.com', password: 'secret123');
    expect(state.history, isEmpty, reason: 'a new account starts empty');
    expect(state.programs, hasLength(7));
    expect(
      state.programs.every((Program p) => p.userId == state.user.id),
      isTrue,
    );
    await state.persist();

    final AppState restart = await _freshState(store);
    expect(restart.user.email, 'new@example.com');
    expect(restart.history, isEmpty);

    restart.logout();
    expect(
      restart.login(identifier: 'alex@example.com', password: 'password123'),
      isNull,
    );
    expect(
      restart.history.map((WorkoutSession s) => s.id).toList(),
      alexHistoryIds,
    );

    restart.logout();
    expect(
      restart.login(identifier: 'new@example.com', password: 'secret123'),
      isNull,
    );
    expect(restart.history, isEmpty);
    expect(restart.programs, hasLength(7));
  });

  test('an empty history is not replaced by demo history on restore', () async {
    final _MemoryStore store = _MemoryStore();
    final AppState first = await _freshState(store);
    first.registerAccount(email: 'empty@example.com', password: 'secret123');
    expect(first.history, isEmpty);
    await first.persist();

    final AppState second = await _freshState(store);
    expect(second.user.email, 'empty@example.com');
    expect(second.history, isEmpty);
    expect(second.programs.every((Program p) => p.userId == second.user.id),
        isTrue);
  });

  test('saving the personal details completes the account', () async {
    final AppState state = await _freshState();
    state.registerAccount(email: 'new@example.com', password: 'secret123');

    final invalid = state.savePersonalDetails(
      username: '',
      dobDay: '14',
      dobMonth: 'May',
      dobYear: '1998',
      gender: 'Male',
      weightRaw: '74',
      heightRaw: '178',
    );
    expect(invalid.isValid, isFalse);
    expect(state.personalDetailsComplete, isFalse);

    final valid = state.savePersonalDetails(
      username: 'Newbie',
      dobDay: '14',
      dobMonth: 'May',
      dobYear: '1998',
      gender: 'Male',
      weightRaw: '74',
      heightRaw: '178',
    );
    expect(valid.isValid, isTrue);
    expect(state.personalDetailsComplete, isTrue);
    expect(state.user.username, 'Newbie');
    expect(state.user.dobDay, '14');
    expect(state.user.weightKg, '74');
  });

  test('signing out clears the session', () async {
    final AppState state = await _freshState();
    state.login(identifier: 'joe@example.com', password: 'password123');
    state.logout();
    expect(state.isLoggedIn, isFalse);
  });

  test('the session survives a restart', () async {
    final _MemoryStore store = _MemoryStore();
    final AppState first = await _freshState(store);
    first.login(identifier: 'joe@example.com', password: 'password123');
    await first.persist();

    final AppState second = await _freshState(store);
    expect(second.isLoggedIn, isTrue);
    expect(second.user.username, 'Joe123');
  });
}
