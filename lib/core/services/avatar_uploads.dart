import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'backend_providers.dart';
import 'cloudinary_uploads.dart';

final avatarUploadsReadyProvider = Provider<bool>(
  (ref) =>
      ref.watch(cloudinaryConfigProvider).ready &&
      ref
              .watch(backendFeaturesProvider)
              .asData
              ?.value['profilePhotosEnabled'] ==
          true,
);

final avatarUploadsProvider = Provider<AvatarUploads?>((ref) {
  final config = ref.watch(cloudinaryConfigProvider);
  if (!config.ready) return null;
  final client = http.Client();
  ref.onDispose(client.close);
  return AvatarUploads(
    config.endpoint!,
    client,
    () async => ref.read(authProvider).currentUser?.getIdToken(),
  );
});

class AvatarUploads {
  AvatarUploads(this.endpoint, this.client, this.idToken);
  final Uri endpoint;
  final http.Client client;
  final Future<String?> Function() idToken;
  static final photoPathPattern = RegExp(
    r'^cloudinary:avatar:[a-f0-9]{32}:[1-9][0-9]{0,15}$',
  );

  Future<http.Response> _send(String path, List<int> bytes, String type) async {
    if (endpoint.scheme != 'https' ||
        endpoint.host.isEmpty ||
        endpoint.userInfo.isNotEmpty) {
      throw const FormatException(
        'Photo uploads are connecting. Please retry.',
      );
    }
    final token = await idToken();
    if (token == null || token.isEmpty) {
      throw FirebaseException(plugin: 'profile-photo', code: 'unauthenticated');
    }
    final response = await client
        .post(
          endpoint.replace(path: path, query: null, fragment: null),
          headers: {'Authorization': 'Bearer $token', 'Content-Type': type},
          body: bytes,
        )
        .timeout(const Duration(seconds: 90));
    if (response.statusCode != 200) {
      String code = 'unavailable';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map &&
            decoded['error'] is Map &&
            decoded['error']['code'] is String) {
          code = decoded['error']['code'] as String;
        }
      } catch (_) {
        /* Return a safe, readable error for non-JSON failures. */
      }
      throw FirebaseException(plugin: 'profile-photo', code: code);
    }
    return response;
  }

  Future<String> upload(Uint8List image, String mime) async {
    if (image.isEmpty ||
        image.length > 5 * 1024 * 1024 ||
        !const ['image/jpeg', 'image/png', 'image/webp'].contains(mime)) {
      throw const FormatException(
        'Choose a JPEG, PNG or WebP photo smaller than 5 MB.',
      );
    }
    final response = await _send('/v1/profile/avatar', image, mime);
    final data = jsonDecode(response.body);
    final path = data is Map ? data['photoPath'] : null;
    if (path is! String || !photoPathPattern.hasMatch(path)) {
      throw const FormatException(
        'Your photo could not be saved. Please retry.',
      );
    }
    return path;
  }

  Future<Uint8List> read(String path) async {
    if (!photoPathPattern.hasMatch(path)) {
      throw const FormatException('Invalid profile photo.');
    }
    final response = await _send(
      '/v1/profile/avatar/read',
      utf8.encode(jsonEncode({'photoPath': path})),
      'application/json',
    );
    if (response.headers['content-type']?.split(';').first != 'image/jpeg' ||
        response.bodyBytes.isEmpty ||
        response.bodyBytes.length > 5 * 1024 * 1024) {
      throw const FormatException('Your photo could not be loaded.');
    }
    return response.bodyBytes;
  }
}
