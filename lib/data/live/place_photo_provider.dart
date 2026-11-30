import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/trip.dart';

class PhotoAttribution {
  const PhotoAttribution({required this.displayName, this.uri});

  final String displayName;
  final Uri? uri;
}

class PlacePhoto {
  const PlacePhoto({
    required this.photoRef,
    required this.widthPx,
    required this.heightPx,
    required this.attributions,
  });

  final String photoRef;
  final int widthPx;
  final int heightPx;
  final List<PhotoAttribution> attributions;
}

class PlacePhotoException implements Exception {
  const PlacePhotoException(this.message);

  final String message;

  @override
  String toString() => message;
}

class PlacePhotoProvider {
  PlacePhotoProvider({Uri? baseUrl, String? accessToken, http.Client? client})
    : _baseUrl =
          baseUrl ??
          (accessToken == null ? Uri.tryParse(_configuredBaseUrl) : null),
      _accessToken = accessToken ?? (baseUrl == null ? _configuredToken : ''),
      _client = client;

  static const _hasPhotoConfiguration =
      bool.hasEnvironment('HUMAN_PHOTOS_BASE_URL') ||
      bool.hasEnvironment('HUMAN_PHOTOS_ACCESS_TOKEN');
  static const _configuredBaseUrl = _hasPhotoConfiguration
      ? String.fromEnvironment('HUMAN_PHOTOS_BASE_URL')
      : String.fromEnvironment('HUMAN_LIVE_BASE_URL');
  static const _configuredToken = _hasPhotoConfiguration
      ? String.fromEnvironment('HUMAN_PHOTOS_ACCESS_TOKEN')
      : String.fromEnvironment('HUMAN_LIVE_ACCESS_TOKEN');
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

  static bool supports(Restaurant restaurant) =>
      (restaurant.googlePlaceId?.trim().isNotEmpty ?? false) ||
      (restaurant.name.trim().isNotEmpty &&
          _validLocation(restaurant.location));

  static bool _validLocation(GeoPoint? point) =>
      point != null &&
      point.latitude.isFinite &&
      point.longitude.isFinite &&
      point.latitude.abs() <= 90 &&
      point.longitude.abs() <= 180;

  Future<List<PlacePhoto>> fetch(Restaurant restaurant) async {
    if (!supports(restaurant)) return const [];
    final placeId = restaurant.googlePlaceId?.trim() ?? '';
    final data = await _request(
      'place-photos',
      placeId.isNotEmpty
          ? {'placeId': placeId}
          : {
              'name': restaurant.name.trim(),
              'latitude': restaurant.location!.latitude,
              'longitude': restaurant.location!.longitude,
            },
      missingMessage: 'Google Maps photos are unavailable for this build.',
    );
    final photos = data['photos'];
    if (photos is! List<dynamic>) {
      throw const PlacePhotoException(_invalidResponse);
    }
    return List<PlacePhoto>.unmodifiable(photos.map(_parseCandidate));
  }

  Future<Uri> media(PlacePhoto photo) async {
    final data = await _request(
      'place-photo-media',
      {'photoRef': photo.photoRef},
      missingMessage: 'This photo expired. Open the photo choices again.',
    );
    final uri = _parseHttps(data['uri']);
    if (uri == null ||
        uri.port != 443 ||
        !_isGooglePhotoHost(uri.host) ||
        uri.queryParametersAll.keys.any(
          (key) =>
              const {'key', 'api_key', 'apikey'}.contains(key.toLowerCase()),
        )) {
      throw const PlacePhotoException(_invalidResponse);
    }
    return uri;
  }

  static const _invalidResponse =
      'The photo service returned an unreadable response.';

  static bool _isGooglePhotoHost(String host) => const [
    'googleusercontent.com',
    'ggpht.com',
  ].any((domain) => host == domain || host.endsWith('.$domain'));

  static Uri? _parseHttps(Object? raw) {
    final uri = raw is String ? Uri.tryParse(raw) : null;
    return uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri
        : null;
  }

  static PlacePhoto _parseCandidate(Object? data) {
    if (data is! Map<String, dynamic> ||
        data['photoRef'] is! String ||
        (data['photoRef'] as String).isEmpty ||
        data['widthPx'] is! int ||
        (data['widthPx'] as int) <= 0 ||
        data['heightPx'] is! int ||
        (data['heightPx'] as int) <= 0 ||
        data['attributions'] is! List<dynamic>) {
      throw const PlacePhotoException(_invalidResponse);
    }
    return PlacePhoto(
      photoRef: data['photoRef'] as String,
      widthPx: data['widthPx'] as int,
      heightPx: data['heightPx'] as int,
      attributions: List.unmodifiable(
        (data['attributions'] as List<dynamic>).map(_parseAttribution),
      ),
    );
  }

  static PhotoAttribution _parseAttribution(Object? raw) {
    if (raw is! Map<String, dynamic> ||
        raw['displayName'] is! String ||
        (raw['displayName'] as String).trim().isEmpty) {
      throw const PlacePhotoException(_invalidResponse);
    }
    return PhotoAttribution(
      displayName: (raw['displayName'] as String).trim(),
      uri: _parseHttps(raw['uri']),
    );
  }

  Future<Map<String, dynamic>> _request(
    String action,
    Map<String, dynamic> body, {
    required String missingMessage,
  }) async {
    final baseUrl = _baseUrl;
    if (baseUrl == null || !_validBaseUrl(baseUrl) || _accessToken.isEmpty) {
      throw const PlacePhotoException(
        'Google Maps photos are unavailable for this build.',
      );
    }
    final endpoint = baseUrl.replace(
      pathSegments: [
        ...baseUrl.pathSegments.where((segment) => segment.isNotEmpty),
        'v1',
        action,
      ],
    );
    final request = http.Request('POST', endpoint)
      ..followRedirects = false
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $_accessToken',
      })
      ..body = jsonEncode(body);
    final client = _client ?? http.Client();
    try {
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 24));
      if (response.statusCode != 200) {
        throw PlacePhotoException(switch (response.statusCode) {
          404 => missingMessage,
          429 =>
            'Photo requests have reached the service limit. Try again later.',
          401 || 403 => 'Google Maps photos are unavailable for this account.',
          _ => 'Google Maps photos could not be loaded. Try again.',
        });
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map<String, dynamic>) throw const FormatException();
      return data;
    } on TimeoutException {
      throw const PlacePhotoException('Photo search took too long. Try again.');
    } on http.ClientException {
      throw const PlacePhotoException(
        'Photo service is unreachable. Check your connection.',
      );
    } on FormatException {
      throw const PlacePhotoException(_invalidResponse);
    } finally {
      if (_client == null) client.close();
    }
  }
}
