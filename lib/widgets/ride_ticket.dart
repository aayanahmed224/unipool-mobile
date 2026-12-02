import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/ride_details_screen.dart';
import '../services/auth_service.dart';
import '../services/ride_service.dart';
import '../theme.dart';
import '../user_data.dart';
import 'bits.dart';
import 'booking_sheet.dart';
import 'offer_ride_sheet.dart';
import 'user_avatar.dart';

/// List of ride tickets with booking / cancel handled inside.
class RideList extends StatefulWidget {
  final List<RidePool> rides;
  final AppUser user;
  final Set<String> bookedRideIds;
  final bool openDetailsOnTap;

  /// Ride ke upar chhoti line, e.g. "Starts 1.2 km from your pickup"
  final Map<String, String> notes;

  const RideList({
    super.key,
    required this.rides,
    required this.user,
    required this.bookedRideIds,
    this.openDetailsOnTap = true,
    this.notes = const {},
  });

  @override
  State<RideList> createState() => _RideListState();
}

class _RideListState extends State<RideList> {
  final Set<String> _busy = {};

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _book(RidePool ride) async {
    setState(() => _busy.add(ride.id));
    try {
      // Confirm sheet: kiraya, payment ka tareeqa, phir booking
      final booked = await showBookingSheet(context, ride, widget.user);
      if (booked == true) _showMessage('Seat booked with ${ride.driverName}.');
    } finally {
      if (mounted) setState(() => _busy.remove(ride.id));
    }
  }

