import 'package:travelmate/features/auth/presentation/authentication_gate.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:travelmate/app.dart';
import 'package:travelmate/core/router/app_router.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/core/services/external_links.dart';
import 'package:travelmate/features/places/data/places_repository.dart';
import 'package:travelmate/features/places/domain/place.dart';
import 'package:travelmate/features/places/presentation/place_details.dart';
import 'package:travelmate/features/profile/data/profile_repository.dart';
import 'package:travelmate/features/profile/domain/user_profile.dart';
import 'package:travelmate/features/saved/data/travel_repository.dart';
import 'package:travelmate/features/map_routes/presentation/map_screen.dart';
import 'package:travelmate/features/map_routes/presentation/google_travel_map.dart';
import 'package:travelmate/features/plans/data/trip_services.dart';

import 'backend_ui_test.dart' show CompletedGuide, TestUser;

class RecordingLinks implements ExternalLinks {
  final opened = <Uri>[];
  bool success = true;
  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return success;
  }
}

const hotel = Place(
  id: 'hotel',
  name: 'Coast Hotel',
  location: 'Matara',
  description: 'Hotel details',
  category: 'Hotel',
  latitude: 5.95,
  longitude: 80.45,
  websiteUrl: 'https://hotel.example.com/',
  bookingUrl: 'https://hotel.example.com/reservations',
);
const mountain = Place(
  id: 'mountain',
  name: 'Mountain Walk',
  location: 'Ella',
  description: 'Mountain details',
  category: 'Mountain',
);
const river = Place(
  id: 'river',
  name: 'River Retreat',
  location: 'Kandy',
  description: 'River details',
  category: 'River',
);

