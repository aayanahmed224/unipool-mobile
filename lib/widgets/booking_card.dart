import 'package:flutter/material.dart';

import '../screens/trip_screens.dart';
import '../services/auth_service.dart';
import '../services/contact_service.dart';
import '../services/ride_service.dart';
import '../services/social_service.dart';
import '../theme.dart';
import '../user_data.dart';
import 'bits.dart';
import 'user_avatar.dart';

/// Booking ki haalat, ride ke saath mila kar
enum TripState { upcoming, past, cancelled }

TripState tripState(Booking b, RidePool? ride, {required bool ridesLoaded}) {
  if (b.isCancelled) return TripState.cancelled;
  if (ride?.isCancelled ?? false) return TripState.cancelled;
  // Purani rides delete hoti thin: ride hi nahi = cancel
  if (ridesLoaded && ride == null && b.departAt == null) {
    return TripState.cancelled;
  }
  final when = ride?.when ?? b.departAt;
  if (when != null && DateTime.now().isAfter(when.add(rideGrace))) {
    return TripState.past;
  }
  return TripState.upcoming;
}

/// Ek booking: rider ke liye "trip", driver ke liye "booking".
/// Chat, live location, call, payment, receipt, review, cancel sab yahin.
class BookingCard extends StatefulWidget {
  final Booking booking;
  final AppUser user;
  final RidePool? ride;
  final TripState state;

  const BookingCard({
    super.key,
    required this.booking,
    required this.user,
    required this.ride,
    required this.state,
  });

  @override
  State<BookingCard> createState() => _BookingCardState();
}

class _BookingCardState extends State<BookingCard> {
  late Future<bool> _reviewed = ReviewService.done(
    widget.booking.id,
    widget.user.uid,
  );
  bool _busy = false;

  Booking get b => widget.booking.fillFrom(widget.ride);
  bool get _iAmDriver => widget.user.isDriver;

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> _call() async {
    final phone = _iAmDriver
        ? b.passengerPhone
        : await ContactService.driverPhone(b.rideId);
    if (phone.isEmpty) {
      _msg('No mobile number added. Send a message instead.');
      return;
    }
    await ContactService.call(phone);
  }

