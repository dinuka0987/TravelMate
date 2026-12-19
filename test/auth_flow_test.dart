import 'package:travelmate/features/auth/presentation/authentication_gate.dart';

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/app.dart';
import 'package:travelmate/core/router/app_router.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/features/auth/data/auth_repository.dart';
import 'package:travelmate/features/onboarding/data/guide_preferences.dart';
import 'package:travelmate/features/profile/data/profile_repository.dart';
import 'package:travelmate/features/profile/domain/user_profile.dart';

import 'support/preview_user.dart';

class _GuideMemory implements GuidePreferences {
  bool completed = true;
  @override
  Future<bool> isCompleted() async => completed;
  @override
  Future<void> complete() async => completed = true;
}

class _CompletingUser extends PreviewUser {
  @override
  String? get phoneNumber => null;
}

class _MobileProfiles implements ProfileRepository {
  final profiles = StreamController<UserProfile?>();
  @override
  Future<void> ensureProfile(
    User user, {
    String? registrationName,
    String? registrationMobileNumber,
  }) async {
    profiles.add(
      UserProfile(
        name: 'New traveler',
        email: 'preview@example.test',
        mobileNumber: registrationMobileNumber!,
        photoPath: '',
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Accounts implements AuthRepository {
  final sessions = StreamController<User?>.broadcast();
  User? user;
  Object? failure;
  Completer<void>? profileReady;
  final calls = <List<String>>[];

  Stream<User?> watch() async* {
    yield user;
    yield* sessions.stream;
  }

  Future<void> _signIn(List<String> details) async {
    calls.add(details);
    if (failure != null) throw failure!;
    user = PreviewUser();
    sessions.add(user);
    // Firebase can emit a user before profile creation has completed.
    if (profileReady != null) await profileReady!.future;
  }

  @override
  Future<void> signIn({bool reauthenticate = false}) => _signIn(['google']);
  @override
  Future<void> signInWithEmail(String email, String password) =>
      _signIn(['login', email, password]);
  @override
  Future<void> registerWithEmail(
    String name,
    String email,
    String password, {
    String? mobileNumber,
  }) => _signIn(['register', name, email, password, ?mobileNumber]);
  @override
  Future<void> sendPasswordReset(String email) async {
    calls.add(['reset', email]);
    if (failure != null) throw failure!;
  }

  @override
  Future<void> signOut() async {
    user = null;
    sessions.add(null);
  }
}

void main() {
  late _Accounts accounts;
  late _GuideMemory guide;

  setUp(() {
    accounts = _Accounts();
    guide = _GuideMemory();
    appRouter.go('/');
  });
  tearDown(() => accounts.sessions.close());

  Future<void> launch(WidgetTester tester, {bool ready = true}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendReadyProvider.overrideWithValue(ready),
          mobileProfileCompleteProvider.overrideWithValue(
            const AsyncData(true),
          ),
          authStateProvider.overrideWith((ref) => accounts.watch()),
          authRepositoryProvider.overrideWithValue(accounts),
          // Destination widgets use their offline sample data in these UI tests.
          currentUidProvider.overrideWithValue(null),
          backendFeaturesProvider.overrideWith((ref) => Stream.value({})),
        ],
        child: TravelMateApp(guidePreferences: guide),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'an existing or Google account must complete its mobile profile once',
    (tester) async {
      final profiles = _MobileProfiles();
      addTearDown(profiles.profiles.close);
      profiles.profiles.add(null);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendReadyProvider.overrideWithValue(true),
            authStateProvider.overrideWith(
              (ref) => Stream.value(_CompletingUser()),
            ),
            authRepositoryProvider.overrideWithValue(accounts),
            profileRepositoryProvider.overrideWithValue(profiles),
            profileProvider.overrideWith((ref) => profiles.profiles.stream),
          ],
          child: MaterialApp(
            home: AuthenticationGate(
              onAuthenticated: () {},
              child: const Text('Trip workspace'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Trip workspace'), findsNothing);
      expect(find.text('Complete your profile'), findsOneWidget);
      await tester.tap(find.text('Save and continue'));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a valid mobile number with country code.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('profile_required_mobile')),
        '077 123 4568',
      );
      await tester.tap(find.text('Save and continue'));
      await tester.pumpAndSettle();
      expect(find.text('Trip workspace'), findsOneWidget);
    },
  );

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> fillCredentials(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const Key('auth_email')),
      'traveler@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('auth_password')),
      'correct-password',
    );
  }

  testWidgets('five-page guide opens login and registration before Home', (
    tester,
  ) async {
    guide.completed = false;
    await launch(tester);
    expect(find.text('Explore the World'), findsOneWidget);
    const covers = ['sigiriya', 'galle', 'train', 'together', 'falls'];
    for (var page = 0; page < covers.length; page++) {
      if (page > 0) await tap(tester, 'Next');
      final cover = find.byKey(
        ValueKey('assets/images/guide-${covers[page]}.jpg'),
      );
      expect(cover, findsOneWidget);
      expect(tester.widget<Image>(cover).fit, BoxFit.cover);
      expect(
        tester.getSize(cover),
        tester.view.physicalSize / tester.view.devicePixelRatio,
      );
    }
    await tap(tester, 'Get Started');
    expect(guide.completed, isTrue);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Recommended Places'), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    await tap(tester, 'New to TravelMate? Register');
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.byTooltip('Continue with Google'), findsOneWidget);
  });

