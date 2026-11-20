import 'package:flutter/material.dart';

import '../theme.dart';
import '../user_data.dart';
import '../widgets/bits.dart';
import '../widgets/booking_card.dart';
import '../widgets/state_views.dart';

/// Rider: "Trips" (meri bookings). Driver: "Bookings" (meri rides par
/// riders). Upcoming / Past (history) / Cancelled.
class TripsTab extends StatefulWidget {
  final AppUser user;
  final List<Booking> bookings;
  final bool loading;

  /// Saari rides id se (null = abhi load nahi hui)
  final Map<String, RidePool>? rides;

  const TripsTab({
    super.key,
    required this.user,
    required this.bookings,
    required this.loading,
    this.rides,
  });

  @override
  State<TripsTab> createState() => _TripsTabState();
}

class _TripsTabState extends State<TripsTab> {
  TripState _view = TripState.upcoming;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final user = widget.user;
    final rides = widget.rides;

    final groups = <TripState, List<Booking>>{
      for (final s in TripState.values) s: [],
    };
    for (final b in widget.bookings) {
      final s = tripState(b, rides?[b.rideId], ridesLoaded: rides != null);
      groups[s]!.add(b);
    }
    // Upcoming: jo pehle hai wo upar
    groups[TripState.upcoming]!.sort(
      (a, b) => (rides?[a.rideId]?.when ?? a.departAt ?? DateTime(2100))
          .compareTo(rides?[b.rideId]?.when ?? b.departAt ?? DateTime(2100)),
    );
    final list = groups[_view]!;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          Text(
            user.isDriver ? 'Bookings' : 'My trips',
            style: text.headlineMedium,
          ),
          const SizedBox(height: 4),
          Text(
            user.isDriver
                ? 'Riders on your rides. Chat, share location, confirm payments.'
                : 'Your seats. Chat with the driver, pay, and see your ride history.',
            style: text.bodyLarge?.copyWith(color: AppColors.slate),
          ),
          const SizedBox(height: 16),
          SegmentedButton<TripState>(
            segments: [
              ButtonSegment(
                value: TripState.upcoming,
                label: Text('Upcoming ${_count(groups, TripState.upcoming)}'),
              ),
              ButtonSegment(
                value: TripState.past,
                label: Text('History ${_count(groups, TripState.past)}'),
              ),
              ButtonSegment(
                value: TripState.cancelled,
                label: Text('Cancelled ${_count(groups, TripState.cancelled)}'),
              ),
            ],
            selected: {_view},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _view = s.first),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: KeyedSubtree(
              key: ValueKey(_view),
              child: widget.loading
                  ? const LoadingNote()
                  : list.isEmpty
                  ? EmptyNote(
                      icon: switch (_view) {
                        TripState.upcoming => Icons.event_seat_outlined,
                        TripState.past => Icons.history,
                        TripState.cancelled => Icons.event_busy,
                      },
                      title: switch (_view) {
                        TripState.upcoming => 'Nothing coming up',
                        TripState.past => 'No past rides yet',
                        TripState.cancelled => 'No cancelled rides',
                      },
                      body: _view == TripState.upcoming
                          ? (user.isDriver
                                ? 'When a rider books a seat on your ride, it shows up here.'
                                : 'Book a seat from Home or Search and it shows up here.')
                          : 'Finished and cancelled rides are kept here.',
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < list.length; i++)
                          Appear(
                            index: i,
                            child: BookingCard(
                              key: ValueKey(list[i].id),
                              booking: list[i],
                              user: user,
                              ride: rides?[list[i].rideId],
                              state: _view,
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  String _count(Map<TripState, List<Booking>> g, TripState s) {
    final n = g[s]!.length;
    return n == 0 ? '' : '($n)';
  }
}
