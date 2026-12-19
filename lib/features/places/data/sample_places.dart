import '../domain/place.dart';

/// The original three guides, using their existing Firestore IDs so saved
/// places, visited history and map links still resolve after the refresh.
const samplePlaces = <Place>[
  Place(
    id: 'sample-ella',
    name: 'Ella',
    category: 'Mountain',
    latitude: 6.8667,
    longitude: 81.0466,
    location: 'Badulla District, Sri Lanka',
    imageAsset: 'assets/images/ella-rock-view.jpg',
    description: 'Base yourself in Ella for hill-country walks and railway scenery. Follow the Little Adam’s Peak trail for views across the valley, then visit Nine Arch Bridge from one of the viewpoints.',
    websiteUrl: 'https://up.gov.lk/new/activity?id=65&section=excursion',
  ),
  Place(
    id: 'sample-mirissa',
    name: 'Mirissa Beach',
    category: 'Beach',
    latitude: 5.9458,
    longitude: 80.4597,
    location: 'Mirissa, Matara District, Sri Lanka',
    imageAsset: 'assets/images/mirissa-coast.jpg',
    description: 'Walk the palm-lined bay on Sri Lanka’s south coast and watch the sunset from the sand. The fishing harbour is a separate stop nearby. Check local flags and surf conditions before swimming.',
    websiteUrl: 'https://www.srilanka.travel/attractions/mirissa',
  ),
  Place(
    id: 'sample-sigiriya',
    name: 'Sigiriya',
    category: 'Historic',
    latitude: 7.957,
    longitude: 80.7603,
    location: 'Sigiriya, Matale District, Sri Lanka',
    imageAsset: 'assets/images/sigiriya.jpg',
    description: 'Start in the water gardens, then climb past the stone lion paws to the ruins of King Kassapa’s hilltop palace. The route has steep stairs and exposed stretches, so bring water and allow time for the climb.',
    websiteUrl: 'https://ccf.gov.lk/heritage-sites/sigiriya-rock-fortress/',
    bookingUrl: 'https://www.eservices.ccf.gov.lk/eticketing/landing',
  ),
];
