import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/social_service.dart';
import '../theme.dart';
import '../user_data.dart';

/// Neeche se halka sa upar aa kar fade-in (lists ke liye, Insta jaisa).
/// [index] se har item thori der baad aata hai.
class Appear extends StatelessWidget {
  final Widget child;
  final int index;

  const Appear({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final delay = (index.clamp(0, 6)) * 60;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + delay),
      curve: Interval(delay / (380 + delay), 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// "★ 4.8 (12)" ya "New" (abhi koi review nahi)
class RatingBadge extends StatelessWidget {
  final String uid;
  final double size;

  const RatingBadge({super.key, required this.uid, this.size = 13});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(double, int)>(
      future: ReviewService.ratingOf(uid),
      builder: (context, snap) {
        final (avg, count) = snap.data ?? (0.0, 0);
        if (!snap.hasData) return const SizedBox.shrink();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, size: size + 3, color: AppColors.signal),
            const SizedBox(width: 2),
            Text(
              count == 0 ? 'New' : '${avg.toStringAsFixed(1)} ($count)',
              style: GoogleFonts.barlow(
                fontSize: size,
                fontWeight: FontWeight.w600,
                color: AppColors.slate,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Admin ne pehchaan pakki ki ho to chhota "ID verified" nishan
class IdBadge extends StatelessWidget {
  final String uid;
  static final Map<String, Future<bool>> _cache = {};

  const IdBadge({super.key, required this.uid});

  static Future<bool> _check(String uid) => _cache.putIfAbsent(
    uid,
    () => FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get()
        .then((d) => d.data()?['idVerified'] == true)
        .catchError((_) => false),
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _check(uid),
      builder: (context, snap) => snap.data == true
          ? Tooltip(
              message: 'ID verified by UniPool',
              child: Icon(Icons.verified_user, size: 16, color: AppColors.pine),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Ride preferences, chhote chips
class PrefChips extends StatelessWidget {
  final List<String> prefs;

  const PrefChips({super.key, required this.prefs});

  static IconData iconFor(String p) => switch (p) {
    RidePrefs.womenOnly => Icons.woman,
    RidePrefs.ac => Icons.ac_unit,
    RidePrefs.noSmoking => Icons.smoke_free,
    RidePrefs.luggage => Icons.luggage_outlined,
    RidePrefs.quiet => Icons.volume_off_outlined,
    _ => Icons.check,
  };

  @override
  Widget build(BuildContext context) {
    if (prefs.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final p in prefs)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: p == RidePrefs.womenOnly
                  ? const Color(0x33E05C9B)
                  : AppColors.mint,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  iconFor(p),
                  size: 14,
                  color: p == RidePrefs.womenOnly
                      ? const Color(0xFFC2185B)
                      : AppColors.pine,
                ),
                const SizedBox(width: 4),
                Text(
                  RidePrefs.label(p),
                  style: GoogleFonts.barlow(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Ek choti status pill (Paid, Cancelled, ...)
class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: GoogleFonts.barlow(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Wajah chunne wala dialog (ride / seat cancel)
Future<String?> askCancelReason(
  BuildContext context, {
  required String title,
  required String body,
  required List<String> reasons,
  required String confirmLabel,
}) {
  String picked = reasons.first;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(body),
              const SizedBox(height: 12),
              RadioGroup<String>(
                groupValue: picked,
                onChanged: (v) => setState(() => picked = v ?? picked),
                child: Column(
                  children: [
                    for (final r in reasons)
                      RadioListTile<String>(
                        value: r,
                        title: Text(r),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, picked),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  );
}

/// Bike ya Car: do bare dabbe (jo chuna, hara)
class VehicleTypePicker extends StatelessWidget {
  final String value; // 'bike' / 'car'
  final ValueChanged<String> onChanged;

  const VehicleTypePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    Widget tile(String type, IconData icon, String label, String hint) {
      final on = value == type;
      return Expanded(
        child: Material(
          color: on ? AppColors.mint : AppColors.card,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onChanged(type),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: on ? AppColors.pine : AppColors.line,
                  width: on ? 2 : 1,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    icon,
                    size: 30,
                    color: on ? AppColors.pine : AppColors.slate,
                  ),
                  const SizedBox(height: 4),
                  Text(label, style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    hint,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tile('bike', Icons.two_wheeler, 'Bike', '1 seat'),
        const SizedBox(width: 10),
        tile('car', Icons.directions_car, 'Car', 'Up to 6 seats'),
      ],
    );
  }
}

IconData vehicleIcon(String type) =>
    type == 'bike' ? Icons.two_wheeler : Icons.directions_car;

/// Signup par driver ke liye: gaari baad mein tasdeeq ke saath
class DriverVehicleNote extends StatelessWidget {
  const DriverVehicleNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.verified_user_outlined, color: AppColors.pine),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'After sign-up, add your bike or car in Profile > Vehicles with its number plate and registration card. You can offer rides once the UniPool team verifies it.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
