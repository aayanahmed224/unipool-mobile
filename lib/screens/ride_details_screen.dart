import 'package:flutter/material.dart';

import '../services/ride_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/ride_ticket.dart';
import '../widgets/route_map.dart';

/// One ride: map of the route on top, the live ticket (with Book / Cancel)
/// below.
class RideDetailsScreen extends StatefulWidget {
  final RidePool ride;
  final AppUser user;

  const RideDetailsScreen({super.key, required this.ride, required this.user});

  @override
  State<RideDetailsScreen> createState() => _RideDetailsScreenState();
}

class _RideDetailsScreenState extends State<RideDetailsScreen> {
  late final _rides = RideService.watchRides();
  late final _bookings = RideService.watchBookings(widget.user);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Ride details')),
      body: StreamBuilder<List<RidePool>>(
        stream: _rides,
        builder: (context, rideSnap) {
          final rides = rideSnap.data;
          // Live copy of this ride (seats change when someone books)
          final ride = rides == null
              ? widget.ride
              : rides.where((r) => r.id == widget.ride.id).firstOrNull;

          if (ride == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'This ride was cancelled by the driver.',
                  style: text.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return StreamBuilder<List<Booking>>(
            stream: _bookings,
            builder: (context, bookingSnap) {
              final bookedIds = widget.user.isDriver
                  ? <String>{}
                  : <String>{
                      for (final b in bookingSnap.data ?? const <Booking>[])
                        b.rideId,
                    };

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: SizedBox(
                      height: 300,
                      child: RouteMap(rides: [ride], interactive: true),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'The line shows direction only, not the road route.',
                    style: text.bodyMedium?.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  RideList(
                    rides: [ride],
                    user: widget.user,
                    bookedRideIds: bookedIds,
                    openDetailsOnTap: false,
                  ),
                  if (widget.user.isDriver &&
                      ride.driverId == widget.user.uid) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Students who book this ride appear in Alerts.',
                      style: text.bodyMedium,
                    ),
                  ],
                  if (!widget.user.isDriver)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline,
                            size: 18,
                            color: AppColors.slate,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Pay the fare to the driver in cash at pickup.',
                              style: text.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
