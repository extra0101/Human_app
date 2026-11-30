import '../../domain/trip.dart';
import 'scheduled_network.dart';

class SeattleLocation {
  const SeattleLocation({
    required this.id,
    required this.name,
    required this.location,
    required this.isAddress,
    this.isTransitStop = false,
    this.secondaryText,
  });

  final String id;
  final String name;
  final GeoPoint location;
  final bool isAddress;
  final bool isTransitStop;
  final String? secondaryText;
}

class SeattleAddressSearch {
  SeattleAddressSearch._(this._network, this._byHouse, this._venues);

  static const assetPath = 'assets/service/seattle_addresses.json.gz';

  factory SeattleAddressSearch.fromJson(
    Map<String, dynamic> json, {
    required SeattleScheduledNetwork network,
    Iterable<SeattleLocation> places = const [],
  }) {
    final byHouse = <String, List<List<dynamic>>>{};
    for (final row in json['addresses'] as List? ?? const []) {
      if (row is! List || row.length < 5 || row[0] is! String) continue;
      final street = row[0] as String;
      final house = _houseNumber(street);
      if (house != null) (byHouse[house] ??= []).add(row);
    }
    return SeattleAddressSearch._(network, byHouse, List.of(places));
  }

  final SeattleScheduledNetwork _network;
  final Map<String, List<List<dynamic>>> _byHouse;
  final List<SeattleLocation> _venues;
  late final _namedPlaces = [
    for (final (name, address, aliases) in _landmarks)
      if (_landmarkAt(name, address) case final place?)
        (place, [_nameKey(name), ...aliases.map(_nameKey)]),
    for (final place in _venues) (place, [_nameKey(place.name)]),
  ];
  late final _stationAliases = {
    for (final (name, stopName, aliases) in _stationShortcuts)
      if (_network.findStops(stopName, limit: 1).firstOrNull case final stop?)
        for (final alias in aliases)
          _nameKey(alias): _fromStop(stop, label: name),
  };

  List<SeattleLocation> search(String query, {int limit = 8}) {
    final typed = query.trim();
    if (typed.isEmpty || typed.length > 180 || limit <= 0) return const [];
    final house = _houseNumber(typed);
    if (house != null) {
      final addresses = _searchAddresses(typed, house, limit);
      if (addresses.isNotEmpty) return addresses;
    }

    final normalized = _nameKey(typed);
    final campusQuery = _campusQueries.contains(normalized);
    final needle = campusQuery ? 'uw' : normalized;
    if (needle.isEmpty) return const [];
    final station = _stationAliases[needle];
    if (!campusQuery && station != null) return [station];

    final exact = <SeattleLocation>[];
    final prefix = <SeattleLocation>[];
    final contains = <SeattleLocation>[];
    for (final (place, keys) in _namedPlaces) {
      if (keys.contains(needle)) {
        exact.add(place);
      } else if (keys.any((key) => key.startsWith(needle))) {
        prefix.add(place);
      } else if (keys.any((key) => key.contains(' $needle'))) {
        contains.add(place);
      }
    }
    if (!campusQuery && exact.isNotEmpty) return exact.take(limit).toList();

    final stops = _network.findStops(typed, limit: limit).map(_fromStop);
    final seen = <String>{};
    return [
      for (final place in [
        ?station,
        ...exact,
        ...prefix,
        ...stops,
        ...contains,
      ])
        if (seen.add(place.id)) place,
    ].take(limit).toList();
  }

  SeattleLocation? _landmarkAt(String name, String address) {
    final house = _houseNumber(address);
    if (house == null) return null;
    final result = _searchAddresses(address, house, 1).firstOrNull;
    if (result == null) return null;
    return SeattleLocation(
      id: 'landmark:${_nameKey(name).replaceAll(' ', '-')}',
      name: name,
      location: result.location,
      isAddress: false,
      secondaryText: result.name,
    );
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
        isTransitStop: true,
      );

  static String? _houseNumber(String text) =>
      _housePattern.firstMatch(text)?.group(1)?.toLowerCase();

  static String _words(String value) =>
      value.toLowerCase().replaceAll(_separators, ' ').trim();

  static String _nameKey(String value) => _words(
    value.toLowerCase().replaceAllMapped(
      _accentPattern,
      (match) => _accents[match[0]]!,
    ),
  );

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

  static const _campusQueries = {
    'uw',
    'u w',
    'uw campus',
    'university of washington',
    'univ of washington',
  };

  static const _stationShortcuts = [
    (
      'U District Station',
      'U District',
      [
        'ud',
        'u d',
        'udistrict',
        'u district',
        'u district station',
        'university district',
        'university district station',
      ],
    ),
    (
      'University of Washington Station',
      'University of Washington',
      [
        'uw',
        'u w',
        'uw station',
        'university of washington',
        'university of washington station',
        'univ of washington',
      ],
    ),
    (
      'SeaTac/Airport Station',
      'SeaTac Airport',
      [
        'sea',
        's e a',
        'sea tac',
        'seatac',
        'sea tac airport',
        'seatac airport',
        'sea tac airport station',
        'seatac airport station',
        'seattle airport',
        'seattle tacoma airport',
        'seattle tacoma international airport',
      ],
    ),
  ];

  // The public destinations use official visitor addresses and the existing
  // address index for coordinates. Station aliases use the transit feed.
  static const _landmarks = [
    // https://gohuskies.com/sports/2017/7/28/facility-rental-club-husky
    (
      'Husky Stadium',
      '3800 Montlake Blvd NE, Seattle WA 98195',
      ['uw stadium', 'uw husky stadium', 'university of washington stadium'],
    ),
    // https://www.me.washington.edu/about/contact
    (
      'Mechanical Engineering Building',
      '3900 E Stevens Way NE, Seattle WA 98195',
      [
        'meb',
        'uw meb',
        'mechanical building',
        'mechanical buiding',
        'uw mechanical building',
        'uw mechanical buiding',
        'uw mechanical engineering building',
        'uw mechanical engineering buiding',
        'mechanical engineering buiding',
      ],
    ),
    // https://www.spaceneedle.com/plan-your-visit
    (
      'Space Needle',
      '400 Broad St, Seattle WA 98109',
      ['spaceneedle', 'seattle space needle'],
    ),
    // https://www.pikeplacemarket.org/parking-directions/
    (
      'Pike Place Market',
      '85 Pike St, Seattle WA 98101',
      ['pike place', 'pike market', 'pike street market'],
    ),
    // https://www.seattlecenter.com/about/faqs
    ('Seattle Center', '305 Harrison St, Seattle WA 98109', ['seattle centre']),
    // https://www.spl.org/hours-and-locations/central-library
    (
      'Seattle Central Library',
      '1000 4th Ave, Seattle WA 98104',
      ['central library', 'seattle public library'],
    ),
    // https://www.seattleaquarium.org/visit/plan-your-visit/
    ('Seattle Aquarium', '1483 Alaskan Way, Seattle WA 98101', ['aquarium']),
    // https://www.mopop.org/about
    (
      'Museum of Pop Culture',
      '325 5th Ave N, Seattle WA 98109',
      ['mopop', 'museum of pop culture seattle'],
    ),
    // https://climatepledgearena.com/transportation/
    (
      'Climate Pledge Arena',
      '334 1st Ave N, Seattle WA 98109',
      ['climate pledge'],
    ),
  ];

  static final _accentPattern = RegExp('[${_accents.keys.join()}]');
  static const _accents = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ä': 'a',
    'ã': 'a',
    'å': 'a',
    'ç': 'c',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'ö': 'o',
    'õ': 'o',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ÿ': 'y',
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
