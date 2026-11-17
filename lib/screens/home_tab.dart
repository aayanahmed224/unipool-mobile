import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../services/ride_service.dart';
import '../widgets/route_map.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/ride_ticket.dart';
import '../widgets/state_views.dart';

class HomeTab extends StatelessWidget {
  final AppUser user;
  final Stream<List<RidePool>> rides;
  final Set<String> bookedRideIds;
  final VoidCallback onSearchTap;
  final VoidCallback onOfferRide;

  const HomeTab({
    super.key,
    required this.user,
    required this.rides,
    required this.bookedRideIds,
    required this.onSearchTap,
    required this.onOfferRide,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final firstName = user.name.split(' ').first;

    return SafeArea(
      child: StreamBuilder<List<RidePool>>(
        stream: rides,
        builder: (context, snap) {
          final all = snap.data ?? const <RidePool>[];
          final mine = all.where((r) => r.driverId == user.uid).toList();
          final others = all.where((r) => r.driverId != user.uid).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assalam o Alaikum, $firstName',
                          style: text.headlineMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user.isDriver
                              ? 'Post your route and fill your empty seats.'
                              : 'Pick a ride to campus and book a seat.',
                          style: text.bodyLarge?.copyWith(
                            color: AppColors.slate,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (user.isVerified)
                    const Tooltip(
                      message: 'Verified COMSATS member',
                      child: Icon(
                        Icons.verified,
                        color: AppColors.pine,
                        size: 28,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              _WhereToPill(onTap: onSearchTap),
              const SizedBox(height: 16),
              _MiniMap(rides: all, allRides: rides),
              const SizedBox(height: 26),
              if (snap.hasError)
                ErrorNote(message: AuthService.friendlyError(snap.error!))
              else if (snap.connectionState == ConnectionState.waiting)
                const LoadingNote()
              else ...[
                if (user.isDriver) ...[
                  _SectionTitle('Your rides', count: mine.length),
                  if (mine.isEmpty)
                    EmptyNote(
                      icon: Icons.add_road,
                      title: 'You have no rides posted',
                      body: 'Post your daily route so students heading the same way can book a seat.',
                      actionLabel: 'Offer a ride',
                      onAction: onOfferRide,
                    )
                  else
                    RideList(
                      rides: mine,
                      user: user,
                      bookedRideIds: bookedRideIds,
                    ),
                  const SizedBox(height: 18),
                ],
                _SectionTitle(
                  user.isDriver ? 'Other drivers' : 'Rides you can book',
                  count: others.length,
                ),
                if (others.isEmpty)
                  EmptyNote(
                    icon: Icons.directions_car_outlined,
                    title: 'No rides posted yet',
                    body: user.isDriver
                        ? 'Rides from other drivers will show up here.'
                        : 'New rides show up here as soon as a driver posts one.',
                  )
                else
                  RideList(
                    rides: others,
                    user: user,
                    bookedRideIds: bookedRideIds,
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Small non-interactive map of all rides; tap opens the full map.
class _MiniMap extends StatelessWidget {
  final List<RidePool> rides;
  final Stream<List<RidePool>> allRides;

  const _MiniMap({required this.rides, required this.allRides});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const _AllRidesMapScreen()),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 170,
          child: Stack(
            children: [
              IgnorePointer(child: RouteMap(rides: rides)),
              Positioned(
                right: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 4),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.open_in_full,
                        size: 16,
                        color: AppColors.pine,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Open map',
                        style: GoogleFonts.barlow(
                          fontWeight: FontWeight.w700,
                          color: AppColors.pine,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllRidesMapScreen extends StatefulWidget {
  const _AllRidesMapScreen();

  @override
  State<_AllRidesMapScreen> createState() => _AllRidesMapScreenState();
}

class _AllRidesMapScreenState extends State<_AllRidesMapScreen> {
  late final _rides = RideService.watchRides();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rides on the map')),
      body: StreamBuilder<List<RidePool>>(
        stream: _rides,
        builder: (context, snap) =>
            RouteMap(rides: snap.data ?? const [], interactive: true),
      ),
    );
  }
}

class _WhereToPill extends StatelessWidget {
  final VoidCallback onTap;

  const _WhereToPill({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.pine,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(
            children: [
              const Icon(Icons.search, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Where are you going?',
                  style: GoogleFonts.barlow(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
              const Icon(Icons.location_on, color: AppColors.signal),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final int count;

  const _SectionTitle(this.title, {required this.count});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Text(title, style: text.titleLarge),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: text.titleLarge?.copyWith(
              color: AppColors.slate,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
