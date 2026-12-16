import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/services/firebase_bootstrap.dart';
import 'core/services/backend_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'DM Sans',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    yield LicenseEntryWithLineBreaks([
      'Instrument Serif',
    ], await rootBundle.loadString('assets/fonts/InstrumentSerif-OFL.txt'));
    yield LicenseEntryWithLineBreaks([
      'Altered Icons — Chubby line',
    ], await rootBundle.loadString('assets/icons/altered/LICENSE.md'));
  });
  var ready = false;
  String? error;
  try {
    await initializeBackend();
    ready = true;
  } catch (_) {
    error = 'Firebase is not connected. Follow docs/FIREBASE_SETUP.md to connect your project.';
  }
  runApp(
    ProviderScope(
      overrides: [
        backendReadyProvider.overrideWithValue(ready),
        backendErrorProvider.overrideWithValue(error),
      ],
      child: const TravelMateApp(),
    ),
  );
}
