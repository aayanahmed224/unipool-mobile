import 'package:latlong2/latlong.dart';

/// Pickup / drop-off points used in the Offer Ride form, Route Search and maps.
/// Coordinates: OpenStreetMap (Nominatim). Naye areas yahan add karein.
const Map<String, LatLng> campusPlaces = {
  'COMSATS Wah Campus': LatLng(33.7439, 72.7866),
  'Wah Cantt': LatLng(33.7582, 72.7930),
  'Lalazar, Wah': LatLng(33.7936, 72.7193),
  'New City Phase 2': LatLng(33.7562, 72.7418),
  'Taxila': LatLng(33.7423, 72.8145),
  'Hassan Abdal': LatLng(33.8268, 72.6991),
  'Rawalpindi': LatLng(33.5915, 73.0537),
  'Islamabad': LatLng(33.6938, 73.0652),
};

final List<String> campusLocations = campusPlaces.keys.toList();

const String campusLocation = 'COMSATS Wah Campus';

/// Place ke naam se coordinates. Purane rides ke naam thode alag hain
/// ("NewCity", "COMSATS Wah"), isliye spaces hata kar milate hain.
LatLng? coordsFor(String name) {
  String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final n = norm(name);
  if (n.isEmpty) return null;
  for (final e in campusPlaces.entries) {
    final k = norm(e.key);
    if (k == n || k.startsWith(n) || n.startsWith(k) || k.contains(n)) {
      return e.value;
    }
  }
  return null;
}
