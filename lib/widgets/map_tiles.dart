import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../theme.dart';

/// Map ki tiles (OpenStreetMap). flutter_map tiles phone par cache karta
/// hai, is liye doosri dafa map foran khulta hai. Dark mode mein tiles gehri
/// kar di jaati hain.
class MapTiles extends StatelessWidget {
  const MapTiles({super.key});

  @override
  Widget build(BuildContext context) {
    return TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.example.unipool',
      tileBuilder: AppColors.dark ? darkModeTileBuilder : null,
      // Pehle se aas paas ki tiles tayyar rakho (pan karte waqt khaali na lage)
      panBuffer: 1,
      keepBuffer: 4,
      tileDisplay: const TileDisplay.fadeIn(
        duration: Duration(milliseconds: 150),
      ),
      maxNativeZoom: 19,
    );
  }
}

/// Map ke kone mein credit (zaroori)
class MapCredit extends StatelessWidget {
  const MapCredit({super.key});

  @override
  Widget build(BuildContext context) => const SimpleAttributionWidget(
    source: Text('OpenStreetMap contributors'),
  );
}
