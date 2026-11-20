import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../services/contact_service.dart';
import '../services/ride_service.dart';
import '../theme.dart';
import '../user_data.dart';
import 'bits.dart';

/// Booking se pehle: ride ka khulasa, kiraya, payment ka tareeqa.
/// true = seat book ho gayi.
Future<bool?> showBookingSheet(
  BuildContext context,
  RidePool ride,
  AppUser rider,
) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _BookingSheet(ride: ride, rider: rider),
  );
}

class _BookingSheet extends StatefulWidget {
  final RidePool ride;
  final AppUser rider;

  const _BookingSheet({required this.ride, required this.rider});

  @override
  State<_BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends State<_BookingSheet> {
  String _method = PayMethod.cash;
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Rider ka number booking ke saath (sirf driver dekh sakta hai)
      final myPhone = await ContactService.myPhone(widget.rider.uid)
          .catchError((_) => '');
      await RideService.bookSeat(
        ride: widget.ride,
        passenger: widget.rider,
        passengerPhone: myPhone,
        payMethod: _method,
      );
      if (mounted) Navigator.pop(context, true);
    } on BookingException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final text = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text('Book a seat', style: text.headlineMedium),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ride.route, style: text.titleMedium),
                const SizedBox(height: 4),
                Text(
                  '${ride.dayLabel.isEmpty ? '' : '${ride.dayLabel}, '}${ride.time} with ${ride.driverName}',
                  style: text.bodyMedium,
                ),
                if (ride.prefs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  PrefChips(prefs: ride.prefs),
                ],
                const Divider(height: 26),
                Row(
                  children: [
                    Expanded(child: Text('1 seat', style: text.bodyLarge)),
                    Text(
                      'Rs ${ride.pricePerSeat}',
                      style: GoogleFonts.barlowSemiCondensed(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text('How will you pay?', style: text.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in PayMethod.all)
                ChoiceChip(
                  avatar: Icon(_iconFor(m), size: 18),
                  label: Text(PayMethod.label(m)),
                  selected: _method == m,
                  onSelected: (_) => setState(() => _method = m),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _method == PayMethod.cash
                ? 'Pay the driver in cash at pickup.'
                : 'After booking you will see the driver\'s ${PayMethod.label(_method)} account. Send the fare and tap "I have paid". The driver confirms and you get a receipt.',
            style: text.bodyMedium,
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.dangerSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _confirm,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Text('Confirm booking, Rs ${ride.pricePerSeat}'),
          ),
        ],
      ),
    );
  }
}

IconData _iconFor(String m) => switch (m) {
  PayMethod.cash => Icons.payments_outlined,
  PayMethod.bank => Icons.account_balance_outlined,
  _ => Icons.account_balance_wallet_outlined,
};

IconData payIcon(String m) => _iconFor(m);