void main() {
  setUp(() => appRouter.go('/'));
  testWidgets(
    'directions for a place without coordinates opens Map search for that place',
    (tester) async {
      final service = TripServices(
        MockClient((request) async {
          expect(jsonDecode(request.body), {'query': 'River Retreat, Kandy'});
          return http.Response(
            jsonEncode({
              'locations': [
                {
                  'name': 'River Retreat',
                  'address': 'Kandy',
                  'latitude': 7.29,
                  'longitude': 80.64,
                },
              ],
            }),
            200,
          );
        }),
        Uri.parse('https://backend.example.com'),
        () async => 'test-token',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            searchablePlacesProvider.overrideWith((ref) async => [river]),
            mapTilesEnabledProvider.overrideWithValue(false),
            googleMapsEnabledProvider.overrideWithValue(false),
            tripServicesProvider.overrideWithValue(service),
          ],
          child: const MaterialApp(
            home: Scaffold(body: MapScreen(initialPlace: river)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SearchBar>(find.byKey(const Key('map_search')))
            .controller!
            .text,
        'River Retreat, Kandy',
      );
      expect(
        tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
        isEmpty,
      );
      await tester.tap(find.widgetWithText(ListTile, 'River Retreat'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<MarkerLayer>(find.byType(MarkerLayer))
            .markers
            .single
            .point
            .latitude,
        7.29,
      );
      expect(find.byTooltip('Destination actions'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Get directions closes place details and opens the TravelMate Map with its destination pin',
    (tester) async {
      final links = RecordingLinks();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendReadyProvider.overrideWithValue(true),
            mobileProfileCompleteProvider.overrideWithValue(
              const AsyncData(true),
            ),
            authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
            profileProvider.overrideWith(
              (ref) => Stream.value(
                const UserProfile(name: 'Traveler', email: 'test@example.com'),
              ),
            ),
            placesProvider.overrideWith((ref) => Stream.value([hotel])),
            searchablePlacesProvider.overrideWith((ref) async => [hotel]),
            savedPlacesProvider.overrideWith((ref) async => []),
            savedIdsProvider.overrideWith((ref) => Stream.value({})),
            visitedIdsProvider.overrideWith((ref) => Stream.value({})),
            mapTilesEnabledProvider.overrideWithValue(false),
            googleMapsEnabledProvider.overrideWithValue(false),
            externalLinksProvider.overrideWithValue(links),
          ],
          child: TravelMateApp(guidePreferences: CompletedGuide()),
        ),
      );
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.text('Coast Hotel')),
        alignment: .5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coast Hotel'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Get directions'));
      await tester.tap(find.text('Get directions'));
      await tester.pumpAndSettle();
      expect(appRouter.routeInformationProvider.value.uri.path, '/map');
      expect(
        appRouter.routeInformationProvider.value.uri.queryParameters['place'],
        'hotel',
      );
      expect(find.byType(PlaceDetails), findsNothing);
      expect(find.byType(MapScreen), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      expect(find.byTooltip('Destination actions'), findsOneWidget);
      final pin = tester
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers
          .single;
      expect(pin.point.latitude, hotel.latitude);
      expect(pin.point.longitude, hotel.longitude);
      expect(links.opened, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a Map place link restores its destination without navigation extras',
    (tester) async {
      appRouter.go('/map?place=hotel');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendReadyProvider.overrideWithValue(true),
            mobileProfileCompleteProvider.overrideWithValue(
              const AsyncData(true),
            ),
            authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
            profileProvider.overrideWith((ref) => Stream.value(null)),
            searchablePlacesProvider.overrideWith((ref) async => [hotel]),
            mapTilesEnabledProvider.overrideWithValue(false),
            googleMapsEnabledProvider.overrideWithValue(false),
          ],
          child: TravelMateApp(guidePreferences: CompletedGuide()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Destination actions'), findsOneWidget);
      expect(
        tester
            .widget<MarkerLayer>(find.byType(MarkerLayer))
            .markers
            .single
            .point
            .latitude,
        hotel.latitude,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Home search below email finds the complete catalogue, opens details and clears',
    (tester) async {
      var catalogueLoads = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendReadyProvider.overrideWithValue(true),
            mobileProfileCompleteProvider.overrideWithValue(
              const AsyncData(true),
            ),
            authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
            profileProvider.overrideWith(
              (ref) => Stream.value(
                const UserProfile(name: 'Dinuka', email: 'private@example.com'),
              ),
            ),
            placesProvider.overrideWith(
              (ref) => Stream.value([hotel, mountain]),
            ),
            searchablePlacesProvider.overrideWith((ref) async {
              catalogueLoads++;
              return [
                for (var i = 0; i < 100; i++)
                  Place(
                    id: 'sample$i',
                    name: 'Sample $i',
                    location: 'Colombo',
                    description: 'Sample place',
                  ),
                hotel,
                mountain,
                river,
              ];
            }),
            savedPlacesProvider.overrideWith((ref) async => []),
            savedIdsProvider.overrideWith((ref) => Stream.value({})),
            visitedIdsProvider.overrideWith((ref) => Stream.value({})),
          ],
          child: TravelMateApp(guidePreferences: CompletedGuide()),
        ),
      );
      await tester.pumpAndSettle();
      final search = find.byKey(const Key('home_place_search'));
      expect(find.text('private@example.com'), findsNothing);
      expect(
        tester.getTopLeft(search).dy,
        greaterThan(tester.getBottomLeft(find.text('Dinuka')).dy),
      );
      expect(catalogueLoads, 0);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Hotels'));
      await tester.pumpAndSettle();
      await tester.enterText(search, ' kAnDy RiVeR ');
      await tester.pumpAndSettle();
      expect(catalogueLoads, 1);
      expect(find.text('1 place found'), findsOneWidget);
      expect(find.text('River Retreat'), findsOneWidget);
      expect(find.text('Coast Hotel'), findsNothing);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All'))
            .selected,
        isTrue,
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.text('River Retreat')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('River Retreat'));
      await tester.pumpAndSettle();
      expect(find.text('River details'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('home_scroll')),
        const Offset(0, 1200),
      );
      await tester.pumpAndSettle();
      await tester.enterText(search, 'hotels');
      await tester.pumpAndSettle();
      expect(find.text('Coast Hotel'), findsOneWidget);
      expect(catalogueLoads, 1);
      await tester.enterText(search, 'no such destination');
      await tester.pumpAndSettle();
      expect(find.text('No matching places.'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Recommended Places'), findsOneWidget);
      expect(find.byKey(const Key('search_carousel')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final profile in [
    const UserProfile(
      name: 'Registered Traveler',
      email: 'traveler@example.com',
    ),
    const UserProfile(
      name: 'Google Traveler',
      email: 'google.traveler@gmail.com',
      googlePhotoUrl: 'https://lh3.googleusercontent.com/test-profile-photo',
    ),
  ]) {
    testWidgets('${profile.name} identity is shown on Home and Profile', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendReadyProvider.overrideWithValue(true),
            mobileProfileCompleteProvider.overrideWithValue(
              const AsyncData(true),
            ),
            authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
            profileProvider.overrideWith((ref) => Stream.value(profile)),
            placesProvider.overrideWith((ref) => Stream.value([hotel])),
            savedIdsProvider.overrideWith((ref) => Stream.value({})),
            visitedIdsProvider.overrideWith((ref) => Stream.value({})),
          ],
          child: TravelMateApp(guidePreferences: CompletedGuide()),
        ),
      );
      await tester.pumpAndSettle();
      void expectIdentity({required bool profileScreen}) {
        expect(find.text(profile.name), findsOneWidget);
        expect(
          find.text(profile.email),
          profileScreen ? findsOneWidget : findsNothing,
        );
        if (profile.googlePhotoUrl.isNotEmpty) {
          expect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Image &&
                  widget.image is NetworkImage &&
                  (widget.image as NetworkImage).url ==
                      profile.googlePhotoUrl &&
                  widget.semanticLabel == 'Your profile photo',
            ),
            findsOneWidget,
          );
        }
      }

      expectIdentity(profileScreen: false);
      await tester.tap(find.byTooltip('View profile'));
      await tester.pumpAndSettle();
      expectIdentity(profileScreen: true);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Home greets the user, hides settings/help, filters categories, and opens favorite cards',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendReadyProvider.overrideWithValue(true),
            mobileProfileCompleteProvider.overrideWithValue(
              const AsyncData(true),
            ),
            authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
            profileProvider.overrideWith(
              (ref) => Stream.value(
                const UserProfile(name: 'Dinuka', email: 'private@example.com'),
              ),
            ),
            placesProvider.overrideWith(
              (ref) => Stream.value([hotel, mountain]),
            ),
            savedPlacesProvider.overrideWith((ref) async => [river]),
            savedIdsProvider.overrideWith((ref) => Stream.value({'river'})),
            visitedIdsProvider.overrideWith((ref) => Stream.value({})),
          ],
          child: TravelMateApp(guidePreferences: CompletedGuide()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Dinuka'), findsOneWidget);
      expect(find.byTooltip('View profile'), findsOneWidget);
      expect(find.text('Recommended Places'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsNothing);
      expect(find.byTooltip('Open app guide'), findsNothing);
      final scroll = find.byKey(const Key('home_scroll'));
      await tester.scrollUntilVisible(
        find.text('River Retreat'),
        350,
        scrollable: find
            .descendant(of: scroll, matching: find.byType(Scrollable))
            .first,
      );
      await Scrollable.ensureVisible(
        tester.element(find.text('River Retreat')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('River Retreat'));
      await tester.pumpAndSettle();
      expect(find.text('River details'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.drag(scroll, const Offset(0, 900));
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.widgetWithText(ChoiceChip, 'Hotels')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Hotels'));
      await tester.pumpAndSettle();
      expect(find.text('Coast Hotel'), findsOneWidget);
      expect(find.text('Mountain Walk'), findsNothing);
      await tester.tap(find.text('Coast Hotel'));
      await tester.pumpAndSettle();
      expect(find.text('Hotel details'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('official website and Book open the correct external URLs', (
    tester,
  ) async {
    final links = RecordingLinks();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [externalLinksProvider.overrideWithValue(links)],
        child: const MaterialApp(
          home: Scaffold(body: PlaceDetails(place: hotel)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['Official website', 'Book']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(links.opened[0].toString(), hotel.websiteUrl);
    expect(links.opened[1].toString(), hotel.bookingUrl);
    links.success = false;
    await tester.tap(find.text('Book'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not open the link'), findsOneWidget);
  });

  testWidgets('places without booking links do not offer reservations', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: PlaceDetails(place: river)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Get directions'), findsOneWidget);
    expect(find.text('Book'), findsNothing);
    expect(find.text('Official website'), findsNothing);
  });

  test('map links encode place names and unsafe/unrelated website links are rejected', () {
    expect(
      river.directionsUri.queryParameters['destination'],
      'River Retreat, Kandy',
    );
    expect(httpsWebsite('javascript:alert(1)'), isNull);
    expect(httpsWebsite('https://user:secret@example.com'), isNull);
    expect(
      sameWebsite(
        Uri.parse('https://example.com'),
        Uri.parse('https://example.com.evil.test'),
      ),
      isFalse,
    );
    expect(
      sameWebsite(
        Uri.parse('https://example.com'),
        Uri.parse('https://book.example.com'),
      ),
      isTrue,
    );
  });
}
