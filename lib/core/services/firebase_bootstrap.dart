import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Android/iOS use the configuration installed by FlutterFire. Dart defines
/// additionally support web and avoid committing local Firebase configuration.
Future<void> initializeBackend() async {
  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  if (apiKey.isNotEmpty && projectId.isNotEmpty) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: apiKey,
        projectId: projectId,
        appId: String.fromEnvironment('FIREBASE_APP_ID'),
        messagingSenderId: String.fromEnvironment(
          'FIREBASE_MESSAGING_SENDER_ID',
        ),
        storageBucket: String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
        authDomain: String.fromEnvironment('FIREBASE_AUTH_DOMAIN'),
        iosBundleId: String.fromEnvironment('FIREBASE_IOS_BUNDLE_ID'),
      ),
    );
  } else if (!kIsWeb) {
    await Firebase.initializeApp();
  } else {
    throw StateError('Firebase web configuration has not been supplied.');
  }
}
