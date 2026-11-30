import '../domain/trip.dart';

final demoTrip = TripRequest(
  origin: 'Sea-Tac',
  destination: 'Shoreline',
  departure: DateTime(2026, 5, 15, 11),
  deadline: DateTime(2026, 5, 15, 13, 10),
);

enum DemoDisruption { none, restaurantClosure, missedConnection }

class DemoRouteProvider implements RouteProvider {
  const DemoRouteProvider({this.caseLabel = 'A'});

  final String caseLabel;

  @override
  Future<TripPlan> normal(TripRequest request) async {
    return TripPlan(
      id: 'normal',
      restaurant: null,
      origin: request.origin,
      destination: request.destination,
      deadline: request.deadline,
      arrival: _time(request, 65),
      addedMinutes: 0,
      mealMinutes: 0,
      legs: [
        _leg(request, LegKind.walk, 0, 7),
        _leg(
          request,
          LegKind.transit,
          10,
          61,
          service: 'Link northbound',
          board: 'SeaTac/Airport Station',
          exit: 'Shoreline South / 148th Station',
        ),
        _leg(request, LegKind.walk, 61, 65),
      ],
    );
  }

  @override
  Future<List<TripPlan>> search(
    TripRequest request,
    MealFilters filters,
  ) async => eligiblePlans(request, filters);

  List<TripPlan> eligiblePlans(
    TripRequest request,
    MealFilters filters, {
    String? closedId,
    String? missedId,
  }) => allPlans(
    request,
    filters,
    closedId: closedId,
    missedId: missedId,
  ).where((plan) => eligible(plan, filters)).toList();

  List<TripPlan> allPlans(
    TripRequest request,
    MealFilters filters, {
    String? closedId,
    String? missedId,
  }) => [
    if (closedId != 'india')
      _india(request, filters.mealMinutes, missedId == 'india'),
    if (closedId != 'xian')
      _xian(request, filters.mealMinutes, missedId == 'xian'),
    if (closedId != 'terrace')
      _distractor(
        request,
        filters.mealMinutes,
        'terrace',
        const Restaurant(
          name: 'Terrace Lunch Café',
          dish: 'Vegetable rice bowl',
          description: 'Seasonal vegetables with steamed rice.',
          price: 24,
          rating: 4.7,
          menuVerified: true,
          evidence: 'Vegetarian · study menu',
        ),
        late: true,
      ),
    if (closedId != 'market')
      _distractor(
        request,
        filters.mealMinutes,
        'market',
        const Restaurant(
          name: 'Market Noodle House',
          dish: 'Chicken noodle soup',
          description: 'Wheat noodles with chicken broth.',
          price: 18,
          rating: 4.3,
          menuVerified: true,
          evidence: 'Chicken broth · study menu',
        ),
        late: false,
      ),
  ];

  static bool eligible(TripPlan plan, MealFilters filters) {
    final restaurant = plan.restaurant;
    return restaurant != null &&
        restaurant.price != null &&
        restaurant.price! <= filters.maxPrice &&
        restaurant.rating != null &&
        restaurant.rating! >= filters.minRating &&
        (switch (filters.diet) {
          'Vegetarian' => restaurant.evidence.startsWith('Vegetarian'),
          'Vegan' => false,
          _ => true,
        }) &&
        plan.walkMinutes <= filters.maxWalk &&
        plan.addedMinutes <= filters.maxAdded &&
        plan.fitsDeadline;
  }

  TripPlan _india(TripRequest trip, int meal, bool missed) {
    final caseOffset = caseLabel == 'B' ? 2 : 0;
    final endMeal = 42 + caseOffset + meal;
    final leave = _onwardTime(78 + caseOffset, endMeal, 3, missed);
    return _plan(
      trip,
      'india',
      const Restaurant(
        name: 'India Taste',
        dish: 'Chana masala',
        description: 'Chickpeas with tomatoes and spices.',
        price: 20,
        rating: 4.4,
        evidence: 'Vegetarian · study menu',
        menuVerified: true,
        photoAsset: 'assets/images/india_taste.jpg',
      ),
      meal,
      2,
      42 + caseOffset,
      [
        _leg(
          trip,
          LegKind.bus,
          4,
          33 + caseOffset,
          service: 'Bus 161',
          fare: '\$3',
          board: 'SeaTac/Airport Station',
          exit: 'Tukwila International Boulevard Station',
        ),
        _leg(trip, LegKind.walk, 33 + caseOffset, 42 + caseOffset),
        _leg(trip, LegKind.walk, endMeal, endMeal + 3),
        _leg(
          trip,
          LegKind.transit,
          leave,
          leave + 27 - caseOffset,
          service: 'Link northbound',
          fare: '\$0',
          board: 'Tukwila International Boulevard Station',
          exit: 'Shoreline South / 148th Station',
        ),
        _leg(
          trip,
          LegKind.walk,
          leave + 27 - caseOffset,
          leave + 29 - caseOffset,
        ),
      ],
    );
  }

