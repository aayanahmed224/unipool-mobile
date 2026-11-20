import 'package:flutter/material.dart';

import '../services/admin_service.dart';
import '../services/auth_service.dart';
import '../services/place_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/place_field.dart';
import '../widgets/ride_ticket.dart';
import '../widgets/state_views.dart';

/// Route Search: choose pickup and/or drop-off on the map and see rides that
/// start and end nearby, closest first. Results update live.
class SearchTab extends StatefulWidget {
  final AppUser user;
  final Stream<List<RidePool>> rides;
  final Set<String> bookedRideIds;

  const SearchTab({
    super.key,
    required this.user,
    required this.rides,
    required this.bookedRideIds,
  });

  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  Place? _from; // null = anywhere
  Place? _to;
  double _radiusKm = 5;
  DateTime? _day; // null = koi bhi din
  String? _vtype; // null = bike ya car, 'bike', 'car'

  bool _sameDay(DateTime? a, DateTime b) =>
      a != null && a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (d != null) setState(() => _day = d);
  }

  static const _radii = [2.0, 5.0, 10.0];

  /// Ride kitni door hai: (pickup se km, drop-off se km). null = match nahi.
  (double?, double?)? _distances(RidePool r) {
    double? dFrom;
    double? dTo;
    if (_from != null) {
      final s = r.start;
      if (s == null) return null;
      dFrom = PlaceService.km(s, _from!.point);
      if (dFrom > _radiusKm) return null;
    }
    if (_to != null) {
      final e = r.end;
      if (e == null) return null;
      dTo = PlaceService.km(e, _to!.point);
      if (dTo > _radiusKm) return null;
    }
    return (dFrom, dTo);
  }

  void _swap() => setState(() {
    final t = _from;
    _from = _to;
    _to = t;
  });

  String _note((double?, double?) d) {
    String f(double km) =>
        km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';
    final parts = [
      if (d.$1 != null) 'Starts ${f(d.$1!)} from your pickup',
      if (d.$2 != null) 'ends ${f(d.$2!)} from your drop-off',
    ];
    if (parts.isEmpty) return '';
    final s = parts.join(', ');
    return s[0].toUpperCase() + s.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return SafeArea(
      child: StreamBuilder<List<RidePool>>(
        stream: widget.rides,
        builder: (context, snap) {
          final matched = <(RidePool, (double?, double?))>[];
          for (final r in snap.data ?? const <RidePool>[]) {
            // Purani / cancel rides aur apni rides nahi
            if (!r.isActive ||
                r.driverId == widget.user.uid ||
                BlockService.blocked.contains(r.driverId)) {
              continue;
            }
            if (_day != null && !_sameDay(r.departAt, _day!)) continue;
            if (_vtype != null && r.vehicleType != _vtype) continue;
            final d = _distances(r);
            if (d != null) matched.add((r, d));
          }
          // Sab se qareeb pehle
          matched.sort(
            (a, b) => ((a.$2.$1 ?? 0) + (a.$2.$2 ?? 0)).compareTo(
              (b.$2.$1 ?? 0) + (b.$2.$2 ?? 0),
            ),
          );
          final results = [for (final m in matched) m.$1];
          final notes = {for (final m in matched) m.$1.id: _note(m.$2)};

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: [
              Text('Find a ride', style: text.headlineMedium),
              const SizedBox(height: 4),
              Text(
                'Pick your start and destination on the map. Rides that start and end nearby show up here.',
                style: text.bodyLarge?.copyWith(color: AppColors.slate),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              PlaceField(
                                label: 'Pickup',
                                isPickup: true,
                                value: _from,
                                emptyText: 'Anywhere',
                                onChanged: (p) => setState(() => _from = p),
                                onClear: () => setState(() => _from = null),
                              ),
                              const SizedBox(height: 12),
                              PlaceField(
                                label: 'Drop-off',
                                isPickup: false,
                                value: _to,
                                emptyText: 'Anywhere',
                                onChanged: (p) => setState(() => _to = p),
                                onClear: () => setState(() => _to = null),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Swap pickup and drop-off',
                          onPressed: _swap,
                          icon: Icon(Icons.swap_vert, color: AppColors.pine),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text('When', style: text.bodyMedium),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Any day'),
                          selected: _day == null,
                          onSelected: (_) => setState(() => _day = null),
                        ),
                        for (final (label, add) in const [
                          ('Today', 0),
                          ('Tomorrow', 1),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected:
                                _day != null &&
                                _sameDay(
                                  _day,
                                  DateTime.now().add(Duration(days: add)),
                                ),
                            onSelected: (_) => setState(
                              () => _day = DateTime.now().add(
                                Duration(days: add),
                              ),
                            ),
                          ),
                        ActionChip(
                          avatar: const Icon(Icons.event, size: 18),
                          label: Text(
                            _day != null &&
                                    !_sameDay(_day, DateTime.now()) &&
                                    !_sameDay(
                                      _day,
                                      DateTime.now().add(
                                        const Duration(days: 1),
                                      ),
                                    )
                                ? dayText(_day!)
                                : 'Pick a date',
                          ),
                          onPressed: _pickDay,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text('Vehicle', style: text.bodyMedium),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (v, label, icon) in const [
                          (null, 'Any', Icons.commute),
                          ('bike', 'Bike', Icons.two_wheeler),
                          ('car', 'Car', Icons.directions_car),
                        ])
                          ChoiceChip(
                            avatar: Icon(icon, size: 18),
                            label: Text(label),
                            selected: _vtype == v,
                            onSelected: (_) => setState(() => _vtype = v),
                          ),
                      ],
                    ),
                    if (_from != null || _to != null) ...[
                      const SizedBox(height: 12),
                      Text('Search within', style: text.bodyMedium),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final r in _radii)
                            ChoiceChip(
                              label: Text('${r.toInt()} km'),
                              selected: _radiusKm == r,
                              onSelected: (_) => setState(() => _radiusKm = r),
                              selectedColor: AppColors.mint,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                results.length == 1
                    ? '1 ride matches'
                    : '${results.length} rides match',
                style: text.titleLarge,
              ),
              const SizedBox(height: 12),
              if (snap.hasError)
                ErrorNote(message: AuthService.friendlyError(snap.error!))
              else if (snap.connectionState == ConnectionState.waiting)
                const LoadingNote()
              else if (results.isEmpty)
                EmptyNote(
                  icon: Icons.search_off,
                  title: 'No rides near this route yet',
                  body: _from == null && _to == null
                      ? 'No rides are posted right now. New rides show up here by themselves.'
                      : 'Try a bigger distance, or clear the pickup to see every ride going to your destination.',
                )
              else
                RideList(
                  rides: results,
                  user: widget.user,
                  bookedRideIds: widget.bookedRideIds,
                  notes: notes,
                ),
            ],
          );
        },
      ),
    );
  }
}
