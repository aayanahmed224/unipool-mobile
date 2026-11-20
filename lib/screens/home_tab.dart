import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/admin_service.dart';
import 'account_screens.dart';
import '../services/auth_service.dart';
import '../services/ride_service.dart';
import '../widgets/route_map.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/bits.dart';
import '../widgets/booking_card.dart';
import '../widgets/ride_ticket.dart';
import '../widgets/state_views.dart';
import '../widgets/uni_logo.dart';
import '../widgets/user_avatar.dart';

/// Home: driver aur rider ke liye alag.
///  - Rider: "Where to?", agla trip, map, book ho sakne wali rides
///  - Driver: dashboard (rides, riders, kamai), Offer a ride, agli rides
class HomeTab extends StatelessWidget {
  final AppUser user;
  final Stream<List<RidePool>> rides;
  final List<Booking> bookings;
  final Set<String> bookedRideIds;
  final VoidCallback onSearchTap;
  final VoidCallback onOfferRide;
  final VoidCallback onOpenTrips;

  const HomeTab({
    super.key,
    required this.user,
    required this.rides,
    required this.bookings,
    required this.bookedRideIds,
    required this.onSearchTap,
    required this.onOfferRide,
    required this.onOpenTrips,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<RidePool>>(
      stream: rides,
      builder: (context, snap) {
        final all = snap.data ?? const <RidePool>[];
        final byId = {for (final r in all) r.id: r};
        final active = all.where((r) => r.isActive).toList()
          ..sort((a, b) => a.when.compareTo(b.when));

        // Upar status bar ke peeche hara patta: scroll karte waqt content
        // ghadi / battery ke neeche na dikhe
        return Column(
          children: [
            Container(
              height: MediaQuery.of(context).padding.top,
              color: AppColors.headerTop,
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: _list(context, snap, all, byId, active),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _list(
    BuildContext context,
    AsyncSnapshot<List<RidePool>> snap,
    List<RidePool> all,
    Map<String, RidePool> byId,
    List<RidePool> active,
  ) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _Header(
          user: user,
          stats: user.isDriver
              ? _driverStats(all)
              : _riderStats(byId, snap.hasData),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: user.isDriver
                ? _driverBody(context, snap, active, byId)
                : _riderBody(context, snap, active, byId),
          ),
        ),
      ],
    );
  }

  // ---------------- Rider ----------------

  List<(String, String)> _riderStats(Map<String, RidePool> rides, bool loaded) {
    var upcoming = 0, done = 0;
    for (final b in bookings) {
      switch (tripState(b, rides[b.rideId], ridesLoaded: loaded)) {
        case TripState.upcoming:
          upcoming++;
        case TripState.past:
          done++;
        case TripState.cancelled:
          break;
      }
    }
    return [('$upcoming', 'Upcoming'), ('$done', 'Rides taken')];
  }

  List<Widget> _riderBody(
    BuildContext context,
    AsyncSnapshot<List<RidePool>> snap,
    List<RidePool> active,
    Map<String, RidePool> byId,
  ) {
    final text = Theme.of(context).textTheme;
    final others = active
        .where(
          (r) =>
              r.driverId != user.uid &&
              !BlockService.blocked.contains(r.driverId),
        )
        .toList();
    final next =
        bookings
            .where(
              (b) =>
                  tripState(b, byId[b.rideId], ridesLoaded: snap.hasData) ==
                  TripState.upcoming,
            )
            .toList()
          ..sort(
            (a, b) => (byId[a.rideId]?.when ?? DateTime(2100)).compareTo(
              byId[b.rideId]?.when ?? DateTime(2100),
            ),
          );

    return [
      const _AnnouncementBar(),
      _WhereToPill(onTap: onSearchTap),
      if (next.isNotEmpty) ...[
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(child: Text('Your next trip', style: text.titleLarge)),
            TextButton(onPressed: onOpenTrips, child: const Text('All trips')),
          ],
        ),
        const SizedBox(height: 8),
        Appear(
          child: BookingCard(
            key: ValueKey(next.first.id),
            booking: next.first,
            user: user,
            ride: byId[next.first.rideId],
            state: TripState.upcoming,
          ),
        ),
      ],
      const SizedBox(height: 16),
      _MiniMap(rides: active),
      const SizedBox(height: 26),
      _SectionTitle('Rides you can book', count: others.length),
      if (snap.hasError)
        ErrorNote(message: AuthService.friendlyError(snap.error!))
      else if (snap.connectionState == ConnectionState.waiting)
        const LoadingNote()
      else if (others.isEmpty)
        const EmptyNote(
          icon: Icons.directions_car_outlined,
          title: 'No rides right now',
          body: 'New rides show up here as soon as a driver posts one.',
        )
      else
        RideList(rides: others, user: user, bookedRideIds: bookedRideIds),
    ];
  }

  // ---------------- Driver ----------------

  List<(String, String)> _driverStats(List<RidePool> all) {
    final upcoming = all
        .where((r) => r.driverId == user.uid && r.isActive)
        .length;
    final cancelledRides = {
      for (final r in all)
        if (r.isCancelled) r.id,
    };
    final live = bookings
        .where((b) => !b.isCancelled && !cancelledRides.contains(b.rideId))
        .toList();
    // Sirf woh paise jo rakhne hain (cancel ride ke paise refund honge)
    final earned = live
        .where((b) => b.isPaid)
        .fold<int>(0, (s, b) => s + b.price);
    return [
      ('$upcoming', 'Upcoming rides'),
      ('${live.length}', 'Riders'),
      ('Rs $earned', 'Received'),
    ];
  }

  List<Widget> _driverBody(
    BuildContext context,
    AsyncSnapshot<List<RidePool>> snap,
    List<RidePool> active,
    Map<String, RidePool> byId,
  ) {
    final mine = active.where((r) => r.driverId == user.uid).toList();
    final toConfirm = bookings
        .where((b) => !b.isCancelled && b.payStatus == 'sent')
        .length;

    return [
      const _AnnouncementBar(),
      _BigAction(
        icon: Icons.add_road,
        title: 'Offer a ride',
        body: 'Post your route, date and empty seats',
        onTap: onOfferRide,
      ),
      if (toConfirm > 0) ...[
        const SizedBox(height: 12),
        Appear(
          child: Material(
            color: const Color(0x26F2A531),
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              leading: const Icon(Icons.price_check, color: Color(0xFFB86E00)),
              title: Text(
                toConfirm == 1
                    ? '1 rider says they paid'
                    : '$toConfirm riders say they paid',
              ),
              subtitle: const Text('Check and confirm in Bookings'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenTrips,
            ),
          ),
        ),
      ],
      const SizedBox(height: 24),
      _SectionTitle('Your next rides', count: mine.length),
      if (snap.hasError)
        ErrorNote(message: AuthService.friendlyError(snap.error!))
      else if (snap.connectionState == ConnectionState.waiting)
        const LoadingNote()
      else if (mine.isEmpty)
        EmptyNote(
          icon: Icons.add_road,
          title: 'You have no upcoming rides',
          body:
              'Post your route so riders heading the same way can book a seat.',
          actionLabel: 'Offer a ride',
          onAction: onOfferRide,
        )
      else
        RideList(rides: mine, user: user, bookedRideIds: const {}),
      const SizedBox(height: 16),
      _MiniMap(rides: mine),
    ];
  }
}

/// Naya header: hara gradient, logo, salaam (waqt ke hisaab se), photo,
/// aur choti stats.
class _Header extends StatelessWidget {
  final AppUser user;
  final List<(String, String)> stats;

