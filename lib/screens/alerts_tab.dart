import 'package:flutter/material.dart';

import '../services/contact_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/state_views.dart';
import '../widgets/user_avatar.dart';

/// Notification Center: booking updates for this user, newest first.
class AlertsTab extends StatelessWidget {
  final AppUser user;
  final List<Booking> bookings;
  final bool loading;

  /// Abhi maujood rides ki IDs (null = abhi load nahi hui). Jo booking kisi
  /// hatayi gayi ride ki hai, wo "Ride cancelled" dikhti hai.
  final Set<String>? activeRideIds;

  const AlertsTab({
    super.key,
    required this.user,
    required this.bookings,
    required this.loading,
    this.activeRideIds,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          Text('Alerts', style: text.headlineMedium),
          const SizedBox(height: 4),
          Text(
            user.isDriver
                ? 'Riders who booked a seat on your rides.'
                : 'Seats you have booked.',
            style: text.bodyLarge?.copyWith(color: AppColors.slate),
          ),
          const SizedBox(height: 20),
          if (loading)
            const LoadingNote()
          else if (bookings.isEmpty)
            EmptyNote(
              icon: Icons.notifications_none,
              title: 'Nothing here yet',
              body: user.isDriver
                  ? 'When a rider books a seat on your ride, you will see it here.'
                  : 'When you book a seat, the confirmation shows up here.',
            )
          else
            for (final b in bookings)
              _AlertTile(
                booking: b,
                user: user,
                cancelled:
                    activeRideIds != null && !activeRideIds!.contains(b.rideId),
              ),
        ],
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  final Booking booking;
  final AppUser user;
  final bool cancelled;

  const _AlertTile({
    required this.booking,
    required this.user,
    required this.cancelled,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final route = booking.route.isEmpty ? 'your ride' : booking.route;
    final title = cancelled
        ? 'Ride cancelled'
        : user.isDriver
        ? '${booking.passengerName} booked a seat'
        : 'Seat confirmed';
    final body = booking.time.isEmpty ? route : '$route at ${booking.time}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: cancelled ? const Color(0xFFF2C7C4) : AppColors.line,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cancelled)
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFFFCEEEE),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.event_busy,
                color: AppColors.danger,
                size: 20,
              ),
            )
          else if (user.isDriver)
            UserAvatar(
              uid: booking.passengerId,
              name: booking.passengerName,
              radius: 20,
            )
          else
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.mint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.event_seat,
                color: AppColors.pine,
                size: 20,
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleMedium),
                const SizedBox(height: 2),
                Text(body, style: text.bodyMedium),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(_ago(booking.createdAt), style: text.bodyMedium),
              // Driver: rider ko call (agar rider ne number diya ho)
              if (user.isDriver &&
                  !cancelled &&
                  booking.passengerPhone.isNotEmpty)
                IconButton.filledTonal(
                  tooltip:
                      'Call ${booking.passengerName}, ${ContactService.pretty(booking.passengerPhone)}',
                  onPressed: () => ContactService.call(booking.passengerPhone),
                  icon: const Icon(Icons.call, color: AppColors.pine),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _ago(DateTime? t) {
  if (t == null) return 'now';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inHours < 1) return '${d.inMinutes}m';
  if (d.inDays < 1) return '${d.inHours}h';
  return '${d.inDays}d';
}
