import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/data/seattle/address_search.dart';
import 'package:human_app/data/seattle/scheduled_network.dart';
import 'package:human_app/domain/trip.dart';

void main() {
  final network = SeattleScheduledNetwork.fromJson({
    'stops': [
      ['ud', 'U District', 47.660749, -122.314067],
      ['ud-bus', 'U District Station - Bay 1', 47.6598778, -122.314117],
      ['uw', 'University of Washington Station', 47.6501, -122.3038],
      ['airport', 'SeaTac/Airport', 47.445, -122.2967],
    ],
    'routes': [],
    'trips': [],
    'services': [],
  });
  final addresses = SeattleAddressSearch.fromJson(
    {
      'addresses': [
        ['1400 4TH AVE NE', 'SEATTLE', '98105', 47.63, -122.31],
        ['1400 4TH AVE', 'SEATTLE', '98101', 47.61, -122.33],
        ['1400 4TH AVE', 'KENT', '98032', 47.39, -122.24],
        ['1401 4TH AVE', 'SEATTLE', '98101', 47.6101, -122.33],
        ['4300 BROOKLYN AVE NE', 'SEATTLE', '98105', 47.6605, -122.3141],
        ['3800 MONTLAKE BLVD NE', 'SEATTLE', '98195', 47.650342, -122.301643],
        ['3900 EAST STEVENS WAY NE', 'SEATTLE', '98195', 47.653653, -122.30479],
        ['400 BROAD ST', 'SEATTLE', '98109', 47.620493, -122.349301],
        ['85 PIKE ST', 'SEATTLE', '98101', 47.608328, -122.340815],
      ],
    },
    stopIndex: network.stopIndex,
    places: const [
      SeattleLocation(
        id: 'venue:99-ranch',
        name: '99 Ranch Market',
        location: GeoPoint(47.67, -122.35),
        isAddress: false,
        secondaryText: 'Seattle',
      ),
      SeattleLocation(
        id: 'venue:noodle',
        name: 'Núodle Express',
        location: GeoPoint(47.61, -122.35),
        isAddress: false,
      ),
    ],
  );

  test('recognizes UD and other University District spellings', () {
    for (final spelling in [
      'ud',
      'UD',
      'U.D.',
      'U-District',
      'U District',
      'University District',
    ]) {
      final result = addresses.search(spelling).single;
      expect(result.id, 'ud', reason: spelling);
      expect(result.name, 'U District Station', reason: spelling);
      expect(result.isAddress, isFalse);
      expect(result.isTransitStop, isTrue);
    }
    expect(addresses.search('University of Washington').first.id, 'uw');
  });

  test('offers campus destinations for UW and preserves station shortcuts', () {
    for (final query in [
      'uw',
      'U.W.',
      'UW campus',
      'University of Washington',
    ]) {
      expect(addresses.search(query).map((place) => place.name), [
        'University of Washington Station',
        'Husky Stadium',
        'Mechanical Engineering Building',
      ]);
    }
    expect(
      addresses.search('UW Station').single.name,
      'University of Washington Station',
    );
    expect(
      addresses.search('uw mech').single.name,
      'Mechanical Engineering Building',
    );
    expect(addresses.search('sea').single.isTransitStop, isTrue);
    expect(addresses.search('Sea-Tac Airport').single.id, 'airport');
  });

  test('resolves Seattle landmarks from their indexed street addresses', () {
    expect(
      addresses.search('pike place market').single.location.longitude,
      -122.340815,
    );
    expect(
      addresses.search('space needle').single.location.latitude,
      47.620493,
    );
    final stadium = addresses.search('uw stadium').single;
    expect(stadium.name, 'Husky Stadium');
    expect(stadium.location.latitude, 47.650342);
    expect(stadium.isTransitStop, isFalse);
    for (final query in [
      'MEB',
      'Mechanical Building',
      'uw mechanical buiding',
    ]) {
      final building = addresses.search(query).single;
      expect(building.name, 'Mechanical Engineering Building');
      expect(building.location.longitude, -122.30479);
      expect(building.secondaryText, contains('3900 EAST STEVENS WAY NE'));
    }
  });

  test('finds venues with numeric names and handles omitted accents', () {
    expect(addresses.search('99 ranch market').single.id, 'venue:99-ranch');
    expect(addresses.search('nuodle express').single.id, 'venue:noodle');
  });

  test('ranks an exact street ahead of a longer street completion', () {
    final results = addresses.search('1400 Fourth Avenue, Seattle');
    expect(results.map((item) => item.name), [
      '1400 4TH AVE, Seattle, WA 98101',
      '1400 4TH AVE NE, Seattle, WA 98105',
    ]);
    expect(results.first.location.latitude, 47.61);
    expect(results.first.location.longitude, -122.33);
    expect(results.first.isAddress, isTrue);
  });

  test('matches directional abbreviations and a city, state or ZIP suffix', () {
    for (final spelling in [
      '4300 Brooklyn Avenue Northeast',
      '4300 Brooklyn Ave. N.E., Seattle, WA 98105',
      '4300 Brooklyn Ave NE Seattle Washington 98105-1234',
      '4300 Brooklyn Ave NE, 98105',
    ]) {
      final result = addresses.search(spelling).single;
      expect(result.name, '4300 BROOKLYN AVE NE, Seattle, WA 98105');
    }
  });

  test('returns only matching house numbers, cities and ZIPs', () {
    expect(addresses.search('1399 4TH AVE'), isEmpty);
    expect(addresses.search('1400 4TH AVE, Bellevue'), isEmpty);
    expect(addresses.search('1400 4TH AVE, 98660'), isEmpty);
    expect(addresses.search('1400'), isEmpty);
    expect(addresses.search('1400 4TH', limit: 1), hasLength(1));
  });
}
