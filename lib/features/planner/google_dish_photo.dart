import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/live/place_photo_provider.dart';
import '../../domain/trip.dart';
import 'planner_links.dart';

class DishPhotoSelection {
  const DishPhotoSelection(this.attributions, this.media);

  final List<PhotoAttribution> attributions;
  final Uri media;
}

class GoogleDishPhotoPicker extends StatefulWidget {
  const GoogleDishPhotoPicker({
    super.key,
    required this.restaurant,
    required this.provider,
  });

  final Restaurant restaurant;
  final PlacePhotoProvider provider;

  @override
  State<GoogleDishPhotoPicker> createState() => _GoogleDishPhotoPickerState();
}

class _GoogleDishPhotoPickerState extends State<GoogleDishPhotoPicker> {
  List<PlacePhoto> photos = const [];
  int index = 0;
  Future<Uri>? media;
  String? error;
  bool loading = true;
  bool imageReady = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final options = await widget.provider.fetch(widget.restaurant);
      if (!mounted) return;
      setState(() {
        loading = false;
        photos = options;
        if (photos.isNotEmpty) media = widget.provider.media(photos.first);
      });
    } on Exception catch (exception) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = exception is PlacePhotoException
            ? exception.message
            : 'Could not load Google Maps photos. Try again.';
      });
    }
  }

  void _showPhoto(int position) {
    setState(() {
      index = position;
      imageReady = false;
      media = widget.provider.media(photos[position]);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Choose a dish photo')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Text(
                widget.restaurant.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              if (loading)
                const LinearProgressIndicator()
              else if (photos.isEmpty)
                Text(error ?? 'Google Maps has no photos for this restaurant.')
              else ...[
                const Text('Choose a clear photo that shows the food.'),
                const SizedBox(height: 12),
                _photoPage(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: index > 0
                            ? () => _showPhoto(index - 1)
                            : null,
                        child: const Text('Previous'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: index + 1 < photos.length
                            ? () => _showPhoto(index + 1)
                            : null,
                        child: const Text('Next'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Center(child: Text('Photo ${index + 1} of ${photos.length}')),
              ],
              if (restaurantMapsListing(widget.restaurant)
                  case final listing?) ...[
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () => openExternal(context, listing),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Photos in Google Maps'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  Widget _photoPage() {
    final photo = photos[index];
    final page = index;
    return FutureBuilder<Uri>(
      future: media,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 30),
            child: LinearProgressIndicator(),
          );
        }
        final uri = snapshot.data;
        if (uri == null) {
          return const Text(
            'This photo is unavailable. You can try another one.',
          );
        }
        final selection = DishPhotoSelection(photo.attributions, uri);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1.4,
              child: GoogleDishImage(
                key: ValueKey(uri),
                uri: uri,
                onReady: () {
                  if (mounted && index == page && !imageReady) {
                    setState(() => imageReady = true);
                  }
                },
              ),
            ),
            GoogleDishPhotoCredits(attributions: photo.attributions),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: imageReady
                  ? () => Navigator.pop(context, selection)
                  : null,
              child: const Text('Use this photo'),
            ),
          ],
        );
      },
    );
  }
}

class GoogleDishImage extends StatefulWidget {
  const GoogleDishImage({super.key, required this.uri, this.onReady});

  final Uri uri;
  final VoidCallback? onReady;

  @override
  State<GoogleDishImage> createState() => _GoogleDishImageState();
}

class _GoogleDishImageState extends State<GoogleDishImage> {
  late NetworkImage image = _photoImage(widget.uri);
  bool notified = false;

  NetworkImage _photoImage(Uri uri) => NetworkImage(
    uri.toString(),
    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
  );

  @override
  void didUpdateWidget(covariant GoogleDishImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri == widget.uri) return;
    unawaited(image.evict());
    image = _photoImage(widget.uri);
    notified = false;
  }

  @override
  void dispose() {
    unawaited(image.evict());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: mint,
    child: Image(
      image: image,
      fit: BoxFit.contain,
      semanticLabel: 'Restaurant photo from Google Maps',
      frameBuilder: (context, child, frame, synchronouslyLoaded) {
        if (frame == null && !synchronouslyLoaded) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!notified && widget.onReady != null) {
          notified = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) widget.onReady?.call();
          });
        }
        return child;
      },
      errorBuilder: (context, error, stack) => const Center(
        child: Text('Photo unavailable', textAlign: TextAlign.center),
      ),
    ),
  );
}

class GoogleDishPhotoCredits extends StatelessWidget {
  const GoogleDishPhotoCredits({super.key, required this.attributions});

  final List<PhotoAttribution> attributions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 5),
          child: Image.asset(
            'assets/images/google_maps_attribution.png',
            height: 16,
            semanticLabel: 'Google Maps',
          ),
        ),
        for (final author in attributions)
          if (author.uri case final url?)
            Semantics(
              link: true,
              child: InkWell(
                onTap: () => openExternal(context, url),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    author.displayName,
                    style: const TextStyle(
                      fontSize: 12,
                      color: teal,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            )
          else
            Text(
              author.displayName,
              style: const TextStyle(fontSize: 12, color: ink),
            ),
      ],
    ),
  );
}