  const _Header({required this.user, required this.stats});

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.headerTop, AppColors.headerBottom],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const UniLogo(size: 30, withBackground: false),
              const SizedBox(width: 8),
              Text(
                'UniPool',
                style: GoogleFonts.barlowSemiCondensed(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              _ModeToggle(user: user),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _greeting,
                      style: GoogleFonts.barlow(
                        fontSize: 16,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.firstName,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.barlowSemiCondensed(
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              height: 1.1,
                            ),
                          ),
                        ),
                        if (user.isVerified) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.verified, color: AppColors.signal),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  color: AppColors.signal,
                  shape: BoxShape.circle,
                ),
                child: UserAvatar(
                  uid: user.uid,
                  name: user.name,
                  photo: user.photo,
                  radius: 26,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              for (var i = 0; i < stats.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: _Stat(value: stats[i].$1, label: stats[i].$2),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;

  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 500),
            builder: (_, t, child) => Opacity(opacity: t, child: child),
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.barlowSemiCondensed(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.barlow(
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

class _BigAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  const _BigAction({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.signal,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.35),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: const Color(0xFF1C2421)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.barlow(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1C2421),
                      ),
                    ),
                    Text(
                      body,
                      style: GoogleFonts.barlow(
                        fontSize: 14,
                        color: const Color(0xFF3B3226),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward, color: Color(0xFF1C2421)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small non-interactive map of rides; tap opens the full map.
class _MiniMap extends StatelessWidget {
  final List<RidePool> rides;

  const _MiniMap({required this.rides});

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
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 4),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.open_in_full, size: 16, color: AppColors.pine),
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
        builder: (context, snap) => RouteMap(
          rides: (snap.data ?? const <RidePool>[])
              .where((r) => r.isActive)
              .toList(),
          interactive: true,
        ),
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
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(
            children: [
              Icon(Icons.search, color: AppColors.pine),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Where are you going?',
                  style: GoogleFonts.barlow(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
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

/// Admin panel se aaya announcement (config/app), sab users ko
class _AnnouncementBar extends StatefulWidget {
  const _AnnouncementBar();

  @override
  State<_AnnouncementBar> createState() => _AnnouncementBarState();
}

class _AnnouncementBarState extends State<_AnnouncementBar> {
  late final _stream = AppConfigService.watchAnnouncement();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Announcement?>(
      stream: _stream,
      builder: (context, snap) {
        final a = snap.data;
        if (a == null) return const SizedBox.shrink();
        final warn = a.level == 'warning';
        final color = warn ? const Color(0xFFB86E00) : AppColors.pine;
        return Appear(
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: 0.4)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  warn ? Icons.warning_amber_rounded : Icons.campaign_outlined,
                  color: color,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    a.text,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Header mein Rider | Driver toggle: doosri taraf dabao to mode badal jata
/// hai (ek hi account se dono kaam)
class _ModeToggle extends StatelessWidget {
  final AppUser user;

  const _ModeToggle({required this.user});

  @override
  Widget build(BuildContext context) {
    Widget side(bool driver) {
      final on = user.isDriver == driver;
      return Semantics(
        button: !on,
        selected: on,
        label: driver ? 'Driver mode' : 'Rider mode',
        child: GestureDetector(
          onTap: on ? null : () => switchModeFlow(context, user),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: on ? AppColors.signal : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  driver ? Icons.two_wheeler : Icons.hail,
                  size: 16,
                  color: on ? const Color(0xFF1C2421) : Colors.white70,
                ),
                const SizedBox(width: 4),
                Text(
                  driver ? 'Driver' : 'Rider',
                  style: GoogleFonts.barlow(
                    fontWeight: FontWeight.w700,
                    color: on ? const Color(0xFF1C2421) : Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Tooltip(
      message: user.isDriver
          ? 'Tap Rider to book a seat'
          : 'Tap Driver to offer rides',
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [side(false), side(true)],
        ),
      ),
    );
  }
}
