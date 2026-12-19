import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/features/auth/data/auth_repository.dart';
import 'package:travelmate/features/profile/data/profile_repository.dart';

class _User implements User {
  String? name;
  bool keepStaleName = false;
  final events = <String>[];
  @override
  String? get displayName => name;
  @override
  Future<void> updateDisplayName(String? displayName) async {
    if (!keepStaleName) name = displayName;
    events.add('name');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected user operation');
}

class _Credential implements UserCredential {
  _Credential(this.user);
  @override
  final User user;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected credential operation');
}

class _Firebase implements FirebaseAuth {
  final user = _User();
  final calls = <List<String>>[];
  Object? resetFailure;
  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    calls.add(['register', email, password]);
    return _Credential(user);
  }

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    calls.add(['login', email, password]);
    return _Credential(user);
  }

  @override
  Future<void> sendPasswordResetEmail({
    required String email,
    ActionCodeSettings? actionCodeSettings,
  }) async {
    calls.add(['reset', email]);
    if (resetFailure != null) throw resetFailure!;
  }

  @override
  Future<void> signOut() async {
    calls.add(['logout']);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected Firebase operation');
}

class _Profiles implements ProfileRepository {
  final users = <User>[];
  String? registrationName;
  String? registrationMobileNumber;
  Object? failure;
  @override
  Future<void> ensureProfile(
    User user, {
    String? registrationName,
    String? registrationMobileNumber,
  }) async {
    if (failure != null) throw failure!;
    (user as _User).events.add('profile');
    users.add(user);
    this.registrationName = registrationName;
    this.registrationMobileNumber = registrationMobileNumber;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected profile operation');
}

void main() {
  late _Firebase firebase;
  late _Profiles profiles;
  late AuthRepository repository;
  setUp(() {
    firebase = _Firebase();
    profiles = _Profiles();
    repository = AuthRepository(firebase, profiles);
  });

  test('email registration updates the Firebase name before creating the private profile', () async {
    await repository.registerWithEmail(
      '  Traveler  ',
      ' traveler@example.com ',
      ' raw password ',
      mobileNumber: '0771234568',
    );
    expect(firebase.calls.single, [
      'register',
      'traveler@example.com',
      ' raw password ',
    ]);
    expect(firebase.user.displayName, 'Traveler');
    expect(firebase.user.events, ['name', 'profile']);
    expect(profiles.users.single, same(firebase.user));
    expect(profiles.registrationName, 'Traveler');
  });

  test('registration passes the entered name even when the credential user still has a stale name', () async {
    firebase.user.keepStaleName = true;
    await repository.registerWithEmail(
      '  Dinuka Dilshan  ',
      'traveler@example.com',
      'password',
      mobileNumber: '0771234568',
    );
    expect(firebase.user.displayName, isNull);
    expect(profiles.registrationName, 'Dinuka Dilshan');
  });

  test('registration normalizes the private profile number and never passes it to Firebase Auth', () async {
    await repository.registerWithEmail(
      'Traveler',
      'traveler@example.com',
      'password',
      mobileNumber: '077 123 4568',
    );
    expect(firebase.calls.single, [
      'register',
      'traveler@example.com',
      'password',
    ]);
    expect(profiles.registrationMobileNumber, '+94771234568');
  });

  test('invalid registration mobile is rejected before a Firebase account is created', () async {
    await expectLater(
      repository.registerWithEmail(
        'Traveler',
        'traveler@example.com',
        'password',
        mobileNumber: '123',
      ),
      throwsFormatException,
    );
    expect(firebase.calls, isEmpty);
  });

  test('email login preserves password whitespace and ensures the existing profile', () async {
    await repository.signInWithEmail(
      ' traveler@example.com ',
      ' raw password ',
    );
    expect(firebase.calls.single, [
      'login',
      'traveler@example.com',
      ' raw password ',
    ]);
    expect(profiles.users.single, same(firebase.user));
  });

  test(
    'registration rejects an empty name before creating an account',
    () async {
      await expectLater(
        repository.registerWithEmail('  ', 'traveler@example.com', 'password'),
        throwsFormatException,
      );
      expect(firebase.calls, isEmpty);
    },
  );

  for (final registration in [false, true]) {
    test(
      '${registration ? 'registration' : 'login'} signs out if private profile preparation fails',
      () async {
        profiles.failure = StateError('Profile unavailable');
        final action = registration
            ? repository.registerWithEmail(
                'Traveler',
                'traveler@example.com',
                'password',
                mobileNumber: '0771234568',
              )
            : repository.signInWithEmail('traveler@example.com', 'password');
        await expectLater(action, throwsStateError);
        expect(firebase.calls.last, ['logout']);
      },
    );
  }

  test('password recovery trims email and hides an unknown account while retaining network errors', () async {
    firebase.resetFailure = FirebaseAuthException(code: 'user-not-found');
    await repository.sendPasswordReset(' traveler@example.com ');
    expect(firebase.calls.single, ['reset', 'traveler@example.com']);
    firebase.resetFailure = FirebaseAuthException(
      code: 'network-request-failed',
    );
    await expectLater(
      repository.sendPasswordReset('traveler@example.com'),
      throwsA(isA<FirebaseAuthException>()),
    );
  });
}
