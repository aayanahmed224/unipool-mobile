import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../services/contact_service.dart';
import '../services/place_service.dart';
import '../services/ride_service.dart';
import '../theme.dart';
import '../user_data.dart';
import 'place_field.dart';

Future<void> showOfferRideSheet(BuildContext context, AppUser driver) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _OfferRideForm(driver: driver),
  );
}

class _OfferRideForm extends StatefulWidget {
  final AppUser driver;

  const _OfferRideForm({required this.driver});

  @override
  State<_OfferRideForm> createState() => _OfferRideFormState();
}

class _OfferRideFormState extends State<_OfferRideForm> {
  Place? _from;
  Place? _to;
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 0);
  int _seats = 1;
  late final _fareCtrl = TextEditingController(text: '100');
  late final _vehicleCtrl = TextEditingController(text: widget.driver.vehicle);
  bool _posting = false;

  @override
  void dispose() {
    _fareCtrl.dispose();
    _vehicleCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _post() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_from == null || _to == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Choose the pickup and drop-off on the map.'),
        ),
      );
      return;
    }
    if (PlaceService.km(_from!.point, _to!.point) < 0.3) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Pickup and drop-off are too close. Pick two places.'),
        ),
      );
      return;
    }
    final fare = int.tryParse(_fareCtrl.text.trim());
    if (fare == null || fare < 0) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Enter the fare per seat in rupees.')),
      );
      return;
    }

    setState(() => _posting = true);
    try {
      final timeText = _time.format(context);
      final myPhone = await ContactService.myPhone(widget.driver.uid)
          .catchError((_) => '');
      await RideService.addRide(
        driverPhone: myPhone,
        RidePool(
          driverId: widget.driver.uid,
          driverName: widget.driver.name,
          from: _from!.name,
          to: _to!.name,
          fromPoint: _from!.point,
          toPoint: _to!.point,
          time: timeText,
          vehicle: _vehicleCtrl.text.trim().isEmpty
              ? 'Vehicle'
              : _vehicleCtrl.text.trim(),
          seatsLeft: _seats,
          pricePerSeat: fare,
        ),
      );
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(content: Text('Ride posted. Riders can book now.')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthService.friendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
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
            Text('Offer a ride', style: text.headlineMedium),
            const SizedBox(height: 4),
            Text(
              'Riders on the same route can book your empty seats.',
              style: text.bodyLarge?.copyWith(color: AppColors.slate),
            ),
            const SizedBox(height: 20),
            PlaceField(
              label: 'Pickup',
              isPickup: true,
              value: _from,
              onChanged: (p) => setState(() => _from = p),
            ),
            const SizedBox(height: 12),
            PlaceField(
              label: 'Drop-off',
              isPickup: false,
              value: _to,
              onChanged: (p) => setState(() => _to = p),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _pickTime,
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Departure',
                        prefixIcon: Icon(Icons.schedule),
                      ),
                      child: Text(
                        _time.format(context),
                        style: text.titleMedium,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _fareCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Fare per seat',
                      prefixText: 'Rs ',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_seat_outlined, color: AppColors.slate),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Empty seats', style: text.bodyLarge)),
                  IconButton(
                    tooltip: 'One seat fewer',
                    onPressed: _seats > 1
                        ? () => setState(() => _seats--)
                        : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(
                    '$_seats',
                    style: GoogleFonts.barlowSemiCondensed(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    tooltip: 'One seat more',
                    onPressed: _seats < 6
                        ? () => setState(() => _seats++)
                        : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _vehicleCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Vehicle',
                prefixIcon: Icon(Icons.directions_car_outlined),
              ),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _posting ? null : _post,
              child: _posting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Post ride'),
            ),
          ],
        ),
      ),
    );
  }
}
