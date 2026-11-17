import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/ride_service.dart';
import '../user_data.dart';
import '../widgets/offer_ride_sheet.dart';
import 'alerts_tab.dart';
import 'home_tab.dart';
import 'profile_tab.dart';
import 'search_tab.dart';

/// Logged-in app: bottom navigation with Rides, Search, Alerts and Profile.
class MainShell extends StatefulWidget {
  final AppUser user;

  const MainShell({super.key, required this.user});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;

  // Ek dafa banne wale live streams (har tab ka apna listener;
  // Firestore andar se ek hi connection share karta hai)
  late final Stream<List<RidePool>> _homeRides = RideService.watchRides();
  late final Stream<List<RidePool>> _searchRides = RideService.watchRides();
  late final Stream<List<Booking>> _bookings = RideService.watchBookings(
    widget.user,
  );

  void _openOfferRide() => showOfferRideSheet(context, widget.user);

  @override
  Widget build(BuildContext context) {
    final user = widget.user;

    return StreamBuilder<List<Booking>>(
      stream: _bookings,
      builder: (context, bookingSnap) {
        final bookings = bookingSnap.data ?? const <Booking>[];
        final bookedIds = user.isDriver
            ? <String>{}
            : bookings.map((b) => b.rideId).toSet();

        final tabs = [
          HomeTab(
            user: user,
            rides: _homeRides,
            bookedRideIds: bookedIds,
            onSearchTap: () => setState(() => _tab = 1),
            onOfferRide: _openOfferRide,
          ),
          SearchTab(user: user, rides: _searchRides, bookedRideIds: bookedIds),
          AlertsTab(
            user: user,
            bookings: bookings,
            loading: bookingSnap.connectionState == ConnectionState.waiting,
          ),
          ProfileTab(user: user),
        ];

        // Halki background par status bar icons gehre
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark,
          child: Scaffold(
            body: IndexedStack(index: _tab, children: tabs),
            floatingActionButton: user.isDriver && _tab == 0
                ? FloatingActionButton.extended(
                    onPressed: _openOfferRide,
                    icon: const Icon(Icons.add_road),
                    label: const Text('Offer a ride'),
                  )
                : null,
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.directions_car_outlined),
                  selectedIcon: Icon(Icons.directions_car),
                  label: 'Rides',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.search),
                  label: 'Search',
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: bookings.isNotEmpty,
                    label: Text('${bookings.length}'),
                    child: const Icon(Icons.notifications_none),
                  ),
                  selectedIcon: const Icon(Icons.notifications),
                  label: 'Alerts',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
