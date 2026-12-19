import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/core/constants/bundled_photos.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/features/places/data/places_repository.dart';
import 'package:travelmate/features/places/data/sri_lanka_places.dart';
import 'package:travelmate/features/places/domain/place.dart';
import 'package:travelmate/features/places/presentation/place_details.dart';

void main() {
  test(
    'guest catalogue supports Home and map lookup with no backend',
    () async {
      final container = ProviderContainer(
        overrides: [backendReadyProvider.overrideWithValue(false)],
      );
      addTearDown(container.dispose);
      final home = container.listen(placesProvider, (_, _) {});
      addTearDown(home.close);
      final places = await container.read(placesProvider.future);
      final searchable = container.listen(searchablePlacesProvider, (_, _) {});
      addTearDown(searchable.close);
      expect(await container.read(searchablePlacesProvider.future), places);
      expect(
        places.map((place) => place.name),
        containsAll(['Ella', 'Galle Fort', 'Jaffna Fort', 'Diyaluma Falls']),
      );
      expect(sriLankaPlacesById, hasLength(sriLankaPlaces.length));
      expect(
        sriLankaPlaces.map(
          (place) => place.directionsUri.queryParameters['destination'],
        ),
        everyElement(matches(r'^[679]\.\d+,8[01]\.\d+$')),
      );
    },
  );

  test('curated IDs are reserved without removing unrelated cloud places', () {
    const community = Place(
      id: 'custom',
      name: 'New place',
      location: 'Sri Lanka',
      description: '',
    );
    final combined = withSriLankaPlaces([sriLankaPlaces.first, community]);
    expect(combined, [...sriLankaPlaces, community]);
  });

  testWidgets('every new place has two named, decodable, credited photos', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final place in sriLankaPlaces) {
        expect(place.assetPhotos.toSet(), hasLength(2));
        for (final path in place.assetPhotos) {
          expect(bundledPhotoNames[path], isNotEmpty, reason: path);
          final data = await rootBundle.load(path);
          final codec = await ui.instantiateImageCodec(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
          final frame = await codec.getNextFrame();
          expect(frame.image.width, greaterThan(500));
          frame.image.dispose();
          codec.dispose();
          final credit = jsonDecode(
            await rootBundle.loadString(
              path.replaceFirst('.jpg', '.credit.json'),
            ),
          ) as Map<String, dynamic>;
          expect(credit['artist'], isNotEmpty);
          expect(
            Uri.parse(credit['source'] as String).host,
            'commons.wikimedia.org',
          );
          expect(
            credit['licenseUrl'],
            startsWith('https://creativecommons.org/'),
          );
        }
      }
    });
  });

  testWidgets('the real destination gallery has working photo buttons', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [backendReadyProvider.overrideWithValue(false)],
        child: MaterialApp(
          theme: ThemeData(splashFactory: InkRipple.splashFactory),
          home: Scaffold(body: PlaceDetails(place: sriLankaPlaces.first)),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('1/2'), findsOneWidget);
    await tester.tap(find.byTooltip('Next photo'));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image && widget.semanticLabel == 'Galle Fort lighthouse',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Previous photo'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
  });
}
