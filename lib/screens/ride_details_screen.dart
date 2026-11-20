import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../services/contact_service.dart';
import '../services/place_service.dart';
import '../services/ride_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/booking_card.dart';
import '../widgets/ride_ticket.dart';
import '../widgets/route_map.dart';

/// Ghar walon / doston ko trip ki tafseel bhejo (safety)
Future<void> shareTrip(RidePool ride) {
  final s = ride.start;
  final lines = [
    'My UniPool ride',
    '${ride.from} to ${ride.to}',
    '${ride.dayLabel.isEmpty ? '' : '${ride.dayLabel}, '}${ride.time}',
    'Driver: ${ride.driverName}, ${ride.vehicle}',
    if (s != null)
      'Pickup: https://maps.google.com/?q=${s.latitude},${s.longitude}',
  ];
  return SharePlus.instance.share(ShareParams(text: lines.join('\n')));
}

/// Emergency: police / rescue ko call, ya apni location share
Future<void> showSos(BuildContext context, RidePool ride) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Emergency',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.local_police, color: AppColors.danger),
              title: const Text('Call Police (15)'),
              onTap: () => ContactService.call('15'),
            ),
            ListTile(
              leading: const Icon(Icons.emergency, color: AppColors.danger),
              title: const Text('Call Rescue (1122)'),
              onTap: () => ContactService.call('1122'),
            ),
            ListTile(
              leading: const Icon(Icons.share_location),
              title: const Text('Share my location and trip'),
              subtitle: const Text('Send to family or friends'),
              onTap: () async {
                final here = await PlaceService.currentLocation();
                final where = here == null
                    ? ''
                    : '\nI am here: https://maps.google.com/?q=${here.latitude},${here.longitude}';
                await SharePlus.instance.share(
                  ShareParams(
                    text:
                        'I need help. UniPool ride ${ride.route}, ${ride.time}. Driver: ${ride.driverName}, ${ride.vehicle}.$where',
                  ),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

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
              final mine = widget.user.isDriver
                  ? const <Booking>[]
                  : (bookingSnap.data ?? const <Booking>[])
                        .where((b) => !b.isCancelled)
                        .toList();
              final bookedIds = {for (final b in mine) b.rideId};
              final myBooking = mine
                  .where((b) => b.rideId == ride.id)
                  .firstOrNull;
              // Driver: is ride ke riders
              final riders =
                  widget.user.isDriver && ride.driverId == widget.user.uid
                  ? (bookingSnap.data ?? const <Booking>[])
                        .where((b) => b.rideId == ride.id)
                        .toList()
                  : const <Booking>[];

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
                  // Seat book ho chuki ho: chat, live, call, pay sab yahin
                  if (myBooking != null) ...[
                    Text('Your seat', style: text.titleLarge),
                    const SizedBox(height: 10),
                    BookingCard(
                      booking: myBooking,
                      user: widget.user,
                      ride: ride,
                      state: tripState(myBooking, ride, ridesLoaded: true),
                    ),
                  ],
                  if (widget.user.isDriver &&
                      ride.driverId == widget.user.uid) ...[
                    const SizedBox(height: 8),
                    Text(
                      riders.isEmpty
                          ? 'No riders yet'
                          : riders.length == 1
                          ? '1 rider'
                          : '${riders.length} riders',
                      style: text.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    if (riders.isEmpty)
                      Text(
                        'Riders who book appear here and in Bookings.',
                        style: text.bodyMedium,
                      ),
                    for (final b in riders)
                      BookingCard(
                        key: ValueKey(b.id),
                        booking: b,
                        user: widget.user,
                        ride: ride,
                        state: tripState(b, ride, ridesLoaded: true),
                      ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => shareTrip(ride),
                          icon: const Icon(Icons.share_outlined),
                          label: const Text('Share trip'),
                        ),
                      ),
                      if (myBooking != null ||
                          ride.driverId == widget.user.uid) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => showSos(context, ride),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.danger,
                            ),
                            icon: const Icon(Icons.sos),
                            label: const Text('Emergency'),
                          ),
                        ),
                      ],
                    ],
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