  Future<void> _cancel(RidePool ride) async {
    final reason = await askCancelReason(
      context,
      title: 'Cancel this ride?',
      body:
          '${ride.route}, ${ride.dayLabel} ${ride.time}. Riders who booked get a notification.',
      reasons: const [
        'Change of plans',
        'Vehicle problem',
        'Running late / emergency',
        'Not enough riders',
        'Other',
      ],
      confirmLabel: 'Cancel ride',
    );
    if (reason == null) return;
    try {
      await RideService.cancelRide(ride, reason);
      _showMessage(
        'Ride cancelled. If a rider already paid, refund them from Bookings > Cancelled.',
      );
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    var i = 0;
    return Column(
      children: [
        for (final ride in widget.rides)
          Appear(
            index: i++,
            child: Column(
              children: [
                if ((widget.notes[ride.id] ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 6),
                    child: Row(
                      children: [
                        Icon(Icons.near_me, size: 16, color: AppColors.pine),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            widget.notes[ride.id]!,
                            style: GoogleFonts.barlow(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.pine,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: RideTicket(
                    ride: ride,
                    action: _actionFor(ride),
                    highlight: ride.driverId == widget.user.uid,
                    onTap: widget.openDetailsOnTap
                        ? () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RideDetailsScreen(
                                ride: ride,
                                user: widget.user,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _actionFor(RidePool ride) {
    if (ride.isCancelled) {
      return StatusPill(label: 'Cancelled', color: AppColors.danger);
    }
    if (ride.isPast) {
      return StatusPill(label: 'Completed', color: AppColors.slate);
    }
    if (ride.driverId == widget.user.uid) {
      // Apni ride: badlo ya cancel karo
      return PopupMenuButton<String>(
        tooltip: 'Ride options',
        onSelected: (v) =>
            v == 'edit' ? showEditRideSheet(context, ride) : _cancel(ride),
        itemBuilder: (_) => [
          const PopupMenuItem(
            value: 'edit',
            child: ListTile(
              leading: Icon(Icons.edit_outlined),
              title: Text('Edit ride'),
            ),
          ),
          PopupMenuItem(
            value: 'cancel',
            child: ListTile(
              leading: const Icon(Icons.event_busy, color: AppColors.danger),
              title: Text(
                'Cancel ride',
                style: TextStyle(color: AppColors.danger),
              ),
            ),
          ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.line, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Manage',
                style: GoogleFonts.barlow(
                  fontWeight: FontWeight.w700,
                  color: AppColors.pine,
                ),
              ),
              Icon(Icons.arrow_drop_down, color: AppColors.pine),
            ],
          ),
        ),
      );
    }
    if (widget.user.isDriver) {
      return const SizedBox.shrink();
    }
    if (widget.bookedRideIds.contains(ride.id)) {
      return const _BookedChip();
    }
    final busy = _busy.contains(ride.id);
    return FilledButton(
      onPressed: ride.seatsLeft > 0 && !busy ? () => _book(ride) : null,
      style: FilledButton.styleFrom(minimumSize: const Size(96, 42)),
      child: busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Text(ride.seatsLeft > 0 ? 'Book seat' : 'Full'),
    );
  }
}

class _BookedChip extends StatelessWidget {
  const _BookedChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle, color: AppColors.pine, size: 18),
          const SizedBox(width: 6),
          Text(
            'Booked',
            style: GoogleFonts.barlow(
              fontWeight: FontWeight.w700,
              color: AppColors.pine,
            ),
          ),
        ],
      ),
    );
  }
}

/// A ride shown as a boarding pass: time and fare on top, the route line in
/// the middle, a perforation, and the driver with the action at the bottom.
class RideTicket extends StatelessWidget {
  final RidePool ride;
  final Widget action;
  final bool highlight;
  final VoidCallback? onTap; // card par tap: map ke saath details

  const RideTicket({
    super.key,
    required this.ride,
    required this.action,
    this.highlight = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final borderColor = highlight ? AppColors.pine : AppColors.line;

    final ticket = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor, width: highlight ? 1.5 : 1),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(ride.time, style: text.displaySmall),
                            const SizedBox(height: 2),
                            Text(
                              ride.dayLabel.isEmpty
                                  ? 'Departure'
                                  : 'Departs ${ride.dayLabel}',
                              style: text.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Rs ${ride.pricePerSeat}',
                            style: GoogleFonts.barlowSemiCondensed(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          Text('per seat', style: text.bodyMedium),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: _RouteLine(from: ride.from, to: ride.to),
                      ),
                      if (onTap != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.map_outlined,
                              size: 18,
                              color: AppColors.pine,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Map',
                              style: GoogleFonts.barlow(
                                fontWeight: FontWeight.w600,
                                color: AppColors.pine,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  if (ride.prefs.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    PrefChips(prefs: ride.prefs),
                  ],
                ],
              ),
            ),
            _Perforation(borderColor: borderColor),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 14, 14),
              child: Row(
                children: [
                  UserAvatar(uid: ride.driverId, name: ride.driverName),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                ride.driverName,
                                style: text.titleMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            IdBadge(uid: ride.driverId),
                            const SizedBox(width: 4),
                            RatingBadge(uid: ride.driverId, size: 12.5),
                          ],
                        ),
                        Row(
                          children: [
                            Icon(
                              vehicleIcon(ride.vehicleType),
                              size: 15,
                              color: AppColors.slate,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                ride.vehiclePlate.isEmpty
                                    ? ride.vehicle
                                    : '${ride.vehicle} · ${ride.vehiclePlate}',
                                style: text.bodyMedium,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _SeatsLeft(seats: ride.seatsLeft),
                  const SizedBox(width: 10),
                  action,
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (onTap == null) return ticket;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ticket,
    );
  }
}

class _RouteLine extends StatelessWidget {
  final String from;
  final String to;

  const _RouteLine({required this.from, required this.to});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.pine, width: 3.5),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 3,
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    color: AppColors.pine,
                  ),
                ),
                const Icon(
                  Icons.location_on,
                  color: AppColors.signal,
                  size: 22,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(from, style: style),
                const SizedBox(height: 18),
                Text(to, style: style),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Dashed tear line with half-circle notches on both edges.
class _Perforation extends StatelessWidget {
  final Color borderColor;

  const _Perforation({required this.borderColor});

  @override
  Widget build(BuildContext context) {
    Widget notch() => Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: AppColors.paper,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor),
      ),
    );

    return SizedBox(
      height: 20,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: LayoutBuilder(
              builder: (context, c) {
                const dash = 6.0, gap = 5.0;
                final count = (c.maxWidth / (dash + gap)).floor();
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(
                    count,
                    (_) => Container(
                      width: dash,
                      height: 1.5,
                      color: AppColors.line,
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned(left: -11, child: notch()),
          Positioned(right: -11, child: notch()),
        ],
      ),
    );
  }
}

class _SeatsLeft extends StatelessWidget {
  final int seats;

  const _SeatsLeft({required this.seats});

  @override
  Widget build(BuildContext context) {
    final full = seats <= 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          full ? '0' : '$seats',
          style: GoogleFonts.barlowSemiCondensed(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: full ? AppColors.slate : const Color(0xFFB86E00),
            height: 1,
          ),
        ),
        Text(
          seats == 1 ? 'seat left' : 'seats left',
          style: GoogleFonts.barlow(fontSize: 12, color: AppColors.slate),
        ),
      ],
    );
  }
}
