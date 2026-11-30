import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/trip.dart';
import '../seattle/dish_photos.dart';

class LiveRouteException implements Exception {
  const LiveRouteException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LiveRouteProvider implements RouteProvider {
  LiveRouteProvider({Uri? baseUrl, String? accessToken, http.Client? client})
    : _baseUrl = baseUrl ?? Uri.tryParse(_configuredBaseUrl),
      _accessToken = accessToken ?? _configuredToken,
      _client = client;

  static const _configuredBaseUrl = String.fromEnvironment(
    'HUMAN_LIVE_BASE_URL',
  );
  static const _configuredToken = String.fromEnvironment(
    'HUMAN_LIVE_ACCESS_TOKEN',
  );
  static const _localHosts = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};

  static bool get isConfigured =>
      _configuredToken.isNotEmpty &&
      _validBaseUrl(Uri.tryParse(_configuredBaseUrl));

  final Uri? _baseUrl;
  final String _accessToken;
  final http.Client? _client;

  static bool _validBaseUrl(Uri? url) =>
      url != null &&
      url.hasAuthority &&
      url.host.isNotEmpty &&
      url.userInfo.isEmpty &&
      !url.hasQuery &&
      !url.hasFragment &&
      (url.scheme == 'https' ||
          (url.scheme == 'http' && _localHosts.contains(url.host)));

  @override
  Future<TripPlan?> normal(TripRequest request) async {
    final data = await _fetch(request);
    final plan = data['normal'];
    return plan == null ? null : _parsePlan(plan as Map<String, dynamic>);
  }

  @override
  Future<List<TripPlan>> search(TripRequest request, MealFilters filters) =>
      replan(request, filters);

  Future<List<TripPlan>> replan(
    TripRequest request,
    MealFilters filters, {
    Iterable<String> excludedPlanIds = const [],
  }) async {
    final data = await _fetch(
      request,
      filters: filters,
      excludedPlanIds: excludedPlanIds,
    );
    return (data['candidates'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(_parsePlan)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> _fetch(
    TripRequest request, {
    MealFilters? filters,
    Iterable<String> excludedPlanIds = const [],
  }) async {
    final baseUrl = _baseUrl;
    if (baseUrl == null || !_validBaseUrl(baseUrl) || _accessToken.isEmpty) {
      throw const LiveRouteException(
        'Live trip planning is unavailable in this build.',
      );
    }
    final endpoint = baseUrl.replace(
      pathSegments: [
        ...baseUrl.pathSegments.where((segment) => segment.isNotEmpty),
        'v1',
        'plan',
      ],
    );
    final client = _client ?? http.Client();
    try {
      final response = await client
          .post(
            endpoint,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $_accessToken',
            },
            body: jsonEncode({
              'origin': request.origin,
              'destination': request.destination,
              'departure': request.departure.toUtc().toIso8601String(),
              'deadline': request.deadline.toUtc().toIso8601String(),
              if (filters != null)
                'filters': {
                  'diet': filters.diet,
                  'maxPrice': filters.maxPrice,
                  'maxWalk': filters.maxWalk,
                  'maxAdded': filters.maxAdded,
                  'minRating': filters.minRating,
                  'mealMinutes': filters.mealMinutes,
                },
              if (excludedPlanIds.isNotEmpty)
                'excludedPlaceIds': excludedPlanIds.take(12).toList(),
            }),
          )
          .timeout(const Duration(seconds: 32));
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200) {
        final message = data is Map<String, dynamic> ? data['error'] : null;
        throw LiveRouteException(
          message is String
              ? message
              : 'Live trip planning is unavailable. Try again in a moment.',
        );
      }
      if (data is! Map<String, dynamic>) throw const FormatException();
      return data;
    } on TimeoutException {
      throw const LiveRouteException('Live search took too long. Try again.');
    } on http.ClientException {
      throw const LiveRouteException(
        'Could not reach the live trip service. Check your connection.',
      );
    } on FormatException {
      throw const LiveRouteException(
        'The live trip service returned an unreadable response.',
      );
    } finally {
      if (_client == null) client.close();
    }
  }

  static TripPlan _parsePlan(Map<String, dynamic> data) => TripPlan(
    id: data['id'] as String,
    restaurant: data['restaurant'] == null
        ? null
        : _parseRestaurant(data['restaurant'] as Map<String, dynamic>),
    legs: (data['legs'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(_parseLeg)
        .toList(growable: false),
    arrival: _localDate(data['arrival']),
    addedMinutes: data['addedMinutes'] as int,
    deadline: _localDate(data['deadline']),
    origin: data['origin'] as String,
    destination: data['destination'] as String,
    isLive: true,
    mealMinutes: data['mealMinutes'] as int,
    mealStopAfterLeg: data['mealStopAfterLeg'] as int?,
    mealArrival: data['mealArrival'] == null
        ? null
        : _localDate(data['mealArrival']),
    note: data['note'] as String?,
    journeyFare: data['journeyFare'] as String?,
  );

  static Restaurant _parseRestaurant(Map<String, dynamic> data) {
    final photo = categoryDishPhoto(data['amenity'] as String? ?? 'restaurant');
    return Restaurant(
      name: data['name'] as String,
      dish: data['dish'] as String,
      description: data['description'] as String,
      price: data['price'] as int?,
      rating: (data['rating'] as num?)?.toDouble(),
      evidence: data['evidence'] as String? ?? '',
      photoAsset: photo.asset,
      photoExample: photo.example,
      photoCategoryDefault: photo.categoryDefault,
      photoCredit: photo.credit,
      photoCreditUrl: photo.source,
      menuUrl: data['menuUrl'] as String?,
      address: data['address'] as String?,
      googleMapsUrl: data['googleMapsUrl'] as String?,
      googlePlaceId: data['googlePlaceId'] as String?,
      attributions: {
        for (final item
            in (data['attributions'] as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>())
          if (item['provider'] case final String name)
            name: item['url'] as String?,
      },
    );
  }

  static TripLeg _parseLeg(Map<String, dynamic> data) => TripLeg(
    kind: LegKind.values.byName(data['kind'] as String),
    minutes: data['minutes'] as int,
    departure: _localDate(data['departure']),
    arrival: _localDate(data['arrival']),
    service: data['service'] as String?,
    fare: data['fare'] as String?,
    boardStop: data['boardStop'] as String?,
    exitStop: data['exitStop'] as String?,
    agency: data['agency'] as String?,
    agencyUrl: data['agencyUrl'] as String?,
    path: (data['path'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(
          (point) => GeoPoint(
            (point['latitude'] as num).toDouble(),
            (point['longitude'] as num).toDouble(),
          ),
        )
        .toList(growable: false),
  );

  static DateTime _localDate(dynamic value) =>
      DateTime.fromMillisecondsSinceEpoch((value as num).round());
}
