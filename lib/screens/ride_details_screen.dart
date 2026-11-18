import 'package:flutter/material.dart';

import '../services/contact_service.dart';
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
                  // Seat book ho chuki ho to driver ko call karne ka button
                  if (bookedIds.contains(ride.id))
                    _CallDriverButton(rideId: ride.id, name: ride.driverName),
                  if (widget.user.isDriver &&
                      ride.driverId == widget.user.uid) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Riders who book this ride appear in Alerts.',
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

/// Loads the driver's number (allowed only after booking) and dials it.
class _CallDriverButton extends StatefulWidget {
  final String rideId;
  final String name;

  const _CallDriverButton({required this.rideId, required this.name});

  @override
  State<_CallDriverButton> createState() => _CallDriverButtonState();
}

class _CallDriverButtonState extends State<_CallDriverButton> {
  late final Future<String> _phone = ContactService.driverPhone(widget.rideId);

  @override
  Widget build(BuildContext context) {
    final first = widget.name.split(' ').first;
    return FutureBuilder<String>(
      future: _phone,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        final phone = snap.data ?? '';
        if (phone.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(
              '$first has not added a mobile number.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: FilledButton.icon(
            onPressed: () => ContactService.call(phone),
            icon: const Icon(Icons.call),
            label: Text('Call $first, ${ContactService.pretty(phone)}'),
          ),
        );
      },
    );
  }
}
