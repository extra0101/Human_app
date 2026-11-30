import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/data/seattle/scheduled_network.dart';
import 'package:human_app/domain/trip.dart';

const origin = GeoPoint(47.58, -122.33);
const destination = GeoPoint(47.63, -122.33);

DateTime localTime(int day, int hour, int minute) =>
    SeattleScheduledNetwork.pacificDateTime(2026, 11, day, hour, minute);

SeattleScheduledNetwork network({
  required List<List<Object?>> trips,
  List<List<int>> services = const [
    [20261130],
  ],
}) => SeattleScheduledNetwork.fromJson({
  'timezone': 'America/Los_Angeles',
  'stops': [
    ['a', 'Airport Station', origin.latitude, origin.longitude],
    ['b', 'Transfer Station', 47.60, -122.33],
    ['c', 'Transfer Station North', 47.602, -122.33],
    ['d', 'North End', destination.latitude, destination.longitude],
  ],
  'routes': [
    ['8', 3, 'Metro'],
    ['2 Line', 1, 'Sound Transit', 'https://www.soundtransit.org/'],
  ],
  'trips': trips,
  'services': services,
});

void main() {
  test('finds actual stop IDs and matches stop names case-insensitively', () {
    final schedule = network(trips: []);
    expect(schedule.findStopById('a')?.name, 'Airport Station');
    expect(schedule.findStops('airPort', limit: 1).map((stop) => stop.id), [
      'a',
    ]);
    expect(schedule.closestStops(destination, limit: 1).single.id, 'd');
    expect(schedule.findStops('different city'), isEmpty);
  });

  test('accepts a later vehicle that arrives earlier before the deadline', () {
    final schedule = network(
      trips: [
        [
          0,
          0,
          [
            [0, 36000, 36000],
            [3, 37800, 37800],
          ],
        ],
        [
          0,
          0,
          [
            [0, 36300, 36300],
            [3, 37200, 37200],
          ],
        ],
      ],
    );
    final journey = schedule.route(
      origin,
      destination,
      departure: localTime(30, 9, 55).toUtc(),
      deadline: localTime(30, 10, 25).toUtc(),
      maxWalk: 0,
    )!;
    expect(journey.arrival, localTime(30, 10, 20));
    final leg = journey.legs.single;
    expect(leg.service, 'Bus 8');
    expect(leg.departure, localTime(30, 10, 5));
    expect(leg.boardStop, 'Airport Station');
    expect(leg.exitStop, 'North End');
    expect(leg.fare, isNull);
    expect(leg.path, isEmpty);
    expect(
      schedule.route(
        origin,
        destination,
        departure: localTime(30, 9, 55),
        deadline: localTime(30, 10, 19),
        maxWalk: 0,
      ),
      isNull,
    );
  });

  test('clips the chosen vehicle shape and prices its boarding zones', () {
    final schedule = SeattleScheduledNetwork.fromJson({
      'stops': [
        ['a', 'First stop', origin.latitude, origin.longitude, 'A'],
        ['b', 'Last stop', destination.latitude, destination.longitude, 'B'],
      ],
      'routes': [
        [
          '8',
          3,
          'Metro',
          null,
          [
            [null, null, 300],
            ['A', 'B', 325],
          ],
        ],
      ],
      'services': [
        [20261130],
      ],
      'trips': [
        [
          0,
          0,
          [
            [0, 36000, 36000],
            [1, 37800, 37800],
          ],
          0,
          500,
        ],
        [
          0,
          0,
          [
            [0, 36300, 36300],
            [1, 37200, 37200],
          ],
          1,
          null,
        ],
      ],
      'shapes': [
        [47580000, -122330000, 47630000, -122330000],
        [
          47560000,
          -122340000,
          47600000,
          -122340000,
          47600000,
          -122320000,
          47660000,
          -122320000,
        ],
      ],
      'shapeAlignments': [
        [
          0,
          [0, 1],
        ],
        [
          1,
          [0.5, 2.5],
        ],
      ],
    });
    final ride = schedule
        .route(
          origin,
          destination,
          departure: localTime(30, 9, 55),
          deadline: localTime(30, 10, 25),
          maxWalk: 0,
        )!
        .legs
        .single;
    expect(ride.departure, localTime(30, 10, 5));
    expect(ride.fare, r'$3.25');
    expect(ride.boardPoint?.longitude, origin.longitude);
    expect(ride.exitPoint?.longitude, destination.longitude);
    expect(ride.path.map((point) => (point.latitude, point.longitude)), [
      (47.58, -122.34),
      (47.60, -122.34),
      (47.60, -122.32),
      (47.63, -122.32),
    ]);
  });

  test(
    'uses a walk transfer and counts it against the complete walk limit',
    () {
      final schedule = network(
        trips: [
          [
            0,
            0,
            [
              [0, 36000, 36000],
              [1, 36600, 36600],
            ],
          ],
          [
            1,
            0,
            [
              [2, 36900, 36900],
              [3, 37500, 37500],
            ],
          ],
          [
            1,
            0,
            [
              [2, 37200, 37200],
              [3, 37800, 37800],
            ],
          ],
        ],
      );
      ScheduledJourney? route(int budget, {int boardings = 2}) =>
          schedule.route(
            origin,
            destination,
            departure: localTime(30, 9, 55),
            deadline: localTime(30, 10, 35),
            maxWalk: budget,
            maxBoardings: boardings,
          );
      final journey = route(5)!;
      expect(journey.arrival, localTime(30, 10, 30));
      expect(journey.walkMinutes, 5);
      expect(journey.legs.map((leg) => leg.kind), [
        LegKind.bus,
        LegKind.walk,
        LegKind.transit,
      ]);
      final transit = journey.legs.last;
      expect(transit.service, '2 Line');
      expect(transit.departure, localTime(30, 10, 20));
      expect(transit.agency, 'Sound Transit');
      expect(route(4), isNull);
      expect(route(5, boardings: 1), isNull);
    },
  );

  test('obeys pickup/dropoff restrictions and day after midnight', () {
    final schedule = network(
      trips: [
        [
          0,
          0,
          [
            [0, 86400, 86400, 1],
            [3, 87000, 87000],
          ],
        ],
        [
          0,
          0,
          [
            [0, 87000, 87000],
            [3, 87600, 87600, 2],
          ],
        ],
        [
          0,
          0,
          [
            [0, 88200, 88200],
            [3, 90000, 90000],
          ],
        ],
      ],
    );
    final december = SeattleScheduledNetwork.pacificDateTime;
    final journey = schedule.route(
      origin,
      destination,
      departure: december(2026, 12, 1, 0, 1),
      deadline: december(2026, 12, 1, 1, 5),
      maxWalk: 0,
    );
    expect(journey?.legs.single.departure, december(2026, 12, 1, 0, 30));
    expect(journey?.arrival, december(2026, 12, 1, 1, 0));
    expect(schedule.covers(localTime(30, 12, 0)), isTrue);
    expect(schedule.covers(december(2026, 12, 2)), isFalse);
    expect(
      schedule.route(
        origin,
        destination,
        departure: december(2026, 12, 2, 0, 1),
        deadline: december(2026, 12, 2, 1, 5),
        maxWalk: 0,
      ),
      isNull,
    );
  });

  test(
    'anchors GTFS service to Pacific noon across the spring clock change',
    () {
      final schedule = network(
        services: const [
          [20260308],
        ],
        trips: [
          [
            0,
            0,
            [
              [0, 900, 900],
              [3, 2700, 2700],
            ],
          ],
        ],
      );
      final journey = schedule.route(
        origin,
        destination,
        departure: DateTime.utc(2026, 3, 8, 7, 5),
        deadline: DateTime.utc(2026, 3, 8, 7, 55),
        maxWalk: 0,
      );
      expect(
        journey?.legs.single.departure.toUtc(),
        DateTime.utc(2026, 3, 8, 7, 15),
      );
      expect(journey?.arrival.toUtc(), DateTime.utc(2026, 3, 8, 7, 45));
    },
  );
}
