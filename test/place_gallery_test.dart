import 'package:flutter/material.dart';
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
  testWidgets('photo credits remain available separately in Settings', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PhotoCreditsScreen()));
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
