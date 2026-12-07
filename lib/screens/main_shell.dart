import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:workmanager/workmanager.dart';

import '../services/admin_service.dart';
import '../services/background_check.dart';
import '../services/notification_service.dart';
import '../services/push_service.dart';
import '../services/reminder_service.dart';
import '../services/ride_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/in_app_banner.dart';
import '../widgets/offer_ride_sheet.dart';
import 'alerts_tab.dart';
import 'home_tab.dart';
import 'onboarding_screens.dart';
import 'my_rides_tab.dart';
import 'profile_tab.dart';
import 'ride_details_screen.dart';
import 'search_tab.dart';
import 'trip_screens.dart';

/// Logged-in app. Rider aur driver ke tabs alag:
///  - Rider:  Home, Search, Trips, Profile
///  - Driver: Home, My rides, Bookings, Profile
/// Firestore dekh kar in-app banners bhi dikhata hai.
class MainShell extends StatefulWidget {
  final AppUser user;

  const MainShell({super.key, required this.user});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  // App screen par hai (banner) ya minimize (system notification)
  bool _inForeground = true;

  static const _tripsTab = 2;
  int _tab = 0;
  DateTime? _lastBack;

  // Har tab ka apna listener; Firestore andar se ek connection share karta hai
  late final Stream<List<RidePool>> _homeRides = RideService.watchRides();
  late final Stream<List<RidePool>> _searchRides = RideService.watchRides();

