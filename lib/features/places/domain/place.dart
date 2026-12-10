import 'place_categories.dart';
import '../../../core/utils/cloudinary_url.dart';
import '../../../core/constants/bundled_photos.dart';

class Place {
  const Place({
    this.id = '',
    required this.name,
    required this.location,
    this.imageAsset = '',
    required this.description,
    this.photoCredit = '',
    this.photoSource = '',
    this.photoLicense = '',
    this.imagePaths = const [],
    this.imageUrls = const [],
    this.category = 'Other',
    this.latitude,
    this.longitude,
    this.websiteUrl = '',
    this.bookingUrl = '',
  });
  final String id;
  final List<String> imagePaths;
  final List<String> imageUrls;
  List<String> get assetPhotos =>
      bundledPhotoGalleries[imageAsset] ??
      [if (imageAsset.isNotEmpty) imageAsset];
  int get photoCount => imageUrls.isNotEmpty
      ? imageUrls.length
      : imagePaths.isNotEmpty
      ? imagePaths.length
      : assetPhotos.length;
  final String category;
  final double? latitude;
  final double? longitude;
  final String websiteUrl;
  final String bookingUrl;
  final String name;
  final String location;
  final String imageAsset;
  final String description;
  final String photoCredit;
  final String photoSource;
  final String photoLicense;

  factory Place.fromMap(String id, Map<String, dynamic> data) => Place(
    id: id,
    name: data['name'] as String? ?? '',
    location: [data['city'], data['country']].whereType<String>().join(', '),
    description: data['description'] as String? ?? '',
    category: normalizeCategory(data['category'] as String? ?? 'Other'),
    latitude: (data['latitude'] as num?)?.toDouble(),
    longitude: (data['longitude'] as num?)?.toDouble(),
    websiteUrl: data['websiteUrl'] as String? ?? '',
    bookingUrl: data['bookingUrl'] as String? ?? '',
    imageAsset:
        const [
          'assets/images/ella.jpg',
          'assets/images/mirissa.jpg',
          'assets/images/sigiriya.jpg',
        ].contains(data['imageAsset'])
        ? data['imageAsset'] as String
        : '',
    photoCredit: data['photoCredit'] as String? ?? '',
    photoSource: data['photoSource'] as String? ?? '',
    photoLicense: data['photoLicense'] as String? ?? '',
    imagePaths: List<String>.from(data['imagePaths'] as List? ?? []),
    imageUrls: (data['imageUrls'] as List? ?? [])
        .whereType<String>()
        .where((url) => cloudinaryImageUrl(url) != null)
        .toList(growable: false),
  );

  Uri get directionsUri {
    final lat = latitude;
    final lng = longitude;
    final coordinates =
        lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat.abs() <= 90 &&
        lng.abs() <= 180;
    return Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': coordinates ? '$lat,$lng' : '$name, $location',
    });
  }
}
