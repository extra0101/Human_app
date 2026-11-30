import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/data/seattle/dish_photos.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('exact venue photos are distinct from examples for other branches', () {
    final downtown = seattleDishPhoto(
      'node:2419110862',
      'pizza',
      amenity: 'restaurant',
    );
    final ballard = seattleDishPhoto(
      'node:2136793193',
      'pizza',
      amenity: 'restaurant',
    );

    expect(downtown.example, isFalse);
    expect(downtown.categoryDefault, isFalse);
    expect(downtown.asset, endsWith('/serious_pie.jpg'));
    expect(ballard.example, isTrue);
    expect(ballard.categoryDefault, isFalse);
    expect(ballard.asset, endsWith('/pizza.jpg'));
    expect(seattleDishPhoto('unknown', null).categoryDefault, isTrue);
  });

  test('uses a credited category photo when cuisine is unavailable', () {
    for (final (amenity, image) in [
      ('cafe', 'coffee'),
      ('fast_food', 'burger'),
      ('restaurant', 'salad'),
    ]) {
      final photo = seattleDishPhoto('unknown', 'unknown', amenity: amenity);
      expect(photo.asset, endsWith('/$image.jpg'));
      expect(photo.example, isTrue);
      expect(photo.categoryDefault, isTrue);
      expect(photo.credit, isNotEmpty);
      expect(Uri.parse(photo.source).host, 'commons.wikimedia.org');
    }
  });

  test('bundled photos for the University District shortlist decode', () async {
    final photos = [
      seattleDishPhoto('node:5908595013', null),
      seattleDishPhoto('node:9828748238', 'chinese'),
      seattleDishPhoto('node:2464035794', 'mediterranean'),
      seattleDishPhoto('node:1411675303', 'chinese'),
    ];

    expect(photos.map((photo) => photo.asset).toSet(), hasLength(4));
    for (final photo in photos) {
      expect(photo.example, isTrue);
      expect(photo.credit, contains('CC'));
      expect(Uri.parse(photo.source).host, 'commons.wikimedia.org');
      final data = await rootBundle.load(photo.asset);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final frame = await codec.getNextFrame();
      expect(frame.image.width, greaterThan(200));
      expect(frame.image.height, greaterThan(200));
      frame.image.dispose();
      codec.dispose();
    }
  });
}