  Future<void> _cancelSeat() async {
    final reason = await askCancelReason(
      context,
      title: 'Cancel your seat?',
      body: 'Your seat goes back to the ride and ${b.driverName.split(' ').first} gets a notification.',
      reasons: const [
        'Change of plans',
        'Found another ride',
        'Driver asked me to cancel',
        'Booked by mistake',
        'Other',
      ],
      confirmLabel: 'Cancel seat',
    );
    if (reason == null) return;
    setState(() => _busy = true);
    try {
      await RideService.cancelBooking(b, reason);
      _msg('Seat cancelled.');
    } catch (e) {
      _msg(AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmPaid() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Payment received?'),
        content: Text(
          'Confirm that ${b.passengerName} paid Rs ${b.price} (${PayMethod.label(b.payMethod)}). They get a receipt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not yet'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes, received'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await RideService.confirmPayment(b);
      _msg('Payment confirmed. Receipt sent.');
    } catch (e) {
      _msg(AuthService.friendlyError(e));
    }
  }

  Future<void> _review() async {
    final done = await showReviewSheet(context, booking: b, me: widget.user);
    if (done == true) {
      setState(() => _reviewed = Future.value(true));
      _msg('Thanks for your review.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final state = widget.state;
    final otherName = _iAmDriver ? b.passengerName : b.driverName;
    final otherUid = _iAmDriver ? b.passengerId : b.driverId;
    final when = widget.ride?.departAt ?? b.departAt;
    final whenText = when == null
        ? b.time
        : '${dayText(when)}, ${b.time.isEmpty ? clockText(when) : b.time}';

    final (pillLabel, pillColor, pillIcon) = switch (state) {
      TripState.upcoming => ('Upcoming', AppColors.pine, Icons.schedule),
      TripState.past => ('Completed', AppColors.slate, Icons.check),
      TripState.cancelled => ('Cancelled', AppColors.danger, Icons.close),
    };

    final payLabel = switch (b.payStatus) {
      'paid' => 'Paid',
      'sent' => _iAmDriver ? 'Rider says paid' : 'Waiting for driver',
      _ => 'Not paid',
    };
    final payColor = switch (b.payStatus) {
      'paid' => AppColors.pine,
      'sent' => const Color(0xFFB86E00),
      _ => AppColors.slate,
    };

    String cancelNote = '';
    if (state == TripState.cancelled) {
      if (b.isCancelled) {
        final who = b.cancelledBy == 'rider'
            ? (_iAmDriver ? '${b.passengerName.split(' ').first} cancelled' : 'You cancelled')
            : 'Cancelled';
        cancelNote = b.cancelReason.isEmpty ? who : '$who: ${b.cancelReason}';
      } else {
        final r = widget.ride?.cancelReason ?? '';
        cancelNote = r.isEmpty
            ? 'The driver cancelled this ride.'
            : 'The driver cancelled: $r';
      }
    }

    final actions = <Widget>[
      if (state == TripState.upcoming) ...[
        _Action(
          icon: Icons.chat_bubble_outline,
          label: 'Chat',
          onTap: () => _open(ChatScreen(booking: b, me: widget.user)),
        ),
        _Action(icon: Icons.call_outlined, label: 'Call', onTap: _call),
        _Action(
          icon: Icons.near_me_outlined,
          label: 'Live',
          onTap: () => _open(
            LiveLocationScreen(booking: b, me: widget.user, ride: widget.ride),
          ),
        ),
      ],
      if (state != TripState.cancelled && !_iAmDriver && !b.isPaid && b.price > 0)
        _Action(
          icon: Icons.account_balance_wallet_outlined,
          label: b.payStatus == 'sent' ? 'Paid' : 'Pay',
          onTap: () => showPaySheet(context, b),
        ),
      if (state != TripState.cancelled && _iAmDriver && !b.isPaid && b.price > 0)
        _Action(
          icon: Icons.price_check,
          label: 'Got paid',
          onTap: _confirmPaid,
        ),
      if (b.isPaid)
        _Action(
          icon: Icons.receipt_long_outlined,
          label: 'Receipt',
          onTap: () => _open(ReceiptScreen(booking: b)),
        ),
      if (state == TripState.past) ...[
        _Action(
          icon: Icons.chat_bubble_outline,
          label: 'Chat',
          onTap: () => _open(ChatScreen(booking: b, me: widget.user)),
        ),
      ],
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(b.route.isEmpty ? 'Ride' : b.route, style: text.titleMedium),
                      const SizedBox(height: 2),
                      Text(whenText, style: text.bodyMedium),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(label: pillLabel, color: pillColor, icon: pillIcon),
              ],
            ),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            leading: UserAvatar(uid: otherUid, name: otherName, radius: 20),
            title: Text(
              otherName.isEmpty ? (_iAmDriver ? 'Rider' : 'Driver') : otherName,
              style: text.titleMedium,
            ),
            subtitle: Row(
              children: [
                RatingBadge(uid: otherUid),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    'Rs ${b.price}, ${PayMethod.label(b.payMethod)}',
                    style: text.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            trailing: state == TripState.cancelled || b.price == 0
                ? null
                : StatusPill(label: payLabel, color: payColor),
            onTap: () => _open(ReviewsScreen(uid: otherUid, name: otherName)),
          ),
          if (cancelNote.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text(
                cancelNote,
                style: text.bodyMedium?.copyWith(color: AppColors.danger),
              ),
            ),
          if (actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Wrap(spacing: 2, children: actions),
            ),
          if (state == TripState.past)
            FutureBuilder<bool>(
              future: _reviewed,
              builder: (context, snap) {
                if (snap.data != false) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: FilledButton.icon(
                    onPressed: _review,
                    icon: const Icon(Icons.star_rounded),
                    label: Text('Rate ${otherName.split(' ').first}'),
                  ),
                );
              },
            ),
          if (state == TripState.upcoming && !_iAmDriver)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextButton.icon(
                onPressed: _busy ? null : _cancelSeat,
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                icon: const Icon(Icons.event_busy),
                label: const Text('Cancel my seat'),
              ),
            ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _Action({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 19),
      label: Text(label),
    );
  }
}