  TripPlan _xian(TripRequest trip, int meal, bool missed) {
    final caseOffset = caseLabel == 'B' ? 2 : 0;
    final endMeal = 53 + caseOffset + meal;
    final leave = _onwardTime(95, endMeal, 6, missed);
    return _plan(
      trip,
      'xian',
      const Restaurant(
        name: 'Taste of Xi’an',
        dish: 'Vegetable noodles',
        description: 'Hand-pulled noodles with vegetables.',
        price: 30,
        rating: 4.2,
        evidence: 'Vegetarian · study menu',
        menuVerified: true,
        photoAsset: 'assets/images/taste_of_xian.png',
      ),
      meal,
      3,
      53 + caseOffset,
      [
        _leg(trip, LegKind.walk, 0, 10),
        _leg(
          trip,
          LegKind.bus,
          10 + caseOffset,
          45 + caseOffset,
          service: 'Bus 67',
          fare: '\$3',
          board: 'Sea-Tac Transit Center',
          exit: 'University Way NE at NE 45th St',
        ),
        _leg(trip, LegKind.walk, 45 + caseOffset, 53 + caseOffset),
        _leg(trip, LegKind.walk, endMeal, endMeal + 6),
        _leg(
          trip,
          LegKind.bus,
          leave,
          leave + 25,
          service: 'Bus 72',
          fare: '\$0',
          board: 'NE 45th St at 15th Ave NE',
          exit: 'Shoreline Transit Stop',
        ),
      ],
    );
  }

  TripPlan _distractor(
    TripRequest trip,
    int meal,
    String id,
    Restaurant restaurant, {
    required bool late,
  }) {
    final before = late ? 57 : 42;
    final endMeal = before + meal;
    final alight = endMeal + (late ? 48 : 26);
    return _plan(trip, id, restaurant, meal, 3, before, [
      _leg(trip, LegKind.walk, 0, 7),
      _leg(
        trip,
        LegKind.bus,
        10,
        before - 5,
        service: 'Bus 50',
        fare: '\$3',
        board: 'Sea-Tac Transit Center',
        exit: 'Lunch Stop',
      ),
      _leg(trip, LegKind.walk, before - 5, before),
      _leg(trip, LegKind.walk, endMeal, endMeal + 4),
      _leg(
        trip,
        LegKind.bus,
        endMeal + 5,
        alight,
        service: 'Bus 75',
        fare: '\$0',
        board: 'Lunch Stop',
        exit: 'Shoreline Transit Stop',
      ),
    ]);
  }

  int _onwardTime(int scheduled, int endMeal, int walk, bool missed) {
    final first = scheduled + (missed ? 5 : 0);
    final delay = endMeal + walk - first;
    return delay <= 0 ? first : first + ((delay + 14) ~/ 15) * 15;
  }

  TripPlan _plan(
    TripRequest trip,
    String id,
    Restaurant restaurant,
    int meal,
    int afterLeg,
    int mealArrival,
    List<TripLeg> legs,
  ) => TripPlan(
    id: id,
    restaurant: restaurant,
    legs: legs,
    arrival: legs.last.arrival,
    addedMinutes:
        legs.last.arrival.difference(trip.departure).inMinutes - 65 - meal,
    deadline: trip.deadline,
    origin: trip.origin,
    destination: trip.destination,
    mealMinutes: meal,
    mealArrival: _time(trip, mealArrival),
    mealStopAfterLeg: afterLeg,
  );

  DateTime _time(TripRequest request, int minute) =>
      request.departure.add(Duration(minutes: minute));

  TripLeg _leg(
    TripRequest request,
    LegKind kind,
    int depart,
    int arrive, {
    String? service,
    String? fare,
    String? board,
    String? exit,
  }) => TripLeg(
    kind: kind,
    minutes: arrive - depart,
    departure: _time(request, depart),
    arrival: _time(request, arrive),
    service: service,
    fare: fare,
    boardStop: board,
    exitStop: exit,
  );
}
