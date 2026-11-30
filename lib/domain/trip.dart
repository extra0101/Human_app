enum LegKind { walk, bus, transit }

enum TripSource { study, seattle, google }

class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

class TripRequest {
  const TripRequest({
    required this.origin,
    required this.destination,
    required this.departure,
    required this.deadline,
    this.originId,
    this.destinationId,
    this.originPoint,
    this.destinationPoint,
  });

  final String origin;
  final String destination;
  final DateTime departure;
  final DateTime deadline;
  final String? originId;
  final String? destinationId;
  final GeoPoint? originPoint;
  final GeoPoint? destinationPoint;
}

class MealFilters {
  const MealFilters({
    this.diet = 'Vegetarian',
    this.maxPrice = 30,
    this.maxWalk = 25,
    this.maxAdded = 30,
    this.minRating = 4,
    this.mealMinutes = 30,
    this.allergyNote = '',
  });

  final String diet;
  final int maxPrice;
  final int maxWalk;
  final int maxAdded;
  final double minRating;
  final int mealMinutes;
  final String allergyNote;

  String get summary => '$diet  ·  Up to \$$maxPrice  ·  $maxWalk min walk';
}

class Restaurant {
  const Restaurant({
    required this.name,
    required this.dish,
    required this.description,
    required this.price,
    required this.rating,
    this.evidence = '',
    this.photoAsset,
    this.photoUrl,
    this.photoExample = false,
    this.photoCategoryDefault = false,
    this.menuUrl,
    this.menuVerified = false,
    this.address,
    this.photoCredit,
    this.photoCreditUrl,
    this.googleMapsUrl,
    this.googlePlaceId,
    this.location,
    this.attributions = const {},
  });

  final String name;
  final String dish;
  final String description;
  final int? price;
  final double? rating;
  final String evidence;
  final String? photoAsset;
  final String? photoUrl;
  final bool photoExample;
  final bool photoCategoryDefault;
  final String? menuUrl;
  final bool menuVerified;
  final String? address;
  final String? photoCredit;
  final String? photoCreditUrl;
  final String? googleMapsUrl;
  final String? googlePlaceId;
  final GeoPoint? location;
  final Map<String, String?> attributions;

  bool get hasPhoto => photoAsset != null || photoUrl != null;

  String get routingName => address == null ? name : '$name, $address';
}

class TripLeg {
  const TripLeg({
    required this.kind,
    required this.minutes,
    required this.departure,
    required this.arrival,
    this.service,
    this.fare,
    this.boardStop,
    this.exitStop,
    this.boardPoint,
    this.exitPoint,
    this.path = const [],
    this.agency,
    this.agencyUrl,
  });

  final LegKind kind;
  final int minutes;
  final DateTime departure;
  final DateTime arrival;
  final String? service;
  final String? fare;
  final String? boardStop;
  final String? exitStop;
  final GeoPoint? boardPoint;
  final GeoPoint? exitPoint;
  final List<GeoPoint> path;
  final String? agency;
  final String? agencyUrl;

  bool get isTransit => kind != LegKind.walk;
  String get label => service ?? (isTransit ? 'Transit' : 'Walk');
}

class TripPlan {
  const TripPlan({
    required this.id,
    required this.restaurant,
    required this.legs,
    required this.arrival,
    required this.addedMinutes,
    required this.deadline,
    required this.origin,
    required this.destination,
    this.isLive = false,
    this.mealMinutes = 30,
    this.note,
    this.journeyFare,
    this.mealStopAfterLeg,
    this.mealArrival,
    this.isScheduled = false,
    this.originPoint,
    this.destinationPoint,
  });

  final String id;
  final Restaurant? restaurant;
  final List<TripLeg> legs;
  final DateTime arrival;
  final int addedMinutes;
  final DateTime deadline;
  final String origin;
  final String destination;
  final bool isLive;
  final int mealMinutes;
  final String? note;
  final String? journeyFare;
  final int? mealStopAfterLeg;
  final DateTime? mealArrival;
  final bool isScheduled;
  final GeoPoint? originPoint;
  final GeoPoint? destinationPoint;

  TripSource get source => isScheduled
      ? TripSource.seattle
      : isLive
      ? TripSource.google
      : TripSource.study;
  bool get isStudy => source == TripSource.study;

  int get walkMinutes => legs.fold(
    0,
    (total, leg) => total + (leg.kind == LegKind.walk ? leg.minutes : 0),
  );

  String walkLabel(int index) {
    final meal = mealStopAfterLeg;
    if (meal == null) return 'Walk';
    if (index + 1 == meal) return 'Walk to lunch';
    if (index == meal) {
      return legs.skip(index + 1).any((leg) => leg.isTransit)
          ? 'Walk to transit'
          : 'Walk to destination';
    }
    return 'Walk';
  }

  TripLeg? get nextAfterMeal => legs
      .skip(mealStopAfterLeg ?? 0)
      .where((leg) => leg.isTransit)
      .firstOrNull;

  bool get fitsDeadline => !arrival.isAfter(deadline);
  String get addedTravelLabel =>
      '${addedMinutes >= 0 ? '+' : '−'}${addedMinutes.abs()} min travel';
}

abstract interface class RouteProvider {
  Future<List<TripPlan>> search(TripRequest request, MealFilters filters);
  Future<TripPlan?> normal(TripRequest request);
}

String tripTime(DateTime time) {
  final hour = (time.hour + 11) % 12 + 1;
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${time.hour < 12 ? 'AM' : 'PM'}';
}
