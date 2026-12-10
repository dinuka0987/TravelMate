import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/core/services/avatar_uploads.dart';
import 'package:travelmate/features/profile/data/profile_repository.dart';
import 'package:travelmate/features/profile/domain/user_profile.dart';
import 'package:travelmate/features/profile/presentation/edit_profile_screen.dart';

class RecordingProfile implements ProfileRepository {
  String? uid, name, mobile;
  bool fail = false;
  Uint8List? photo;
  @override
  Future<void> update(
    String uid,
    String name,
    String mobile, {
    Uint8List? avatar,
  }) async {
    this.uid = uid;
    this.name = name;
    this.mobile = mobile;
    photo = avatar;
    if (fail) throw const FormatException('Could not save your profile.');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected profile operation');
}

void main() {
  Future<void> launch(
    WidgetTester tester,
    RecordingProfile repository, {
    bool photosReady = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWithValue('traveler'),
          serverFeaturesReadyProvider.overrideWithValue(false),
          avatarUploadsReadyProvider.overrideWithValue(photosReady),
          profileRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const EditProfileScreen(
                      profile: UserProfile(
                        name: 'Dinuka Dilshan',
                        email: 'dinuka@example.com',
                      ),
                    ),
                  ),
                ),
                child: const Text('Open editor'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'edit profile matches the profile layout and saves name and mobile',
    (tester) async {
      final repository = RecordingProfile();
      await launch(tester, repository);
      final name = find.byKey(const Key('edit_profile_name'));
      expect(tester.widget<TextField>(name).textAlign, TextAlign.center);
      expect(tester.widget<TextField>(name).controller!.text, 'Dinuka Dilshan');
      expect(tester.getSize(find.byType(ClipOval)).width, 100);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('dinuka@example.com'), findsOneWidget);
      final emailLabel = find.text('Email');
      final mobileLabel = find.text('Mobile number');
      final mobileField = find.byKey(const Key('edit_profile_mobile'));
      expect(
        tester.getTopLeft(emailLabel).dx,
        tester.getTopLeft(mobileLabel).dx,
      );
      expect(
        tester.widget<Text>(emailLabel).style,
        tester.widget<Text>(mobileLabel).style,
      );
      expect(
        tester.getTopLeft(find.text('dinuka@example.com')).dx,
        tester.getTopLeft(mobileField).dx,
      );
      expect(
        tester.widget<Text>(find.text('dinuka@example.com')).style,
        tester.widget<TextField>(mobileField).style,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('edit_profile_photo')))
            .onPressed,
        isNull,
      );
      await tester.enterText(name, 'Dinuka Traveler');
      await tester.enterText(
        find.byKey(const Key('edit_profile_mobile')),
        '+94771234567',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.ensureVisible(find.text('Save profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save profile'));
      await tester.pumpAndSettle();
      expect(repository.uid, 'traveler');
      expect(repository.name, 'Dinuka Traveler');
      expect(repository.mobile, '+94771234567');
      expect(find.text('Open editor'), findsOneWidget);
    },
  );

  testWidgets(
    'Cloudinary-ready camera picks and saves a photo while Firebase Storage is disabled',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync(
        'travelmate_avatar_test',
      );
      final file = File('${directory.path}/avatar.png');
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jhV8AAAAASUVORK5CYII=',
      );
      file.writeAsBytesSync(bytes);
      const channel = MethodChannel('plugins.flutter.io/image_picker');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => file.path,
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        );
        file.deleteSync();
        directory.deleteSync();
      });
      final repository = RecordingProfile();
      await launch(tester, repository, photosReady: true);
      final camera = find.byKey(const Key('edit_profile_photo'));
      expect(tester.widget<IconButton>(camera).onPressed, isNotNull);
      final pick =
          tester.widget<IconButton>(camera).onPressed!
              as Future<void> Function();
      await tester.runAsync(pick);
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.ensureVisible(find.text('Save profile'));
      await tester.tap(find.text('Save profile'));
      await tester.pumpAndSettle();
      expect(repository.photo, bytes);
    },
  );

  testWidgets('failed profile saves retain editable values with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repository = RecordingProfile()..fail = true;
    await launch(tester, repository);
    final name = find.byKey(const Key('edit_profile_name'));
    final mobile = find.byKey(const Key('edit_profile_mobile'));
    await tester.enterText(name, 'Dinuka Traveler');
    await tester.enterText(mobile, '+94771234567');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.scrollUntilVisible(
      find.text('Save profile'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save your profile.'), findsOneWidget);
    expect(tester.widget<TextField>(name).controller!.text, 'Dinuka Traveler');
    expect(tester.widget<TextField>(mobile).controller!.text, '+94771234567');
    expect(tester.takeException(), isNull);
  });
}
