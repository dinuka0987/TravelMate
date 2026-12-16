import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/features/profile/data/profile_repository.dart';

class _Account implements User {
  _Account(this.displayName);
  @override
  final String? displayName;
  @override
  String get uid => 'name-test-user';
  @override
  String get email => 'traveler@example.com';
  @override
  String? get photoURL => null;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected user operation');
}

// Test-only Firestore doubles let the real repository run its transaction.
// ignore: subtype_of_sealed_class
class _Document implements DocumentReference<Map<String, dynamic>> {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected document operation');
}

// ignore: subtype_of_sealed_class
class _Collection implements CollectionReference<Map<String, dynamic>> {
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) => _Document();
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected collection operation');
}

// ignore: subtype_of_sealed_class
class _Snapshot<T extends Object?> implements DocumentSnapshot<T> {
  _Snapshot(this.value);
  final T? value;
  @override
  bool get exists => value != null;
  @override
  T? data() => value;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected snapshot operation');
}

class _Writes implements Transaction {
  Map<String, dynamic>? existing;
  Map<Object, Object?>? fields;
  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> documentReference,
  ) async => _Snapshot<T>(existing as T?);
  @override
  Transaction update(
    DocumentReference documentReference,
    Map<Object, Object?> data,
  ) {
    fields = data;
    return this;
  }

  @override
  Transaction set<T>(
    DocumentReference<T> documentReference,
    T data, [
    SetOptions? options,
  ]) {
    fields = data as Map<String, dynamic>;
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected transaction operation');
}

class _Database implements FirebaseFirestore {
  final writes = _Writes();
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection();
  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) => transactionHandler(writes);
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected database operation');
}

void main() {
  late _Database database;
  late ProfileRepository repository;
  setUp(() {
    database = _Database();
    repository = ProfileRepository(
      database,
      () => throw StateError('No Storage needed'),
    );
  });

  test('new profile uses the registration field even if the credential user has no name yet', () async {
    await repository.ensureProfile(
      _Account(null),
      registrationName: '  Dinuka Dilshan  ',
    );
    expect(database.writes.fields!['displayName'], 'Dinuka Dilshan');
  });

  test('registration corrects a placeholder profile that was created before the name was available', () async {
    database.writes.existing = {'displayName': 'Traveler'};
    await repository.ensureProfile(
      _Account(null),
      registrationName: 'Dinuka Dilshan',
    );
    expect(database.writes.fields!['displayName'], 'Dinuka Dilshan');
  });

  test('registration saves an unverified private mobile number without overwriting an existing number', () async {
    await repository.ensureProfile(
      _Account(null),
      registrationName: 'Traveler',
      registrationMobileNumber: '077 123 4568',
    );
    expect(database.writes.fields!['mobileNumber'], '+94771234568');
    expect(database.writes.fields!.containsKey('phoneVerified'), isFalse);

    database.writes.existing = {
      'displayName': 'Traveler',
      'mobileNumber': '+94771234569',
    };
    await repository.ensureProfile(
      _Account(null),
      registrationName: 'Traveler',
      registrationMobileNumber: '+94771234568',
    );
    expect(database.writes.fields!.containsKey('mobileNumber'), isFalse);
  });

  for (final missingName in [null, '', '  ', 'Traveler']) {
    test(
      'sign-in repairs placeholder name "$missingName" from the saved account name',
      () async {
        database.writes.existing = {'displayName': missingName};
        await repository.ensureProfile(_Account('Dinuka Dilshan'));
        expect(database.writes.fields!['displayName'], 'Dinuka Dilshan');
      },
    );
  }

  test(
    'sign-in preserves an edited profile name and other private fields',
    () async {
      database.writes.existing = {
        'displayName': 'My chosen name',
        'mobileNumber': '+94771234567',
      };
      await repository.ensureProfile(_Account('Account name'));
      expect(database.writes.fields!.containsKey('displayName'), isFalse);
      expect(database.writes.fields!.containsKey('mobileNumber'), isFalse);
    },
  );
}
