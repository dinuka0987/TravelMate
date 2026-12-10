import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:travelmate/core/services/cloudinary_uploads.dart';
import 'package:travelmate/core/utils/cloudinary_url.dart';
import 'package:travelmate/features/places/domain/place.dart';

const id = 'abcdefghijklmnopqrst';
const transformation = 'c_limit,w_1600,h_1600/f_jpg,fl_force_strip';
final photo = Uint8List.fromList([255, 216, 255, 1]);
CloudinaryConfig config({bool enabled = true}) => CloudinaryConfig(
  endpoint: Uri.parse('https://media.example.com'),
  enabled: enabled,
);
Map<String, dynamic> authorization({
  bool uploaded = false,
  String cloud = 'euivpndz',
}) => {
  'cloudName': cloud,
  'uploads': [
    {
      'index': 0,
      if (uploaded) 'uploaded': true,
      if (!uploaded)
        'fields': {
          'public_id': 'travelmate/places/$id/0',
          'api_key': 'public-key',
          'timestamp': 123,
          'signature': 'server-signature',
          'overwrite': false,
          'transformation': transformation,
          'upload_preset': 'travelmate_places_signed',
        },
    },
  ],
};

void main() {
  test('signed upload sends Firebase token only to the backend and publishes after upload', () async {
    final calls = <Uri>[];
    final progress = <double>[];
    final client = MockClient((request) async {
      calls.add(request.url);
      if (request.url.host == 'api.cloudinary.com') {
        expect(request.headers.containsKey('Authorization'), isFalse);
        final multipart = latin1.decode(request.bodyBytes);
        expect(multipart, contains('photo.jpg'));
        expect(multipart, contains('server-signature'));
        expect(multipart, isNot(contains('test-id-token')));
        return http.Response('{}', 200);
      }
      expect(request.headers['Authorization'], 'Bearer test-id-token');
      return http.Response(
        jsonEncode(
          request.url.path.endsWith('/begin')
              ? authorization()
              : {'published': true},
        ),
        200,
      );
    });
    addTearDown(client.close);
    await CloudinaryUploads(
      config(),
      client,
      () async => 'test-id-token',
    ).submit(id, {'name': 'Test place'}, [photo], progress.add);
    expect(calls.map((uri) => uri.host), [
      'media.example.com',
      'api.cloudinary.com',
      'media.example.com',
    ]);
    expect(calls[1].path, '/v1_1/euivpndz/image/upload');
    expect(calls.last.path, '/v1/places/$id/publish');
    expect(progress.last, 1);
  });

  test(
    'published retries and already-uploaded photos avoid duplicate uploads',
    () async {
      for (final published in [true, false]) {
        var requests = 0;
        final client = MockClient((request) async {
          requests++;
          expect(request.url.host, 'media.example.com');
          return http.Response(
            jsonEncode(
              request.url.path.endsWith('/begin')
                  ? published
                        ? {'published': true}
                        : authorization(uploaded: true)
                  : {'published': true},
            ),
            200,
          );
        });
        await CloudinaryUploads(
          config(),
          client,
          () async => 'token',
        ).submit(id, {}, [photo], (_) {});
        expect(requests, published ? 1 : 2);
        client.close();
      }
    },
  );

  test('upload failures do not publish and backend cannot switch the Cloudinary account', () async {
    for (final wrongCloud in [false, true]) {
      var published = false;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/publish')) published = true;
        if (request.url.host == 'api.cloudinary.com') {
          return http.Response('{}', 400);
        }
        return http.Response(
          jsonEncode(
            authorization(cloud: wrongCloud ? 'another-cloud' : 'euivpndz'),
          ),
          200,
        );
      });
      await expectLater(
        CloudinaryUploads(
          config(),
          client,
          () async => 'token',
        ).submit(id, {}, [photo], (_) {}),
        throwsA(isA<FirebaseException>()),
      );
      expect(published, isFalse);
      client.close();
    }
  });

  test('unconfigured and signed-out clients cannot send uploads', () async {
    final client = MockClient((request) async {
      fail('No request should be sent.');
    });
    addTearDown(client.close);
    await expectLater(
      CloudinaryUploads(
        config(enabled: false),
        client,
        () async => 'token',
      ).submit(id, {}, [photo], (_) {}),
      throwsA(isA<FirebaseException>()),
    );
    await expectLater(
      CloudinaryUploads(
        config(),
        client,
        () async => null,
      ).submit(id, {}, [photo], (_) {}),
      throwsA(isA<FirebaseException>()),
    );
    expect(
      CloudinaryConfig(
        endpoint: Uri.parse('http://untrusted.example.com'),
        enabled: true,
      ).ready,
      isFalse,
    );
  });

  test('place galleries accept only HTTPS delivery URLs belonging to euivpndz', () {
    const url =
        'https://res.cloudinary.com/euivpndz/image/upload/v123/travelmate/photo.jpg';
    final place = Place.fromMap('id', {
      'imageUrls': [
        url,
        'https://res.cloudinary.com/other/image/upload/file.jpg',
        'javascript:alert(1)',
      ],
    });
    expect(place.imageUrls, [url]);
    expect(place.photoCount, 1);
    expect(
      cloudinaryImageUrl(
        'https://password@res.cloudinary.com/euivpndz/image/upload/a.jpg',
      ),
      isNull,
    );
  });
}
