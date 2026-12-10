import 'package:flutter/material.dart';

import 'app_icon.dart';

import '../utils/cloudinary_url.dart';

class CloudinaryPhoto extends StatelessWidget {
  const CloudinaryPhoto({super.key, required this.url, required this.label});
  final String url;
  final String label;
  @override
  Widget build(BuildContext context) {
    final uri = cloudinaryImageUrl(url);
    if (uri == null) {
      return const Center(child: AppIcon(AppIcons.broken_image_outlined));
    }
    return Image.network(
      uri.toString(),
      fit: BoxFit.cover,
      semanticLabel: label,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const Center(child: CircularProgressIndicator()),
      errorBuilder: (context, error, stack) =>
          const Center(child: AppIcon(AppIcons.broken_image_outlined)),
    );
  }
}
