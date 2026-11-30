import '../../domain/trip.dart';
import 'scheduled_network.dart';

class SeattleLocation {
  const SeattleLocation({
    required this.id,
    required this.name,
    required this.location,
    required this.isAddress,
  });

  final String id;
  final String name;
  final GeoPoint location;
  final bool isAddress;
}

class SeattleAddressSearch {
  SeattleAddressSearch._(this._network, this._byHouse);

  static const assetPath = 'assets/service/seattle_addresses.json.gz';

  factory SeattleAddressSearch.fromJson(
    Map<String, dynamic> json, {
    required SeattleScheduledNetwork network,
  }) {
    final byHouse = <String, List<List<dynamic>>>{};
    for (final row in json['addresses'] as List? ?? const []) {
      if (row is! List || row.length < 5 || row[0] is! String) continue;
      final street = row[0] as String;
      final house = _houseNumber(street);
      if (house != null) (byHouse[house] ??= []).add(row);
    }
    return SeattleAddressSearch._(network, byHouse);
  }

  final SeattleScheduledNetwork _network;
  final Map<String, List<List<dynamic>>> _byHouse;

  List<SeattleLocation> search(String query, {int limit = 8}) {
    final typed = query.trim();
    if (typed.isEmpty || typed.length > 180 || limit <= 0) return const [];
    final house = _houseNumber(typed);
    if (house != null) {
      return _searchAddresses(typed, house, limit);
    }

    if (_districtAliases.contains(_words(typed))) {
      final station = _network.findStops('U District', limit: 1).firstOrNull;
      if (station != null) {
        return [_fromStop(station, label: 'U District Station')];
      }
    }
    return _network.findStops(typed, limit: limit).map(_fromStop).toList();
  }

  List<SeattleLocation> _searchAddresses(
    String typed,
    String house,
    int limit,
  ) {
    final sections = typed.split(',');
    final needle = _addressKey(_withoutPlusFour(sections.first));
    if (!needle.contains(' ')) return const [];
    final place = _placeKey(sections.skip(1).join(' '));

    final ranked = <(int, int, SeattleLocation)>[];
    final seen = <String>{};
    for (final row in _byHouse[house] ?? const []) {
      final street = row[0] as String;
      final streetKey = _addressKey(street);
      final city = (row[1] as String?)?.trim() ?? '';
      final zip = (row[2] as String?)?.trim() ?? '';
      final rank = _rank(needle, place, streetKey, _placeKey(city), zip);
      if (rank == null) continue;
      final id = 'address:$streetKey:${city.toLowerCase()}:$zip';
      if (!seen.add(id)) continue;

      final locality = [
        if (city.isNotEmpty) _titleCase(city),
        zip.isEmpty ? 'WA' : 'WA $zip',
      ].join(', ');
      ranked.add((
        rank,
        streetKey.length,
        SeattleLocation(
          id: id,
          name: '$street, $locality',
          location: GeoPoint(
            (row[3] as num).toDouble(),
            (row[4] as num).toDouble(),
          ),
          isAddress: true,
        ),
      ));
    }
    ranked.sort((a, b) {
      final match = a.$1.compareTo(b.$1);
      if (match != 0) return match;
      final length = a.$2.compareTo(b.$2);
      return length != 0 ? length : a.$3.name.compareTo(b.$3.name);
    });
    return [for (final (_, _, result) in ranked.take(limit)) result];
  }

  static int? _rank(
    String needle,
    String place,
    String street,
    String city,
    String zip,
  ) {
    if (street == needle) return _placeRank(place, city, zip);
    if (street.startsWith(needle)) {
      final placeRank = _placeRank(place, city, zip);
      return placeRank == null ? null : 2 + placeRank;
    }
    if (place.isEmpty && needle.startsWith('$street ')) {
      return _placeRank(
        _placeKey(needle.substring(street.length + 1)),
        city,
        zip,
      );
    }
    return null;
  }

  static int? _placeRank(String query, String city, String zip) {
    if (query.isEmpty) return 0;
    final candidates = [
      city,
      zip,
      'wa $zip'.trim(),
      if (city.isNotEmpty) ...[
        '$city $zip'.trim(),
        '$city wa',
        '$city wa $zip'.trim(),
      ],
    ];
    if (candidates.contains(query)) return 0;
    return candidates.any((candidate) => candidate.startsWith(query))
        ? 1
        : null;
  }

  static SeattleLocation _fromStop(SeattleStop stop, {String? label}) =>
      SeattleLocation(
        id: stop.id,
        name: label ?? stop.name,
        location: stop.location,
        isAddress: false,
      );

  static String? _houseNumber(String text) =>
      _housePattern.firstMatch(text)?.group(1)?.toLowerCase();

  static String _words(String value) =>
      value.toLowerCase().replaceAll(_separators, ' ').trim();

  static String _addressKey(String value) {
    final directions = value.toLowerCase().replaceAllMapped(
      _initials,
      (match) => '${match[1]}${match[2]}',
    );
    final words = _words(
      directions,
    ).replaceAllMapped(_compoundDirection, (match) => '${match[1]}${match[2]}');
    return words
        .split(' ')
        .map((word) {
          final suffix = _abbreviations[word];
          if (suffix != null) return suffix;
          return _ordinal.firstMatch(word)?.group(1) ?? word;
        })
        .join(' ');
  }

  static String _placeKey(String value) =>
      _words(_withoutPlusFour(value)).replaceAll(_washington, 'wa');

  static String _withoutPlusFour(String value) =>
      value.replaceAllMapped(_plusFour, (match) => match[1]!);

  static String _titleCase(String city) => city
      .toLowerCase()
      .split(' ')
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
      .join(' ');

  static final _separators = RegExp(r'[^a-z0-9]+');
  static final _housePattern = RegExp(
    r'^\s*([0-9]+[a-z]?)(?=\s|,|$)',
    caseSensitive: false,
  );
  static final _initials = RegExp(r'\b([ns])\.\s*([ew])\.?\b');
  static final _compoundDirection = RegExp(r'\b(north|south) (east|west)\b');
  static final _ordinal = RegExp(r'^([0-9]+)(?:st|nd|rd|th)$');
  static final _plusFour = RegExp(r'\b([0-9]{5})-[0-9]{4}\b');
  static final _washington = RegExp(r'\bwashington\b');

  static const _districtAliases = {
    'ud',
    'u d',
    'udistrict',
    'u district',
    'u district station',
    'university district',
    'university district station',
  };

  static const _abbreviations = {
    'avenue': 'ave',
    'boulevard': 'blvd',
    'circle': 'cir',
    'court': 'ct',
    'drive': 'dr',
    'east': 'e',
    'eighth': '8',
    'eleventh': '11',
    'fifth': '5',
    'first': '1',
    'fourth': '4',
    'highway': 'hwy',
    'lane': 'ln',
    'north': 'n',
    'northeast': 'ne',
    'northwest': 'nw',
    'ninth': '9',
    'parkway': 'pkwy',
    'place': 'pl',
    'road': 'rd',
    'second': '2',
    'seventh': '7',
    'sixth': '6',
    'south': 's',
    'southeast': 'se',
    'southwest': 'sw',
    'street': 'st',
    'tenth': '10',
    'terrace': 'ter',
    'trail': 'trl',
    'third': '3',
    'twelfth': '12',
    'west': 'w',
  };
}
