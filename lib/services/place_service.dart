import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// A chosen point on the map with a readable name.
class Place {
  final String name;
  final LatLng point;

  const Place(this.name, this.point);

  double get lat => point.latitude;
  double get lng => point.longitude;
}

/// Place search and address lookup using OpenStreetMap Nominatim (free).
/// Nominatim policy: max ~1 request/second and a real User-Agent, so calls
/// are spaced out here and the UI debounces typing.
class PlaceService {
  static const _host = 'nominatim.openstreetmap.org';
  static const _headers = {
    'User-Agent': 'UniPool-student-project/1.0 (Flutter)',
    'Accept-Language': 'en',
  };
  static DateTime _lastCall = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<void> _respectRateLimit() async {
    final wait =
        const Duration(milliseconds: 1100) -
        DateTime.now().difference(_lastCall);
    if (wait > Duration.zero) await Future.delayed(wait);
    _lastCall = DateTime.now();
  }

  /// Search places in Pakistan, e.g. "F-10 Islamabad", "Saddar Rawalpindi".
  static Future<List<Place>> search(String query, {LatLng? near}) async {
    final q = query.trim();
    if (q.length < 3) return const [];
    await _respectRateLimit();
    final params = {
      'q': q,
      'format': 'jsonv2',
      'limit': '8',
      'countrycodes': 'pk',
    };
    if (near != null) {
      // Pas wale nataij pehle (sirf preference, pabandi nahi)
      const d = 0.6;
      params['viewbox'] =
          '${near.longitude - d},${near.latitude + d},${near.longitude + d},${near.latitude - d}';
    }
    final res = await http
        .get(Uri.https(_host, '/search', params), headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return const [];
    final list = jsonDecode(res.body) as List<dynamic>;
    return [
      for (final m in list.cast<Map<String, dynamic>>())
        Place(
          _shortName(m['display_name'] as String? ?? q),
          LatLng(double.parse('${m['lat']}'), double.parse('${m['lon']}')),
        ),
    ];
  }

  /// Point -> short readable name ("Jinnah Avenue, Wah Cantt").
  static Future<String> nameFor(LatLng p) async {
    await _respectRateLimit();
    try {
      final res = await http
          .get(
            Uri.https(_host, '/reverse', {
              'lat': '${p.latitude}',
              'lon': '${p.longitude}',
              'format': 'jsonv2',
              'zoom': '17',
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final m = jsonDecode(res.body) as Map<String, dynamic>;
        final name = m['display_name'] as String?;
        if (name != null) return _shortName(name);
      }
    } catch (_) {}
    return '${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)}';
  }

  /// "House 5, Street 2, F-10/2, Islamabad, Islamabad Capital Territory,
  /// 44000, Pakistan" -> "Street 2, F-10/2, Islamabad"
  static String _shortName(String full) {
    final parts = full
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && s != 'Pakistan')
        .where((s) => !RegExp(r'^\d{5}$').hasMatch(s)) // postal code
        .toList();
    return parts.take(3).join(', ');
  }

  /// Phone ki current location (ijazat maang kar). null agar na mil sake.
  static Future<LatLng?> currentLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return LatLng(pos.latitude, pos.longitude);
  }

  /// Do points ke beech doori km mein.
  static double km(LatLng a, LatLng b) =>
      const Distance().as(LengthUnit.Meter, a, b) / 1000;
}
