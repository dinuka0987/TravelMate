import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

Uri? httpsWebsite(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.host == 'localhost' ||
      !uri.host.contains('.')) {
    return null;
  }
  return uri;
}

bool sameWebsite(Uri website, Uri booking) {
  String host(Uri uri) =>
      uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  final official = host(website);
  return host(booking) == official || host(booking).endsWith('.$official');
}

final externalLinksProvider = Provider((ref) => ExternalLinks());

class ExternalLinks {
  Future<bool> open(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
}
