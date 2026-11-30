import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/trip.dart';

Future<void> openExternal(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } on Exception {
    // The fallback message covers devices with no handler for this link.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('This device could not open the link.')),
    );
  }
}

Uri tripDirections(String origin, String destination, {bool onFoot = false}) =>
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'origin': origin,
      'destination': destination,
      'travelmode': onFoot ? 'walking' : 'transit',
    });

String mapsEndpoint(String name, GeoPoint? point) =>
    point == null ? name : '${point.latitude},${point.longitude}';

Uri? webLink(String? address) {
  final link = Uri.tryParse(address ?? '');
  return link?.scheme == 'https' || link?.scheme == 'http' ? link : null;
}

Uri? restaurantMapsListing(Restaurant restaurant) {
  if (webLink(restaurant.googleMapsUrl) case final listing?) return listing;
  if (restaurant.location == null && restaurant.googlePlaceId == null) {
    return null;
  }
  final query = restaurant.address == null
      ? '${restaurant.name}, Seattle, WA'
      : restaurant.routingName;
  return Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': query,
    'query_place_id': ?restaurant.googlePlaceId,
  });
}
