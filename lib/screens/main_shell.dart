import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:workmanager/workmanager.dart';

import '../services/background_check.dart';
import '../services/notification_service.dart';
import '../services/push_service.dart';
import '../services/ride_service.dart';
import '../user_data.dart';
import '../widgets/in_app_banner.dart';
import '../widgets/offer_ride_sheet.dart';
import 'alerts_tab.dart';
import 'home_tab.dart';
import 'profile_tab.dart';
import 'ride_details_screen.dart';
import 'search_tab.dart';

/// Logged-in app: bottom navigation with Rides, Search, Alerts and Profile.
/// Also watches Firestore and shows in-app banners while the app is open:
///  - driver: a student booked a seat on your ride
///  - student: a new ride was posted / a ride you booked was cancelled
class MainShell extends StatefulWidget {
  final AppUser user;

  const MainShell({super.key, required this.user});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  // App screen par hai (banner) ya minimize (system notification)
  bool _inForeground = true;

  static const _alertsTab = 2;
  int _tab = 0;

  // Har tab ka apna listener; Firestore andar se ek connection share karta hai
  late final Stream<List<RidePool>> _homeRides = RideService.watchRides();
  late final Stream<List<RidePool>> _searchRides = RideService.watchRides();

  StreamSubscription<List<Booking>>? _bookingSub;
  StreamSubscription<List<RidePool>>? _rideSub;

  List<Booking> _bookings = const [];
  bool _bookingsLoaded = false;
  Map<String, RidePool>? _rides; // null = abhi load nahi hui
  int _unread = 0;

  AppUser get _user => widget.user;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.init();
    if (PushService.enabled) {
      // Asli push (Cloudflare + FCM); 15-min check ki zaroorat nahi
      PushService.start(_user);
      Workmanager().cancelAll().catchError((_) {});
    } else {
      // Push set nahi: har ~15 min background check (free)
      BackgroundCheck.register().catchError((_) {});
    }
    BackgroundCheck.markSeenNow();
    _bookingSub = RideService.watchBookings(_user).listen(_onBookings);
    _rideSub = RideService.watchRides().listen(_onRides);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
    // Jo kuch abhi tak screen par dikh chuka, background dobara na dikhaye
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.resumed) {
      BackgroundCheck.markSeenNow();
    }
    if (state == AppLifecycleState.paused && !PushService.enabled) {
      BackgroundCheck.scheduleSoon().catchError((_) {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bookingSub?.cancel();
    _rideSub?.cancel();
    InAppBanner.hide();
    super.dispose();
  }

  void _onBookings(List<Booking> next) {
    final oldIds = _bookings.map((b) => b.id).toSet();
    final firstLoad = !_bookingsLoaded;
    setState(() {
      _bookings = next;
      _bookingsLoaded = true;
    });
    if (firstLoad || !_user.isDriver) return;

    // Driver: nayi booking aayi
    for (final b in next.where((b) => !oldIds.contains(b.id))) {
      _notify(
        BannerKind.booking,
        '${b.passengerName} booked a seat',
        b.time.isEmpty ? b.route : '${b.route} at ${b.time}',
        onTap: _openAlerts,
      );
    }
  }

  void _onRides(List<RidePool> next) {
    final old = _rides;
    final map = {for (final r in next) r.id: r};
    setState(() => _rides = map);
    if (_user.isDriver) return;

    final booked = _bookings.map((b) => b.rideId).toSet();
    // Pehli load: jo booked rides pehle se hat chuki hain unhe "dekhi hui"
    // maan lo, taake background unki notification na bheje
    if (old == null) {
      BackgroundCheck.markSeenNow(
        cancelledRideIds: booked.where((id) => !map.containsKey(id)),
      );
      return;
    }

    // Student: jis ride par seat book thi wo cancel ho gayi
    for (final gone in old.values.where((r) => !map.containsKey(r.id))) {
      if (booked.contains(gone.id)) {
        BackgroundCheck.markSeenNow(cancelledRideIds: [gone.id]);
        _notify(
          BannerKind.cancelled,
          'Ride cancelled',
          '${gone.driverName} cancelled ${gone.route} at ${gone.time}.',
          onTap: _openAlerts,
        );
      }
    }

    // Student: nayi ride post hui
    for (final r in next.where((r) => !old.containsKey(r.id))) {
      _notify(
        BannerKind.newRide,
        'New ride: ${r.from} to ${r.to}',
        '${r.driverName} leaves at ${r.time}. ${r.seatsLeft} '
            '${r.seatsLeft == 1 ? 'seat' : 'seats'}, Rs ${r.pricePerSeat} each.',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RideDetailsScreen(ride: r, user: _user),
          ),
        ),
        countsAsUnread: false,
      );
    }
  }

  void _notify(
    BannerKind kind,
    String title,
    String body, {
    VoidCallback? onTap,
    bool countsAsUnread = true,
  }) {
    if (!mounted) return;
    if (countsAsUnread && (_tab != _alertsTab || !_inForeground)) {
      setState(() => _unread++);
    }
    if (!_inForeground) {
      // App minimize hai: phone ki notification bar mein dikhao
      NotificationService.show(title, body);
      return;
    }
    InAppBanner.show(
      context,
      kind: kind,
      title: title,
      body: body,
      onTap: onTap,
    );
  }

  void _openAlerts() => _selectTab(_alertsTab);

  void _selectTab(int i) => setState(() {
    _tab = i;
    if (i == _alertsTab) _unread = 0;
  });

  void _openOfferRide() => showOfferRideSheet(context, _user);

  @override
  Widget build(BuildContext context) {
    final user = _user;
    final bookedIds = user.isDriver
        ? <String>{}
        : _bookings.map((b) => b.rideId).toSet();

    final tabs = [
      HomeTab(
        user: user,
        rides: _homeRides,
        bookedRideIds: bookedIds,
        onSearchTap: () => _selectTab(1),
        onOfferRide: _openOfferRide,
      ),
      SearchTab(user: user, rides: _searchRides, bookedRideIds: bookedIds),
      AlertsTab(
        user: user,
        bookings: _bookings,
        activeRideIds: _rides?.keys.toSet(),
        loading: !_bookingsLoaded,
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
          onDestinationSelected: _selectTab,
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
                isLabelVisible: _unread > 0,
                label: Text('$_unread'),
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
  }
}
