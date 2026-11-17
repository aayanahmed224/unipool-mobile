import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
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
