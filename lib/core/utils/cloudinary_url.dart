const cloudinaryCloudName = String.fromEnvironment(
  'CLOUDINARY_CLOUD_NAME',
  defaultValue: 'euivpndz',
);

Uri? cloudinaryImageUrl(
  String value, {
  String cloudName = cloudinaryCloudName,
}) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      value.length > 2048 ||
      uri.scheme != 'https' ||
      uri.host != 'res.cloudinary.com' ||
      uri.userInfo.isNotEmpty ||
      uri.pathSegments.length < 4 ||
      uri.pathSegments[0] != cloudName ||
      uri.pathSegments[1] != 'image' ||
      uri.pathSegments[2] != 'upload') {
    return null;
  }
  return uri;
}
