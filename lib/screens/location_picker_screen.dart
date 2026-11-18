import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import '../data/locations.dart';
import '../services/place_service.dart';
import '../theme.dart';

/// Opens the full-screen picker and returns the chosen [Place] (or null).
Future<Place?> pickLocation(
  BuildContext context, {
  required String title,
  required bool isPickup,
  Place? initial,
}) {
  return Navigator.push<Place>(
    context,
    MaterialPageRoute(
      builder: (_) => LocationPickerScreen(
        title: title,
        isPickup: isPickup,
        initial: initial,
      ),
    ),
  );
}

/// Move the map under a fixed centre pin, or search, to choose a place.
class LocationPickerScreen extends StatefulWidget {
  final String title;
  final bool isPickup;
  final Place? initial;

  const LocationPickerScreen({
    super.key,
    required this.title,
    required this.isPickup,
    this.initial,
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final _map = MapController();
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();

  late LatLng _center = widget.initial?.point ?? campusPlaces[campusLocation]!;
  late String? _name = widget.initial?.name;
  bool _resolving = false;

  Timer? _moveDebounce;
  Timer? _searchDebounce;
  List<Place> _results = const [];
  bool _searching = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    if (_name == null) _resolveName();
  }

  @override
  void dispose() {
    _moveDebounce?.cancel();
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onMapMoved(MapCamera camera, bool hasGesture) {
    _center = camera.center;
    if (!hasGesture) return;
    setState(() {
      _resolving = true;
      _name = null;
    });
    _moveDebounce?.cancel();
    _moveDebounce = Timer(const Duration(milliseconds: 700), _resolveName);
  }

  Future<void> _resolveName() async {
    setState(() => _resolving = true);
    final point = _center;
    final name = await PlaceService.nameFor(point);
    if (!mounted || point != _center) return; // map phir hil gaya
    setState(() {
      _name = name;
      _resolving = false;
    });
  }

  void _onSearchChanged(String q) {
    _searchDebounce?.cancel();
    if (q.trim().length < 3) {
      setState(() {
        _results = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _searchDebounce = Timer(const Duration(milliseconds: 700), () async {
      List<Place> found = const [];
      try {
        found = await PlaceService.search(q, near: _center);
      } catch (_) {}
      if (!mounted || _searchCtrl.text != q) return;
      setState(() {
        _results = found;
        _searching = false;
      });
    });
  }

  void _goTo(Place p) {
    _searchFocus.unfocus();
    _map.move(p.point, 16);
    setState(() {
      _center = p.point;
      _name = p.name;
      _resolving = false;
      _results = const [];
      _searchCtrl.clear();
    });
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    LatLng? here;
    try {
      here = await PlaceService.currentLocation();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _locating = false);
    if (here == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Location is off or not allowed. Turn it on, or move the map.',
          ),
        ),
      );
      return;
    }
    _map.move(here, 17);
    _center = here;
    _resolveName();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final pinColor = widget.isPickup ? AppColors.pine : AppColors.signal;

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: widget.initial == null ? 13 : 16,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onPositionChanged: _onMapMoved,
              onTap: (_, _) => _searchFocus.unfocus(),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.unipool',
              ),
              const SimpleAttributionWidget(
                source: Text('OpenStreetMap contributors'),
              ),
            ],
          ),

          // Fixed centre pin: its tip marks the chosen point
          IgnorePointer(
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -24),
                child: widget.isPickup
                    ? Container(
                        width: 30,
                        height: 30,
                        margin: const EdgeInsets.only(top: 18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: pinColor, width: 8),
                          boxShadow: const [
                            BoxShadow(color: Colors.black38, blurRadius: 6),
                          ],
                        ),
                      )
                    : Icon(
                        Icons.location_on,
                        size: 52,
                        color: pinColor,
                        shadows: const [
                          Shadow(color: Colors.black38, blurRadius: 6),
                        ],
                      ),
              ),
            ),
          ),

          // Top: back, title, search, results / quick picks
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    elevation: 4,
                    shadowColor: Colors.black26,
                    borderRadius: BorderRadius.circular(16),
                    color: Colors.white,
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back',
                          icon: const Icon(Icons.arrow_back),
                          onPressed: () => Navigator.pop(context),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            focusNode: _searchFocus,
                            onChanged: _onSearchChanged,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: 'Search ${widget.title.toLowerCase()}',
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        if (_searching)
                          const Padding(
                            padding: EdgeInsets.all(14),
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        else if (_searchCtrl.text.isNotEmpty)
                          IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _searchCtrl.clear();
                              _onSearchChanged('');
                            },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_results.isNotEmpty)
                    _ResultsCard(results: _results, onPick: _goTo)
                  else if (_searchCtrl.text.trim().length >= 3 && !_searching)
                    const _NoResults()
                  else
                    _QuickPicks(onPick: _goTo),
                ],
              ),
            ),
          ),

          // Bottom: my location + chosen address + confirm
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'my-location',
                      tooltip: 'Use my location',
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.pine,
                      onPressed: _locating ? null : _useMyLocation,
                      child: _locating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location),
                    ),
                    const SizedBox(height: 10),
                    Material(
                      elevation: 6,
                      shadowColor: Colors.black26,
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(widget.title, style: text.bodyMedium),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  widget.isPickup
                                      ? Icons.trip_origin
                                      : Icons.location_on,
                                  color: pinColor,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _resolving || _name == null
                                        ? 'Finding address…'
                                        : _name!,
                                    style: text.titleMedium,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: _resolving || _name == null
                                  ? null
                                  : () => Navigator.pop(
                                      context,
                                      Place(_name!, _center),
                                    ),
                              child: Text(
                                'Confirm ${widget.title.toLowerCase()}',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultsCard extends StatelessWidget {
  final List<Place> results;
  final ValueChanged<Place> onPick;

  const _ResultsCard({required this.results, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 4,
      shadowColor: Colors.black26,
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: results.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) => ListTile(
            leading: const Icon(Icons.place_outlined, color: AppColors.pine),
            title: Text(results[i].name),
            onTap: () => onPick(results[i]),
          ),
        ),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: const Padding(
        padding: EdgeInsets.all(14),
        child: Text('No places found. Try a nearby area or move the map.'),
      ),
    );
  }
}

/// Popular places as chips (UniPool started around COMSATS Wah).
class _QuickPicks extends StatelessWidget {
  final ValueChanged<Place> onPick;

  const _QuickPicks({required this.onPick});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final e in campusPlaces.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                label: Text(
                  e.key,
                  style: GoogleFonts.barlow(fontWeight: FontWeight.w600),
                ),
                backgroundColor: Colors.white,
                side: const BorderSide(color: AppColors.line),
                elevation: 2,
                shadowColor: Colors.black26,
                onPressed: () => onPick(Place(e.key, e.value)),
              ),
            ),
        ],
      ),
    );
  }
}
