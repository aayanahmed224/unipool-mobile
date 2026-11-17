import 'package:flutter/material.dart';

import '../data/locations.dart';
import '../services/auth_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/ride_ticket.dart';
import '../widgets/state_views.dart';

/// Route Search: pick From and To, see matching rides live.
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
  String? _from; // null = anywhere
  String? _to = campusLocation;

  bool _matches(RidePool r) {
    bool same(String a, String b) =>
        a.toLowerCase().contains(b.toLowerCase()) ||
        b.toLowerCase().contains(a.toLowerCase());
    final fromOk = _from == null || same(r.from, _from!);
    final toOk = _to == null || same(r.to, _to!);
    return fromOk && toOk;
  }

  void _swap() => setState(() {
    final t = _from;
    _from = _to;
    _to = t;
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return SafeArea(
      child: StreamBuilder<List<RidePool>>(
        stream: widget.rides,
        builder: (context, snap) {
          final results = (snap.data ?? const <RidePool>[])
              .where(_matches)
              .toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: [
              Text('Find a ride', style: text.headlineMedium),
              const SizedBox(height: 4),
              Text(
                'Choose where you start and where you want to go.',
                style: text.bodyLarge?.copyWith(color: AppColors.slate),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          _LocationField(
                            label: 'From',
                            icon: Icons.trip_origin,
                            iconColor: AppColors.pine,
                            value: _from,
                            onChanged: (v) => setState(() => _from = v),
                          ),
                          const SizedBox(height: 12),
                          _LocationField(
                            label: 'To',
                            icon: Icons.location_on,
                            iconColor: AppColors.signal,
                            value: _to,
                            onChanged: (v) => setState(() => _to = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Swap From and To',
                      onPressed: _swap,
                      icon: const Icon(Icons.swap_vert, color: AppColors.pine),
                    ),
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
                const EmptyNote(
                  icon: Icons.search_off,
                  title: 'No rides on this route yet',
                  body: 'Try "Anywhere" in From, or check again later. Results update by themselves when a driver posts a ride.',
                )
              else
                RideList(
                  rides: results,
                  user: widget.user,
                  bookedRideIds: widget.bookedRideIds,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _LocationField extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color iconColor;
  final String? value;
  final ValueChanged<String?> onChanged;

  const _LocationField({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String?>(
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: iconColor),
      ),
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('Anywhere')),
        for (final place in campusLocations)
          DropdownMenuItem<String?>(value: place, child: Text(place)),
      ],
      onChanged: onChanged,
    );
  }
}
