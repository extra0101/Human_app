typedef SeattleDishPhoto = ({
  String asset,
  String credit,
  String source,
  bool example,
  bool categoryDefault,
});

SeattleDishPhoto seattleDishPhoto(
  String venueId,
  String? cuisine, {
  String amenity = 'restaurant',
}) {
  if (_venuePhotos[venueId] case final photo?) {
    return _photo(photo, example: false);
  }
  if (_venueCuisineExamples[venueId] case final photo?) {
    return _photo(photo, example: true);
  }
  final tags = (cuisine ?? '')
      .toLowerCase()
      .split(';')
      .map((tag) => tag.trim())
      .toSet();
  for (final entry in _cuisineExamples.entries) {
    if (tags.contains(entry.key)) return _photo(entry.value, example: true);
  }
  return categoryDishPhoto(amenity);
}

SeattleDishPhoto categoryDishPhoto(String amenity) => _photo(
  switch (amenity.trim().toLowerCase()) {
    'cafe' => 'coffee',
    'fast_food' => 'burger',
    _ => 'salad',
  },
  example: true,
  categoryDefault: true,
);

SeattleDishPhoto _photo(
  String key, {
  required bool example,
  bool categoryDefault = false,
}) {
  final (asset, credit, source) = _images[key]!;
  return (
    asset: asset,
    credit: credit,
    source: source,
    example: example,
    categoryDefault: categoryDefault,
  );
}

// OSM feature IDs distinguish branches with the same name.
const _venuePhotos = {
  'node:2397460944': 'lowells',
  'node:2419110862': 'serious_pie',
  'node:2400860422': 'toulouse_petit',
};

// The venue menus identify these specialties.
const _venueCuisineExamples = {
  'node:5908595013': 'teriyaki',
  'node:1411675303': 'lanzhou',
  'node:1411669004': 'mediterranean',
  'node:1411675169': 'ramen',
};

// Prefer specific dish tags to broader cuisine tags.
const _cuisineExamples = {
  'teriyaki': 'teriyaki',
  'ramen': 'ramen',
  'sushi': 'sushi',
  'dumplings': 'dumplings',
  'taiwanese': 'dumplings',
  'noodle': 'noodles',
  'chinese': 'noodles',
  'falafel': 'mediterranean',
  'lebanese': 'mediterranean',
  'mediterranean': 'mediterranean',
  'thai': 'thai',
  'vietnamese': 'vietnamese',
  'pizza': 'pizza',
  'mexican': 'mexican',
  'tacos': 'mexican',
  'burger': 'burger',
  'indian': 'indian',
  'korean': 'korean',
  'fish_and_chips': 'fish',
  'salad': 'salad',
  'sandwich': 'sandwich',
  'pasta': 'pasta',
  'italian': 'pasta',
  'bubble_tea': 'bubble_tea',
  'donut': 'donut',
  'doughnut': 'donut',
  'coffee_shop': 'coffee',
  'coffee': 'coffee',
};

