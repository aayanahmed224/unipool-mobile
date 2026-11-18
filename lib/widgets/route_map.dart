import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/locations.dart';
import '../theme.dart';
import '../user_data.dart';

/// OpenStreetMap with one line per ride: start dot -> destination pin.
/// Lines are straight (not the road route).
class RouteMap extends StatelessWidget {
  final List<RidePool> rides;
  final bool interactive;

  const RouteMap({super.key, required this.rides, this.interactive = false});

  @override
  Widget build(BuildContext context) {
    final lines = <(LatLng, LatLng)>[];
    for (final r in rides) {
      final a = r.start;
      final b = r.end;
      if (a != null && b != null) lines.add((a, b));
    }

    // Koi ride na ho to default jagah (COMSATS Wah) dikhao
    final fallback = campusPlaces[campusLocation]!;
    final points = <LatLng>{
      for (final l in lines) ...[l.$1, l.$2],
    }.toList();
    if (points.isEmpty) points.add(fallback);

    final starts = {for (final l in lines) l.$1};
    final ends = {for (final l in lines) l.$2};

    // Widget ke asal size se zoom nikalte hain taake saare points nazar aayen
    return LayoutBuilder(
      builder: (context, size) {
        final (center, zoom) = _fit(points, size.biggest, padding: 44);
        return _buildMap(
          MapOptions(
            initialCenter: center,
            initialZoom: zoom,
            interactionOptions: _interaction,
          ),
          lines,
          starts,
          ends,
        );
      },
    );
  }

  Widget _buildMap(
    MapOptions options,
    List<(LatLng, LatLng)> lines,
    Set<LatLng> starts,
    Set<LatLng> ends,
  ) {
    return FlutterMap(
      // Points badlen (rides load hon) to map naye zoom ke saath dobara bane
      key: ValueKey(Object.hashAll([...starts, ...ends])),
      options: options,
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.unipool',
        ),
        PolylineLayer(
          polylines: [
            for (final l in lines)
              Polyline(
                points: [l.$1, l.$2],
                color: AppColors.pine,
                strokeWidth: 5,
                borderColor: Colors.white,
                borderStrokeWidth: 2,
              ),
          ],
        ),
        MarkerLayer(
          markers: [
            for (final p in starts)
              Marker(point: p, width: 22, height: 22, child: const _StartDot()),
            for (final p in ends)
              Marker(
                point: p,
                width: 40,
                height: 40,
                alignment: Alignment.topCenter,
                child: const Icon(
                  Icons.location_on,
                  color: AppColors.signal,
                  size: 40,
                  shadows: [Shadow(color: Colors.black26, blurRadius: 4)],
                ),
              ),
          ],
        ),
        const SimpleAttributionWidget(
          source: Text('OpenStreetMap contributors'),
        ),
      ],
    );
  }

  /// Center + zoom jisme saare points [size] ke andar aa jayen (Web Mercator).
  static (LatLng, double) _fit(
    List<LatLng> pts,
    Size size, {
    double padding = 40,
  }) {
    if (pts.length < 2 || size.width <= 0 || size.height <= 0) {
      return (pts.first, 13);
    }
    double mercY(double lat) {
      final s = math.sin(lat * math.pi / 180);
      return 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi);
    }

    final lats = pts.map((p) => p.latitude);
    final lngs = pts.map((p) => p.longitude);
    final minLat = lats.reduce(math.min), maxLat = lats.reduce(math.max);
    final minLng = lngs.reduce(math.min), maxLng = lngs.reduce(math.max);

    final dx = (maxLng - minLng) / 360; // world fraction
    final dy = (mercY(minLat) - mercY(maxLat)).abs();
    final w = math.max(size.width - 2 * padding, 40.0);
    final h = math.max(size.height - 2 * padding, 40.0);

    double zoomFor(double frac, double px) =>
        frac <= 0 ? 16 : math.log(px / (256 * frac)) / math.ln2;
    final zoom = math.min(zoomFor(dx, w), zoomFor(dy, h)).clamp(3.0, 15.0);

    return (LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2), zoom);
  }

  InteractionOptions get _interaction => InteractionOptions(
    flags: interactive
        ? InteractiveFlag.all & ~InteractiveFlag.rotate
        : InteractiveFlag.none,
  );
}

class _StartDot extends StatelessWidget {
  const _StartDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.pine, width: 5),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
      ),
    );
  }
}
