import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:travelmate/core/services/avatar_uploads.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/core/services/cloudinary_uploads.dart';

void main() {
  test(
    'Cloudinary profile photos are available independently of Firebase Storage',
    () async {
      final container = ProviderContainer(
        overrides: [
          cloudinaryConfigProvider.overrideWithValue(
            CloudinaryConfig(
              endpoint: Uri.parse('https://worker.test'),
              enabled: true,
            ),
          ),
          backendFeaturesProvider.overrideWith(
            (ref) => Stream.value({'profilePhotosEnabled': true}),
          ),
          serverFeaturesReadyProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        avatarUploadsReadyProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      await container.read(backendFeaturesProvider.future);
      expect(container.read(serverFeaturesReadyProvider), isFalse);
      expect(container.read(avatarUploadsReadyProvider), isTrue);
    },
  );
  final photoPath = 'cloudinary:avatar:${'a' * 32}:12345';
  final jpeg = Uint8List.fromList([255, 216, 255, 1, 2, 3]);
  test('avatar upload and read use authenticated backend requests instead of Firebase Storage', () async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      expect(request.headers['Authorization'], 'Bearer test-token');
      if (request.url.path.endsWith('/read')) {
        expect(jsonDecode(request.body), {'photoPath': photoPath});
        return http.Response.bytes(
          jpeg,
          200,
          headers: {'content-type': 'image/jpeg'},
        );
      }
      expect(request.url.path, '/v1/profile/avatar');
      expect(request.bodyBytes, jpeg);
      expect(request.headers['content-type'], 'image/jpeg');
      return http.Response(jsonEncode({'photoPath': photoPath}), 200);
    });
    final service = AvatarUploads(
      Uri.parse('https://worker.test'),
      client,
      () async => 'test-token',
    );
    expect(await service.upload(jpeg, 'image/jpeg'), photoPath);
    expect(await service.read(photoPath), jpeg);
    expect(calls.length, 2);
    client.close();
  });
  test(
    'invalid references and signed-out accounts cannot retrieve avatars',
    () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('', 200);
      });
      final service = AvatarUploads(
        Uri.parse('https://worker.test'),
        client,
        () async => null,
      );
      await expectLater(
        service.read('https://evil.test/photo.jpg'),
        throwsFormatException,
      );
      await expectLater(
        service.read(photoPath),
        throwsA(predicate((e) => e.toString().contains('unauthenticated'))),
      );
      expect(calls, 0);
      client.close();
    },
  );
}
