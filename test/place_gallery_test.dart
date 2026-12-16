import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:travelmate/core/constants/bundled_photos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/features/places/data/sample_places.dart';
import 'package:travelmate/features/places/domain/place.dart';
import 'package:travelmate/features/places/presentation/place_details.dart';
import 'package:travelmate/features/settings/presentation/photo_credits_screen.dart';

void main() {
  test('all bundled destinations have distinct gallery photos and use the requested index', () {
    for (final place in samplePlaces) {
      expect(place.photoCount, 2);
      expect(place.assetPhotos.toSet().length, 2);
      final second = placePhoto(place, index: 1) as Image;
      expect((second.image as AssetImage).assetName, place.assetPhotos[1]);
    }
  });
  test('uploaded photo sets take precedence over the bundled fallback', () {
    const place = Place(
      name: 'Ella',
      location: 'Sri Lanka',
      description: '',
      imageAsset: 'assets/images/ella.jpg',
      imageUrls: [
        'https://res.cloudinary.com/euivpndz/image/upload/one.jpg',
        'https://res.cloudinary.com/euivpndz/image/upload/two.jpg',
        'https://res.cloudinary.com/euivpndz/image/upload/three.jpg',
      ],
    );
    expect(place.photoCount, 3);
    const empty = Place(name: 'Empty', location: '', description: '');
    expect(empty.photoCount, 0);
    expect(placePhoto(empty), isA<Icon>());
  });
  testWidgets(
    'all five guide photos decode as portrait assets and have credits',
    (tester) async {
      await tester.runAsync(() async {
        final covers = bundledPhotoNames.keys.where(
          (path) => path.startsWith('assets/images/guide-'),
        );
        expect(covers, hasLength(5));
        for (final path in covers) {
          final encoded = await rootBundle.load(path);
          final codec = await ui.instantiateImageCodec(
            encoded.buffer.asUint8List(
              encoded.offsetInBytes,
              encoded.lengthInBytes,
            ),
          );
          final frame = await codec.getNextFrame();
          expect(frame.image.width, lessThan(frame.image.height), reason: path);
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
      });
    },
  );

  testWidgets('photo credits remain available separately in Settings', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(const MaterialApp(home: PhotoCreditsScreen()));
      // Read the bundled files in real time before settling the progress indicator.
      await Future.wait(
        bundledPhotoNames.keys.map(
          (path) =>
              rootBundle.loadString(path.replaceFirst('.jpg', '.credit.json')),
        ),
      );
      await tester.pump();
    });
    await tester.pumpAndSettle();
    expect(find.text('Photo credits'), findsOneWidget);
    expect(find.text('Dan arndt'), findsOneWidget);
    final bridgeCredit = find.text('Ella — Nine Arches Bridge');
    await tester.scrollUntilVisible(
      bridgeCredit,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(bridgeCredit, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