  StreamSubscription<List<Booking>>? _bookingSub;
  StreamSubscription<List<RidePool>>? _rideSub;
  StreamSubscription<Map<String, String>>? _tapSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _meSub;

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
    BlockService.start(_user.uid);
    // Admin ne account suspend kiya to foran lock screen
    _meSub = FirebaseFirestore.instance
        .collection('users')
        .doc(_user.uid)
        .snapshots()
        .listen((d) {
          final data = d.data();
          if (data == null || !mounted) return;
          final me = AppUser.fromMap(d.id, data);
          if (me.isSuspended) goHome(context, me);
        }, onError: (_) {});
    // Notification par tap: sahi screen
    _tapSub = NotificationRouter.taps.listen(_onTap);
    NotificationRouter.listenToPush();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = NotificationRouter.takePending();
      if (p != null) _onTap(p);
    });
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
    _tapSub?.cancel();
    _meSub?.cancel();
    _pages.dispose();
    InAppBanner.hide();
    super.dispose();
  }

  void _onBookings(List<Booking> next) {
    final old = {for (final b in _bookings) b.id: b};
    final firstLoad = !_bookingsLoaded;
    setState(() {
      _bookings = next;
      _bookingsLoaded = true;
    });
    _syncReminders();
    if (firstLoad) return;

    for (final b in next) {
      final before = old[b.id];
      if (_user.isDriver) {
        // Driver: nayi booking (ya cancel ke baad dobara)
        if (!b.isCancelled && (before == null || before.isCancelled)) {
          _notify(
            BannerKind.booking,
            '${b.passengerName} booked a seat',
            b.time.isEmpty ? b.route : '${b.route} at ${b.time}',
            onTap: _openTrips,
          );
        }
        // Rider ne seat chhod di
        if (b.isCancelled && before != null && !before.isCancelled) {
          _notify(
            BannerKind.cancelled,
            '${b.passengerName} cancelled their seat',
            b.cancelReason.isEmpty ? b.route : '${b.route}. ${b.cancelReason}',
            onTap: _openTrips,
          );
        }
        // Rider: "maine pay kar diya"
        if (b.payStatus == 'sent' && before?.payStatus != 'sent') {
          _notify(
            BannerKind.booking,
            '${b.passengerName} says they paid Rs ${b.price}',
            'Check your ${PayMethod.label(b.payMethod)} and confirm in Bookings.',
            onTap: _openTrips,
          );
        }
      } else if (b.driverArrived &&
          !b.isCancelled &&
          before != null &&
          !before.driverArrived) {
        // Driver pickup par pohanch gaya. App minimize ho to push (Worker)
        // khud dikhata hai; dobara na dikhao.
        if (_inForeground || !PushService.enabled) {
          _notify(
            BannerKind.booking,
            '${b.driverName.isEmpty ? 'Your driver' : b.driverName} has arrived',
            'Your driver is at the pickup point for ${b.route}. Please come out.',
            onTap: _openTrips,
          );
        }
      } else if (b.isRefunded && before != null && !before.isRefunded) {
        _notify(
          BannerKind.booking,
          'Refund sent',
          '${b.driverName} returned Rs ${b.price}. Your refund slip is in Trips.',
          onTap: _openTrips,
        );
      } else if (b.isPaid && before != null && !before.isPaid) {
        _notify(
          BannerKind.booking,
          'Payment confirmed',
          '${b.driverName} received Rs ${b.price}. Your receipt is in Trips.',
          onTap: _openTrips,
        );
      }
    }
  }

  /// Ride se 30 minute pehle reminder (phone par schedule)
  void _syncReminders() {
    final rides = _rides;
    if (rides == null || !_bookingsLoaded) return;
    ReminderService.sync(user: _user, bookings: _bookings, rides: rides);
  }

  void _onRides(List<RidePool> next) {
    final old = _rides;
    final map = {for (final r in next) r.id: r};
    setState(() => _rides = map);
    _syncReminders();
    if (_user.isDriver) return;

    final booked = _bookings
        .where((b) => !b.isCancelled)
        .map((b) => b.rideId)
        .toSet();
    // Pehli load: jo booked rides pehle se hat chuki hain unhe "dekhi hui"
    // maan lo, taake background unki notification na bheje
    if (old == null) {
      BackgroundCheck.markSeenNow(
        cancelledRideIds: booked.where(
          (id) => !map.containsKey(id) || map[id]!.isCancelled,
        ),
      );
      return;
    }

    // Rider: jis ride par seat book thi wo cancel ho gayi
    for (final before in old.values.where((r) => !r.isCancelled)) {
      final now = map[before.id];
      final gone = now == null || now.isCancelled;
      if (gone && booked.contains(before.id)) {
        BackgroundCheck.markSeenNow(cancelledRideIds: [before.id]);
        final reason = now?.cancelReason ?? '';
        _notify(
          BannerKind.cancelled,
          'Ride cancelled',
          '${before.driverName} cancelled ${before.route} at ${before.time}.'
              '${reason.isEmpty ? '' : ' $reason'}',
          onTap: _openTrips,
        );
      }
    }

    // Rider: driver ne booked ride ka waqt / kiraya badla
    for (final before in old.values) {
      final now = map[before.id];
      if (now == null || now.isCancelled || !booked.contains(before.id)) {
        continue;
      }
      if (now.departAt != before.departAt) {
        _notify(
          BannerKind.newRide,
          'Ride time changed',
          '${now.driverName} moved ${now.route} to ${now.dayLabel}, ${now.time}.',
          onTap: _openTrips,
        );
      }
    }

    // Rider: nayi ride post hui
    for (final r in next.where((r) => !old.containsKey(r.id) && r.isActive)) {
      _notify(
        BannerKind.newRide,
        'New ride: ${r.from} to ${r.to}',
        '${r.driverName} leaves ${r.dayLabel.isEmpty ? 'at' : '${r.dayLabel},'} ${r.time}. ${r.seatsLeft} '
            '${r.seatsLeft == 1 ? 'seat' : 'seats'}, Rs ${r.pricePerSeat} each.',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RideDetailsScreen(ride: r, user: _user),
          ),
        ),
        countsAsUnread: false,
        data: {'type': 'ride', 'rideId': r.id},
      );
    }
  }

  /// Notification par tap hua: chat, ride, ya Trips / Bookings
  Future<void> _onTap(Map<String, String> data) async {
    if (!mounted) return;
    final type = data['type'] ?? '';
    final db = FirebaseFirestore.instance;
    try {
      if (type == 'chat' && (data['bookingId'] ?? '').isNotEmpty) {
        final d = await db.collection('bookings').doc(data['bookingId']).get();
        if (!mounted || !d.exists) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatScreen(booking: Booking.fromDoc(d), me: _user),
          ),
        );
        return;
      }
      if (type == 'ride' && (data['rideId'] ?? '').isNotEmpty) {
        final d = await db.collection('rides').doc(data['rideId']).get();
        if (!mounted || !d.exists) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                RideDetailsScreen(ride: RidePool.fromDoc(d), user: _user),
          ),
        );
        return;
      }
    } catch (_) {}
    // Booking, payment, refund, cancel: Trips / Bookings tab
    Navigator.of(context).popUntil((r) => r.isFirst);
    _openTrips();
  }

  void _notify(
    BannerKind kind,
    String title,
    String body, {
    VoidCallback? onTap,
    bool countsAsUnread = true,
    Map<String, String> data = const {'type': 'trips'},
  }) {
    if (!mounted) return;
    if (countsAsUnread && (_tab != _tripsTab || !_inForeground)) {
      setState(() => _unread++);
    }
    if (!_inForeground) {
      // App minimize hai: phone ki notification bar mein dikhao
      NotificationService.show(title, body, data: data);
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

  void _openTrips() => _selectTab(_tripsTab);

  final _pages = PageController();

  /// Neeche tab dabaya: page slide karke wahan
  bool _animating = false;

  Future<void> _selectTab(int i) async {
    if (i == _tab) return;
    HapticFeedback.selectionClick();
    _onPage(i);
    if (!_pages.hasClients) return;
    // Beech ke pages se guzarte waqt neeche wala tab na badle
    _animating = true;
    await _pages.animateToPage(
      i,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    _animating = false;
  }

  /// Swipe se (ya tap se) page badla
  void _onPage(int i) {
    if (i == _tab) return;
    setState(() {
      _tab = i;
      if (i == _tripsTab) _unread = 0;
    });
  }

  void _openOfferRide() => showOfferRideSheet(context, _user);

  /// Back: pehle Home tab par, phir "dobara dabayein" (ek dafa mein band
  /// na ho)
  void _onBack() {
    if (_tab != 0) {
      _selectTab(0);
      return;
    }
    final now = DateTime.now();
    if (_lastBack != null &&
        now.difference(_lastBack!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Press back again to exit'),
          duration: Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    final bookedIds = user.isDriver
        ? <String>{}
        : _bookings.where((b) => !b.isCancelled).map((b) => b.rideId).toSet();

    final trips = TripsTab(
      user: user,
      bookings: _bookings,
      rides: _rides,
      loading: !_bookingsLoaded,
    );

    final tabs = [
      HomeTab(
        user: user,
        rides: _homeRides,
        bookings: _bookings,
        bookedRideIds: bookedIds,
        onSearchTap: () => _selectTab(1),
        onOfferRide: _openOfferRide,
        onOpenTrips: _openTrips,
      ),
      if (user.isDriver)
        MyRidesTab(
          user: user,
          rides: _rides,
          bookings: _bookings,
          onOfferRide: _openOfferRide,
        )
      else
        SearchTab(user: user, rides: _searchRides, bookedRideIds: bookedIds),
      trips,
      ProfileTab(user: user),
    ];

    final tripsIcon = Badge(
      isLabelVisible: _unread > 0,
      label: Text('$_unread'),
      child: Icon(
        user.isDriver
            ? Icons.groups_outlined
            : Icons.confirmation_number_outlined,
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Home ka header hara hai: wahan safed icons
        value: _tab == 0 ? SystemUiOverlayStyle.light : ThemeController.overlay,
        child: Scaffold(
          // Daayen / baayen swipe se tab badalta hai (har tab ki haalat yaad)
          body: PageView(
            controller: _pages,
            onPageChanged: (i) {
              if (!_animating) _onPage(i);
            },
            children: [for (final t in tabs) _KeepAlive(child: t)],
          ),
          floatingActionButton: user.isDriver && _tab == 1
              ? FloatingActionButton.extended(
                  onPressed: _openOfferRide,
                  icon: const Icon(Icons.add_road),
                  label: const Text('Offer a ride'),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _selectTab,
            animationDuration: const Duration(milliseconds: 400),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Home',
              ),
              if (user.isDriver)
                const NavigationDestination(
                  icon: Icon(Icons.route_outlined),
                  selectedIcon: Icon(Icons.route),
                  label: 'My rides',
                )
              else
                const NavigationDestination(
                  icon: Icon(Icons.search),
                  label: 'Search',
                ),
              NavigationDestination(
                icon: tripsIcon,
                selectedIcon: Icon(
                  user.isDriver ? Icons.groups : Icons.confirmation_number,
                ),
                label: user.isDriver ? 'Bookings' : 'Trips',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Page doosre tab par jaye to bhi is tab ki haalat (scroll, form) yaad rahe
class _KeepAlive extends StatefulWidget {
  final Widget child;

  const _KeepAlive({required this.child});

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
