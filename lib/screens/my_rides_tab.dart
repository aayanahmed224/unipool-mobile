import 'package:flutter/material.dart';

import '../theme.dart';
import '../user_data.dart';
import '../widgets/ride_ticket.dart';
import '../widgets/state_views.dart';

/// Driver: apni rides. Upcoming / History / Cancelled.
class MyRidesTab extends StatefulWidget {
  final AppUser user;
  final Map<String, RidePool>? rides;
  final List<Booking> bookings;
  final VoidCallback onOfferRide;

  const MyRidesTab({
    super.key,
    required this.user,
    required this.rides,
    required this.bookings,
    required this.onOfferRide,
  });

  @override
  State<MyRidesTab> createState() => _MyRidesTabState();
}

enum _View { upcoming, past, cancelled }

class _MyRidesTabState extends State<MyRidesTab> {
  _View _view = _View.upcoming;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final mine = (widget.rides?.values ?? const <RidePool>[])
        .where((r) => r.driverId == widget.user.uid)
        .toList();
    final groups = {
      _View.upcoming: mine.where((r) => r.isActive).toList()
        ..sort((a, b) => a.when.compareTo(b.when)),
      _View.past: mine.where((r) => !r.isCancelled && r.isPast).toList()
        ..sort((a, b) => b.when.compareTo(a.when)),
      _View.cancelled: mine.where((r) => r.isCancelled).toList()
        ..sort((a, b) => b.when.compareTo(a.when)),
    };
    final list = groups[_view]!;

    // Har ride par kitne riders (cancel ke ilawa)
    final riders = <String, int>{};
    for (final b in widget.bookings.where((b) => !b.isCancelled)) {
      riders[b.rideId] = (riders[b.rideId] ?? 0) + 1;
    }

    String label(String t, _View v) {
      final n = groups[v]!.length;
      return n == 0 ? t : '$t ($n)';
    }

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
        children: [
          Text('My rides', style: text.headlineMedium),
          const SizedBox(height: 4),
          Text(
            'Rides you posted. Finished rides stay in History.',
            style: text.bodyLarge?.copyWith(color: AppColors.slate),
          ),
          const SizedBox(height: 16),
          SegmentedButton<_View>(
            segments: [
              ButtonSegment(
                value: _View.upcoming,
                label: Text(label('Upcoming', _View.upcoming)),
              ),
              ButtonSegment(
                value: _View.past,
                label: Text(label('History', _View.past)),
              ),
              ButtonSegment(
                value: _View.cancelled,
                label: Text(label('Cancelled', _View.cancelled)),
              ),
            ],
            selected: {_view},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _view = s.first),
          ),
          const SizedBox(height: 16),
          if (widget.rides == null)
            const LoadingNote()
          else if (list.isEmpty)
            EmptyNote(
              icon: Icons.add_road,
              title: _view == _View.upcoming
                  ? 'No upcoming rides'
                  : 'Nothing here yet',
              body: _view == _View.upcoming
                  ? 'Post your route so riders going the same way can book a seat.'
                  : 'Your finished and cancelled rides are kept here.',
              actionLabel: _view == _View.upcoming ? 'Offer a ride' : null,
              onAction: _view == _View.upcoming ? widget.onOfferRide : null,
            )
          else
            RideList(
              key: ValueKey(_view),
              rides: list,
              user: widget.user,
              bookedRideIds: const {},
              notes: {
                if (_view == _View.upcoming)
                  for (final r in list)
                    r.id: switch (riders[r.id] ?? 0) {
                      0 => '',
                      1 => '1 rider booked',
                      final n => '$n riders booked',
                    },
              },
            ),
        ],
      ),
    );
  }
}
