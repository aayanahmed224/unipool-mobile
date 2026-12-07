import 'package:flutter/material.dart';

import '../screens/account_screens.dart';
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
  // Account rider aur driver dono ho sakta hai: is booking mein kaun hoon
  bool get _iAmDriver => widget.user.uid == widget.booking.driverId;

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
      body:
          'Your seat goes back to the ride and ${b.driverName.split(' ').first} gets a notification.',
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

  /// "I'm here" sirf ride ke qareeb (1 ghanta pehle se) dikhe
  bool get _canArrive {
    final when = widget.ride?.departAt ?? b.departAt;
    if (when == null) return true;
    return DateTime.now().isAfter(when.subtract(const Duration(hours: 1)));
  }

  Future<void> _arrived() async {
    final first = b.passengerName.split(' ').first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('At the pickup point?'),
        content: Text('$first gets a notification that you have arrived.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not yet'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("I'm here"),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await RideService.markArrived(b);
      _msg('$first has been told you are here.');
    } catch (e) {
      _msg(AuthService.friendlyError(e));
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

  Future<void> _confirmRefund() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Refund sent?'),
        content: Text(
          'Confirm that you returned Rs ${b.price} to ${b.passengerName}. They get a refund slip.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not yet'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes, refunded'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await RideService.markRefunded(b);
      _msg('Refund recorded. Refund slip sent.');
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

    // Cancel hui ride jis ke paise mil chuke the: refund baqi
    final refundDue = state == TripState.cancelled && b.isPaid;

    final payLabel = refundDue
        ? 'Refund due'
        : switch (b.payStatus) {
            'paid' => 'Paid',
            'refunded' => 'Refunded',
            'sent' => _iAmDriver ? 'Rider says paid' : 'Waiting for driver',
            _ => 'Not paid',
          };
    final payColor = refundDue
        ? AppColors.danger
        : switch (b.payStatus) {
            'paid' || 'refunded' => AppColors.pine,
            'sent' => const Color(0xFFB86E00),
            _ => AppColors.slate,
          };

    String cancelNote = '';
    if (state == TripState.cancelled) {
      if (b.isCancelled) {
        final who = b.cancelledBy == 'rider'
            ? (_iAmDriver
                  ? '${b.passengerName.split(' ').first} cancelled'
                  : 'You cancelled')
            : 'Cancelled';
        cancelNote = b.cancelReason.isEmpty ? who : '$who: ${b.cancelReason}';
      } else {
        final r = widget.ride?.cancelReason ?? '';
        cancelNote = r.isEmpty
            ? 'The driver cancelled this ride.'
            : 'The driver cancelled: $r';
      }
    }

    if (refundDue) {
      cancelNote += _iAmDriver
          ? '\n${b.passengerName.split(' ').first} paid Rs ${b.price}. Return it, then tap Refund sent.'
          : '\nYou paid Rs ${b.price}. The driver should return it.';
    } else if (b.isRefunded) {
      cancelNote += '\nRs ${b.price} refunded.';
    }

    final actions = <Widget>[
      if (state == TripState.upcoming) ...[
        _ChatAction(
          bookingId: b.id,
          me: widget.user.uid,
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
        if (_iAmDriver && !b.driverArrived && _canArrive)
          _Action(
            icon: Icons.where_to_vote_outlined,
            label: "I'm here",
            onTap: _arrived,
          ),
      ],
      if (state != TripState.cancelled &&
          !_iAmDriver &&
          !b.isPaid &&
          b.price > 0)
        _Action(
          icon: Icons.account_balance_wallet_outlined,
          label: b.payStatus == 'sent' ? 'Paid' : 'Pay',
          onTap: () => showPaySheet(context, b),
        ),
      if (state != TripState.cancelled &&
          _iAmDriver &&
          !b.isPaid &&
          b.price > 0)
        _Action(
          icon: Icons.price_check,
          label: 'Got paid',
          onTap: _confirmPaid,
        ),
      if (b.isPaid || b.isRefunded)
        _Action(
          icon: Icons.receipt_long_outlined,
          label: 'Receipt',
          onTap: () => _open(ReceiptScreen(booking: b)),
        ),
      if (refundDue && _iAmDriver)
        _Action(
          icon: Icons.currency_exchange,
          label: 'Refund sent',
          onTap: _confirmRefund,
        ),
      if (b.isRefunded)
        _Action(
          icon: Icons.assignment_return_outlined,
          label: 'Refund slip',
          onTap: () => _open(ReceiptScreen(booking: b, refund: true)),
        ),
      if (refundDue && !_iAmDriver)
        _Action(
          icon: Icons.chat_bubble_outline,
          label: 'Ask for refund',
          onTap: () => _open(ChatScreen(booking: b, me: widget.user)),
        ),
      if (state == TripState.past) ...[
        _Action(
          icon: Icons.chat_bubble_outline,
          label: 'Chat',
          onTap: () => _open(ChatScreen(booking: b, me: widget.user)),
        ),
      ],
    ];

    // Shikayat / block (admin panel tak jati hai)
    actions.add(
      _Action(
        icon: Icons.flag_outlined,
        label: 'Report',
        onTap: () => showReportSheet(
          context,
          me: widget.user,
          againstUid: otherUid,
          againstName: otherName.isEmpty ? 'this user' : otherName,
          bookingId: b.id,
        ),
      ),
    );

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
                      Text(
                        b.route.isEmpty ? 'Ride' : b.route,
                        style: text.titleMedium,
                      ),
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
            trailing:
                (state == TripState.cancelled && !refundDue && !b.isRefunded) ||
                    b.price == 0
                ? null
                : StatusPill(label: payLabel, color: payColor),
            onTap: () => _open(ReviewsScreen(uid: otherUid, name: otherName)),
          ),
          if (state == TripState.upcoming && b.driverArrived)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.mint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.where_to_vote, color: AppColors.pine),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _iAmDriver
                          ? 'You told ${b.passengerName.split(' ').first} you are at the pickup (${clockText(b.arrivedAt!)}).'
                          : '${b.driverName.split(' ').first} has arrived at the pickup point (${clockText(b.arrivedAt!)}). Please come out.',
                      style: text.bodyMedium?.copyWith(color: AppColors.ink),
                    ),
                  ),
                ],
              ),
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

/// Chat button + na parhe messages ka badge
class _ChatAction extends StatefulWidget {
  final String bookingId;
  final String me;
  final VoidCallback onTap;

  const _ChatAction({
    required this.bookingId,
    required this.me,
    required this.onTap,
  });

  @override
  State<_ChatAction> createState() => _ChatActionState();
}

class _ChatActionState extends State<_ChatAction> {
  late final _count = ChatService.unreadCount(widget.bookingId, widget.me);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: _count,
      builder: (context, snap) {
        final n = snap.data ?? 0;
        return TextButton.icon(
          onPressed: widget.onTap,
          icon: Badge(
            isLabelVisible: n > 0,
            label: Text('$n'),
            child: const Icon(Icons.chat_bubble_outline, size: 19),
          ),
          label: Text(n > 0 ? 'Chat ($n new)' : 'Chat'),
        );
      },
    );
  }
}