const _images = {
  'lowells': (
    "assets/meal_photos/lowells.jpg",
    "Ruth Hartnup · CC BY 2.0",
    "https://commons.wikimedia.org/wiki/File:Breakfast_tacos_at_Lowell%27s_(17072537858).jpg",
  ),
  'serious_pie': (
    "assets/meal_photos/serious_pie.jpg",
    "Kevin Anderson · CC BY-SA 2.0",
    "https://commons.wikimedia.org/wiki/File:Pizza_at_Serious_Pie_in_Seattle_(3997069580).jpg",
  ),
  'toulouse_petit': (
    "assets/meal_photos/toulouse_petit.jpg",
    "Ruth Hartnup · CC BY 2.0",
    "https://commons.wikimedia.org/wiki/File:Duck_confit_breakfast_at_Toulouse_Petit_restaurant.jpg",
  ),
  'teriyaki': (
    "assets/meal_photos/teriyaki.jpg",
    "Fastily · CC BY-SA 4.0",
    "https://commons.wikimedia.org/wiki/File:Chicken_Teriyaki,_Gyoza,_Salad,_and_Rice_1_2016-10-26.jpg",
  ),
  'noodles': (
    "assets/meal_photos/noodles.jpg",
    "SqueakyMarmot · CC BY 2.0",
    "https://commons.wikimedia.org/wiki/File:Chow_mein_by_SqueakyMarmot_in_Vancouver,_Canada.jpg",
  ),
  'mediterranean': (
    "assets/meal_photos/mediterranean.jpg",
    "Contrapunctus-1 · CC0",
    "https://commons.wikimedia.org/wiki/File:Falafel_platter_at_Caffe_Tonino,_Connaught_Place,_Delhi,_India.jpg",
  ),
  'thai': (
    "assets/meal_photos/thai.jpg",
    "Index Librorum Permissorum · CC0",
    "https://commons.wikimedia.org/wiki/File:Pad_Thai_2018-04-19.jpg",
  ),
  'vietnamese': (
    "assets/meal_photos/vietnamese.jpg",
    "Pannet · CC BY 4.0",
    "https://commons.wikimedia.org/wiki/File:Noodle_soup_beef_Pho.jpg",
  ),
  'pizza': (
    "assets/meal_photos/pizza.jpg",
    "Kos88 · CC BY-SA 4.0",
    "https://commons.wikimedia.org/wiki/File:Pizza_Margherita_in_Naples_2015.JPG",
  ),
  'mexican': (
    "assets/meal_photos/mexican.jpg",
    "Jj saezdeo · CC BY-SA 4.0",
    "https://commons.wikimedia.org/wiki/File:Carnitas_tacos.jpg",
  ),
  'burger': (
    "assets/meal_photos/burger.jpg",
    "Len Rizzi, reprocessed by Off-shell · Public domain",
    "https://commons.wikimedia.org/wiki/File:Hamburger_(black_bg).jpg",
  ),
  'coffee': (
    "assets/meal_photos/coffee.jpg",
    "Jonathan McIntosh · CC BY-SA 4.0",
    "https://commons.wikimedia.org/wiki/File:Cappuccino_at_Sightglass_Coffee.jpg",
  ),
  'donut': (
    "assets/meal_photos/donut.jpg",
    "Evan-Amos · Public domain",
    "https://commons.wikimedia.org/wiki/File:Glazed-Donut.jpg",
  ),
  'korean': (
    "assets/meal_photos/korean.jpg",
    "Sous Chef · CC BY 2.0",
    "https://commons.wikimedia.org/wiki/File:Dolsot-bibimbap.jpg",
  ),
  'bubble_tea': (
    "assets/meal_photos/bubble_tea.png",
    "Howief · CC BY-SA 3.0",
    "https://commons.wikimedia.org/wiki/File:Bubble_Tea.png",
  ),
  'indian': (
    "assets/images/india_taste.jpg",
    "Dheerajk88 · CC BY-SA 4.0",
    "https://commons.wikimedia.org/wiki/File:Chole_Bhature_from_Nagpur.JPG",
  ),
  'sandwich': (
    "assets/meal_photos/sandwich.jpg",
    "Renee Comet (Photographer) · Public domain",
    "https://commons.wikimedia.org/wiki/File:Sandwich_(1).jpg",
  ),
  'ramen': (
    "assets/meal_photos/ramen.jpg",
    "Guilhem Vellut · CC BY 2.0",
    "https://commons.wikimedia.org/wiki/File:Shoyu_Ramen.jpg",
  ),
  'sushi': (
    "assets/meal_photos/sushi.jpg",
    "Joli Rumi · CC BY-SA 4.0",
    "https://commons.wikimedia.org/wiki/File:Sushi_platter,_Nikko,_Japan.jpg",
  ),
  'pasta': (
    "assets/meal_photos/pasta.jpg",
    "jaycross, retouched by AlMare · CC BY 2.0",
    "https://commons.wikimedia.org/wiki/File:Spaghetti_alle_vongole.jpg",
  ),
  'dumplings': (
    "assets/meal_photos/dumplings.jpg",
    "Darrylsnow · CC BY-SA 4.0",
    "https://commons.wikimedia.org/wiki/File:Xiaolongbao-breakfast.jpg",
  ),
  'salad': (
    "assets/meal_photos/salad.jpg",
    "MaiDenzel · CC BY-SA 4.0",
    "https://commons.wikimedia.org/wiki/File:Garden_salad.jpg",
  ),
  'fish': (
    "assets/meal_photos/fish.jpg",
    "Andrew Dunn · CC BY-SA 2.0",
    "https://commons.wikimedia.org/wiki/File:Fish_and_chips.jpg",
  ),
  'lanzhou': (
    "assets/meal_photos/lanzhou.jpg",
    "Jiaqian AirplaneFan · CC BY 3.0",
    "https://commons.wikimedia.org/wiki/File:Lanzhou_beef_noodles_soup_-_panoramio.jpg",
  ),
};
