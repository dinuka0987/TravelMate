import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'backend_providers.dart';
import '../utils/cloudinary_url.dart';

class CloudinaryConfig {
  const CloudinaryConfig({
    required this.endpoint,
    this.cloudName = cloudinaryCloudName,
    this.enabled = false,
  });
  final Uri? endpoint;
  final String cloudName;
  final bool enabled;
  bool get ready =>
      enabled &&
      cloudName == cloudinaryCloudName &&
      endpoint != null &&
      endpoint!.scheme == 'https' &&
      endpoint!.host.isNotEmpty &&
      endpoint!.userInfo.isEmpty;
}

final cloudinaryConfigProvider = Provider((ref) {
  final data = ref.watch(backendFeaturesProvider).asData?.value ?? {};
  const override = String.fromEnvironment('MEDIA_BACKEND_URL');
  final value = override.isNotEmpty
      ? override
      : data['mediaBackendUrl'] as String? ?? '';
  return CloudinaryConfig(
    endpoint: Uri.tryParse(value),
    cloudName: data['cloudinaryCloudName'] as String? ?? cloudinaryCloudName,
    enabled: data['cloudinaryUploadsEnabled'] == true,
  );
});

final placeUploadsReadyProvider = Provider(
  (ref) =>
      ref.watch(cloudinaryConfigProvider).ready ||
      ref.watch(serverFeaturesReadyProvider),
);

final cloudinaryUploadsProvider = Provider<CloudinaryUploads?>((ref) {
  final config = ref.watch(cloudinaryConfigProvider);
  if (!config.ready) return null;
  final client = http.Client();
  ref.onDispose(client.close);
  return CloudinaryUploads(
    config,
    client,
    () async => ref.read(authProvider).currentUser?.getIdToken(),
  );
});

class CloudinaryUploads {
  CloudinaryUploads(this.config, this.client, this.idToken);
  final CloudinaryConfig config;
  final http.Client client;
  final Future<String?> Function() idToken;

  Future<Map<String, dynamic>> _request(
    String path,
    Map<String, dynamic> data,
  ) async {
    if (!config.ready) {
      throw FirebaseException(plugin: 'cloudinary', code: 'unavailable');
    }
    final token = await idToken();
    if (token == null || token.isEmpty) {
      throw FirebaseException(plugin: 'cloudinary', code: 'unauthenticated');
    }
    final uri = config.endpoint!.replace(
      path: path,
      query: null,
      fragment: null,
    );
    final response = await client
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(data),
        )
        .timeout(const Duration(seconds: 60));
    final decoded = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FirebaseException(
        plugin: 'cloudinary',
        code: decoded is Map
            ? (decoded['error']?['code'] as String? ?? 'unavailable')
            : 'unavailable',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw FirebaseException(plugin: 'cloudinary', code: 'unavailable');
    }
    return decoded;
  }

  Future<void> submit(
    String requestId,
    Map<String, dynamic> fields,
    List<Uint8List> images,
    void Function(double) onProgress,
  ) async {
    if (!RegExp(r'^[A-Za-z0-9]{20}$').hasMatch(requestId) ||
        images.isEmpty ||
        images.length > 5 ||
        images.any(
          (image) => image.isEmpty || image.length > 5 * 1024 * 1024,
        )) {
      throw const FormatException('Choose 1–5 photos, each smaller than 5 MB.');
    }
    final authorization = await _request('/v1/places/begin', {
      ...fields,
      'requestId': requestId,
      'imageCount': images.length,
    });
    if (authorization['published'] == true) {
      onProgress(1);
      return;
    }
    final uploads = authorization['uploads'];
    if (authorization['cloudName'] != config.cloudName ||
        uploads is! List ||
        uploads.length != images.length) {
      throw FirebaseException(
        plugin: 'cloudinary',
        code: 'failed-precondition',
      );
    }
    for (var index = 0; index < images.length; index++) {
      final upload = uploads[index];
      if (upload is! Map || upload['index'] != index) {
        throw FirebaseException(
          plugin: 'cloudinary',
          code: 'failed-precondition',
        );
      }
      if (upload['uploaded'] != true) {
        final parameters = upload['fields'];
        const allowed = {
          'public_id',
          'timestamp',
          'overwrite',
          'transformation',
          'upload_preset',
          'api_key',
          'signature',
        };
        if (parameters is! Map ||
            parameters.keys.any((key) => !allowed.contains(key)) ||
            parameters['public_id'] != 'travelmate/places/$requestId/$index' ||
            parameters['overwrite'] != false ||
            parameters['signature'] is! String ||
            parameters['transformation'] !=
                'c_limit,w_1600,h_1600/f_jpg,fl_force_strip' ||
            parameters['upload_preset'] != 'travelmate_places_signed') {
          throw FirebaseException(
            plugin: 'cloudinary',
            code: 'failed-precondition',
          );
        }
        final request =
            http.MultipartRequest(
                'POST',
                Uri.https(
                  'api.cloudinary.com',
                  '/v1_1/${config.cloudName}/image/upload',
                ),
              )
              ..fields.addAll({
                for (final entry in parameters.entries)
                  entry.key as String: entry.value.toString(),
              })
              ..files.add(
                http.MultipartFile.fromBytes(
                  'file',
                  images[index],
                  filename: 'photo.jpg',
                ),
              );
        final response = await client
            .send(request)
            .timeout(const Duration(minutes: 2));
        // Consume the response so HTTP connections can be reused. Do not save
        // client-supplied URLs: the trusted backend independently checks assets.
        await response.stream.drain<void>().timeout(
          const Duration(seconds: 30),
        );
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw FirebaseException(plugin: 'cloudinary', code: 'upload-failed');
        }
      }
      onProgress((index + 1) / (images.length + 1));
    }
    await _request('/v1/places/$requestId/publish', {});
    onProgress(1);
  }
}
