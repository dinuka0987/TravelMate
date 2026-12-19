import '../domain/place.dart';
import 'sample_places.dart';

/// Editorial catalogue shipped with the app. IDs are reserved; keep them
/// stable for saved places, trip stops, and map links.
const sriLankaPlaces = <Place>[
  Place(
    id: 'guide-galle-fort',
    name: 'Galle Fort',
    category: 'Historic',
    location: 'Galle, Sri Lanka',
    latitude: 6.02805,
    longitude: 80.21635,
    imageAsset: 'assets/images/galle-fort-seawall.jpg',
    description: 'Walk the seaward ramparts, visit the lighthouse and explore the lanes inside Galle’s fortified old town. The ramparts and streets are two different ways to see the fort.',
    websiteUrl: 'https://whc.unesco.org/en/list/451/',
  ),
  Place(
    id: 'guide-nine-arch-bridge',
    name: 'Nine Arch Bridge',
    category: 'Historic',
    location: 'Ella, Sri Lanka',
    latitude: 6.87667,
    longitude: 81.06111,
    imageAsset: 'assets/images/nine-arch-bridge-ella.jpg',
    description: 'See the stone railway viaduct between Ella and Demodara from a marked viewpoint. It is an active railway, so stay off the tracks.',
    websiteUrl: 'https://up.gov.lk/new/activity?id=64&section=excursion',
  ),
  Place(
    id: 'guide-dambulla-cave-temple',
    name: 'Dambulla Cave Temple',
    category: 'Temple',
    location: 'Dambulla, Sri Lanka',
    latitude: 7.85672,
    longitude: 80.64911,
    imageAsset: 'assets/images/dambulla-cave-temple.jpg',
    description: 'Climb to the rock-cut shrines to see painted ceilings and Buddha statues. This is a living Buddhist temple: cover your shoulders and knees and follow posted rules for photography.',
    websiteUrl: 'https://ccf.gov.lk/heritage-sites/dambulla-cave-temple/',
  ),
  Place(
    id: 'guide-horton-plains',
    name: 'Horton Plains National Park',
    category: 'Park',
    location: 'Nuwara Eliya District, Sri Lanka',
    latitude: 6.80179,
    longitude: 80.80658,
    imageAsset: 'assets/images/horton-plains-grassland.jpg',
    description: 'Start at the visitor centre and follow the marked walking circuit through highland grassland and cloud forest. The main circuit takes in World’s End and Baker’s Falls.',
    websiteUrl: 'https://whc.unesco.org/en/list/1203/',
  ),
  Place(
    id: 'guide-jaffna-fort',
    name: 'Jaffna Fort',
    category: 'Historic',
    location: 'Jaffna, Sri Lanka',
    latitude: 9.66299,
    longitude: 80.00860,
    imageAsset: 'assets/images/jaffna-fort-aerial.jpg',
    description: 'Explore the lagoon-side fort in Jaffna and see its five-sided layout from the surviving ramparts where public access is permitted.',
  ),
  Place(
    id: 'guide-diyaluma-falls',
    name: 'Diyaluma Falls',
    category: 'Waterfall',
    location: 'Koslanda, Sri Lanka',
    latitude: 6.73162,
    longitude: 81.03136,
    imageAsset: 'assets/images/diyaluma-falls-main.jpg',
    description: 'See the main falls from the roadside near Koslanda. The upper falls are a separate hike, not the roadside stop; stay away from wet rock and the edge.',
    websiteUrl: 'https://up.gov.lk/new/activity?id=72&section=excursion',
  ),
];

/// These IDs are shared with Firestore rules for saved and visited places.
const sriLankaGuidePlaces = [...sriLankaPlaces, ...samplePlaces];

final sriLankaPlacesById = Map<String, Place>.unmodifiable({
  for (final place in sriLankaGuidePlaces) place.id: place,
});

List<Place> withSriLankaPlaces(Iterable<Place> published) => [
  ...sriLankaGuidePlaces,
  for (final place in published)
    if (!sriLankaPlacesById.containsKey(place.id)) place,
];