  testWidgets(
    'login uses the top of a tall phone rather than leaving a blank band',
    (tester) async {
      tester.view.physicalSize = const Size(390, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await launch(tester);
      final hero = tester.getRect(find.byKey(const ValueKey('auth_masthead')));
      expect(hero.top, lessThan(45));
      expect(hero.height, greaterThan(220));
      expect(find.text('Log in').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'registration has its own daytime banner and the Google button is icon only',
    (tester) async {
      await launch(tester);
      final photo = find.descendant(
        of: find.byKey(const ValueKey('auth_masthead')),
        matching: find.image(
          const AssetImage('assets/images/auth-mirissa-sunset.jpg'),
        ),
      );
      expect(photo, findsOneWidget);
      final google = find.byTooltip('Continue with Google');
      expect(google, findsOneWidget);
      expect(find.text('Continue with Google'), findsNothing);
      expect(
        find.descendant(
          of: google,
          matching: find.image(
            const AssetImage('assets/images/google-sign-in-icon.png'),
          ),
        ),
        findsOneWidget,
      );
      await tap(tester, 'New to TravelMate? Register');
      expect(photo, findsNothing);
      expect(
        find.image(const AssetImage('assets/images/auth-mirissa-coast.jpg')),
        findsOneWidget,
      );
      expect(google, findsOneWidget);
      await tap(tester, 'Already have an account? Log in');
      await tap(tester, 'Forgot password?');
      expect(photo, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mobile number is required, validated, and only collected during registration',
    (tester) async {
      const numberKey = Key('auth_mobile_number');
      await launch(tester);
      expect(find.byKey(numberKey), findsNothing);
      await tap(tester, 'New to TravelMate? Register');
      await tester.enterText(find.byKey(const Key('auth_name')), 'Traveler');
      await fillCredentials(tester);
      await tester.enterText(
        find.byKey(const Key('auth_confirm_password')),
        'correct-password',
      );
      await tap(tester, 'Create account');
      expect(find.text('Enter your mobile number.'), findsOneWidget);
      expect(accounts.calls, isEmpty);
      await tester.enterText(find.byKey(numberKey), '123');
      await tap(tester, 'Create account');
      expect(
        find.text('Enter a valid mobile number with country code.'),
        findsOneWidget,
      );
      expect(accounts.calls, isEmpty);
      await tester.enterText(find.byKey(numberKey), '077 123 4568');
      await tap(tester, 'Create account');
      expect(accounts.calls.single, [
        'register',
        'Traveler',
        'traveler@example.com',
        'correct-password',
        '+94771234568',
      ]);
    },
  );

  testWidgets(
    'registration validates fields and waits for profile before opening Home',
    (tester) async {
      await launch(tester);
      await tap(tester, 'New to TravelMate? Register');
      await tap(tester, 'Create account');
      expect(find.text('Enter your name (1–80 characters).'), findsOneWidget);
      expect(accounts.calls, isEmpty);
      await tester.enterText(find.byKey(const Key('auth_name')), 'Traveler');
      await fillCredentials(tester);
      await tester.enterText(
        find.byKey(const Key('auth_confirm_password')),
        'different-password',
      );
      await tap(tester, 'Create account');
      expect(find.text('Passwords do not match.'), findsOneWidget);
      expect(accounts.calls, isEmpty);
      await tester.enterText(
        find.byKey(const Key('auth_confirm_password')),
        'correct-password',
      );
      await tester.enterText(
        find.byKey(const Key('auth_mobile_number')),
        '0771234568',
      );
      accounts.profileReady = Completer<void>();
      await tap(tester, 'Create account');
      expect(accounts.calls.single, [
        'register',
        'Traveler',
        'traveler@example.com',
        'correct-password',
        '+94771234568',
      ]);
      expect(find.text('Please wait…'), findsOneWidget);
      expect(find.text('Recommended Places'), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      accounts.profileReady!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Recommended Places'), findsOneWidget);
      await accounts.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Log in'), findsOneWidget);
      expect(find.text('Recommended Places'), findsNothing);
    },
  );

  testWidgets(
    'email login errors allow retry and successful login returns Home',
    (tester) async {
      appRouter.go('/saved');
      await launch(tester);
      await fillCredentials(tester);
      accounts.failure = FirebaseAuthException(code: 'invalid-credential');
      await tap(tester, 'Log in');
      expect(
        find.text(
          'The email or password is incorrect. Try again or reset your password.',
        ),
        findsOneWidget,
      );
      expect(find.text('Recommended Places'), findsNothing);
      accounts.failure = null;
      await tap(tester, 'Log in');
      expect(find.text('Recommended Places'), findsOneWidget);
      expect(appRouter.routeInformationProvider.value.uri.path, '/');
    },
  );

  for (final registration in [false, true]) {
    testWidgets(
      'Google authentication works from ${registration ? 'registration' : 'login'}',
      (tester) async {
        await launch(tester);
        if (registration) await tap(tester, 'New to TravelMate? Register');
        final google = find.byTooltip('Continue with Google');
        await tester.ensureVisible(google);
        await tester.tap(google);
        await tester.pumpAndSettle();
        expect(accounts.calls.single, ['google']);
        expect(find.text('Recommended Places'), findsOneWidget);
      },
    );
  }

  testWidgets('password recovery stays signed out and gives a confirmation', (
    tester,
  ) async {
    await launch(tester);
    await tap(tester, 'Forgot password?');
    await tester.enterText(
      find.byKey(const Key('auth_email')),
      'traveler@example.com',
    );
    await tap(tester, 'Send reset link');
    expect(accounts.calls.single, ['reset', 'traveler@example.com']);
    expect(
      find.textContaining('If an account uses this email'),
      findsOneWidget,
    );
    expect(find.text('Recommended Places'), findsNothing);
    await tap(tester, 'Already have an account? Log in');
    expect(find.text('Log in'), findsOneWidget);
  });

  testWidgets(
    'restored sessions open Home and signed-out relaunch skips the guide',
    (tester) async {
      accounts.user = PreviewUser();
      await launch(tester);
      expect(find.text('Recommended Places'), findsOneWidget);
      await accounts.signOut();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await launch(tester);
      expect(find.text('Log in'), findsOneWidget);
      expect(find.text('Explore the World'), findsNothing);
    },
  );

  testWidgets('unavailable backend cannot bypass authentication', (
    tester,
  ) async {
    await launch(tester, ready: false);
    expect(
      find.textContaining('Sign-in is temporarily unavailable'),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets(
    'login and registration fit small screens with large text and keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await launch(tester);
      expect(tester.takeException(), isNull);
      await tap(tester, 'New to TravelMate? Register');
      await tap(tester, 'Create account');
      expect(tester.takeException(), isNull);
      expect(find.text('Enter a valid email address.'), findsOneWidget);
    },
  );
}
