import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:human_app/data/live/place_photo_provider.dart';
import 'package:human_app/domain/trip.dart';

const _restaurant = Restaurant(
  name: 'Neighborhood Café',
  dish: 'Check the menu',
  description: 'A Seattle café',
  price: null,
  rating: null,
  location: GeoPoint(47.6, -122.3),
);

const _googleRestaurant = Restaurant(
  name: 'Neighborhood Café',
  dish: 'Check the menu',
  description: 'A Seattle café',
  price: null,
  rating: null,
  googlePlaceId: 'google-listing-id',
  location: GeoPoint(47.6, -122.3),
);

const _photo = PlacePhoto(
  photoRef: 'selected-reference',
  widthPx: 1200,
  heightPx: 900,
  attributions: [],
);

PlacePhotoProvider _provider(MockClient client) => PlacePhotoProvider(
  baseUrl: Uri.parse('https://example.test/human'),
  accessToken: 'test-authorization-token',
  client: client,
);

http.Response _json(Map<String, dynamic> body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test(
    'gets candidate metadata and resolves only the requested image',
    () async {
      final urls = <String>[];
      final client = MockClient((request) async {
        urls.add(request.url.path);
        expect(request.method, 'POST');
        expect(
          request.headers['authorization'],
          'Bearer test-authorization-token',
        );
        expect(request.followRedirects, isFalse);
        if (request.url.path == '/human/v1/place-photos') {
          expect(jsonDecode(request.body), {'placeId': 'google-listing-id'});
          return _json({
            'photos': [
              {
                'photoRef': _photo.photoRef,
                'widthPx': 1200,
                'heightPx': 900,
                'attributions': [
                  {
                    'displayName': 'Vera West',
                    'uri': 'https://www.google.com/maps/contrib/123',
                  },
                  {'displayName': 'Café kitchen'},
                ],
              },
            ],
          });
        }
        expect(request.url.path, '/human/v1/place-photo-media');
        expect(jsonDecode(request.body), {'photoRef': _photo.photoRef});
        return _json({
          'uri': 'https://lh3.googleusercontent.com/places/example',
        });
      });
      final provider = _provider(client);

      final photos = await provider.fetch(_googleRestaurant);
      expect(urls, ['/human/v1/place-photos']);
      final choice = photos.single;
      expect((choice.widthPx, choice.heightPx), (1200, 900));
      expect(choice.attributions.map((credit) => credit.displayName), [
        'Vera West',
        'Café kitchen',
      ]);
      expect(choice.attributions.first.uri?.host, 'www.google.com');
      expect(choice.attributions.last.uri, isNull);

      expect((await provider.media(choice)).host, 'lh3.googleusercontent.com');
      expect(urls, ['/human/v1/place-photos', '/human/v1/place-photo-media']);
    },
  );

  test(
    'sends a local venue name and coordinates and permits no results',
    () async {
      final client = MockClient((request) async {
        expect(jsonDecode(request.body), {
          'name': 'Neighborhood Café',
          'latitude': 47.6,
          'longitude': -122.3,
        });
        return _json({'photos': []});
      });

      expect(await _provider(client).fetch(_restaurant), isEmpty);
    },
  );

  test('a custom endpoint requires an explicit token', () async {
    final client = MockClient((_) async {
      fail('A custom endpoint must not receive a compiled service token.');
    });
    final provider = PlacePhotoProvider(
      baseUrl: Uri.parse('https://other.example'),
      client: client,
    );

    await expectLater(
      provider.fetch(_restaurant),
      throwsA(isA<PlacePhotoException>()),
    );
  });

  test(
    'reopening the picker is suggested when a photo reference expires',
    () async {
      final client = MockClient((_) async => http.Response('expired', 404));

      await expectLater(
        _provider(client).media(_photo),
        throwsA(
          isA<PlacePhotoException>().having(
            (error) => error.message,
            'message',
            contains('expired'),
          ),
        ),
      );
    },
  );

  test(
    'rejects unrelated photo hosts and URLs that carry an API key',
    () async {
      for (final uri in [
        'https://googleusercontent.com.unrelated.test/image',
        'https://lh3.googleusercontent.com/places/example?API_KEY=sample',
      ]) {
        final client = MockClient((_) async => _json({'uri': uri}));

        await expectLater(
          _provider(client).media(_photo),
          throwsA(isA<PlacePhotoException>()),
        );
      }
    },
  );
}
