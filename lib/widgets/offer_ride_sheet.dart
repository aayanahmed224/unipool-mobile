import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../services/contact_service.dart';
import '../services/place_service.dart';
import '../services/ride_service.dart';
import '../theme.dart';
import '../user_data.dart';
import 'bits.dart';
import 'place_field.dart';
import '../screens/vehicle_screens.dart';
import '../services/vehicle_service.dart';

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
  late TimeOfDay _time = _defaultTime();
  late DateTime _date = _defaultDate();
  final Set<String> _prefs = {};
  Repeat _repeat = Repeat.once;
  int _seats = 1;

  /// Agla poora ghanta
  static TimeOfDay _defaultTime() {
    final n = DateTime.now().add(const Duration(hours: 1));
    return TimeOfDay(hour: n.hour, minute: 0);
  }

  static DateTime _defaultDate() {
    final n = DateTime.now().add(const Duration(hours: 1));
    return DateTime(n.year, n.month, n.day);
  }

  DateTime get _departAt =>
      DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  late final _fareCtrl = TextEditingController(text: '100');

  /// Driver ki gaariyan (sirf "approved" se ride post hoti hai).
  /// Bike par 1 seat, car par 6 tak.
  Map<String, Vehicle>? _vehicles;
  StreamSubscription<Map<String, Vehicle>>? _vehSub;
  String _type = 'bike';

  List<Vehicle> get _approved => [
    for (final t in const ['bike', 'car'])
      if (_vehicles?[t]?.isApproved ?? false) _vehicles![t]!,
  ];

  int get _maxSeats => _type == 'bike' ? 1 : 6;

  void _setType(String t) => setState(() {
    _type = t;
    if (_seats > _maxSeats) _seats = _maxSeats;
  });

  @override
  void initState() {
    super.initState();
    _vehSub = VehicleService.watchMine(widget.driver.uid).listen(
      (m) {
        if (!mounted) return;
        setState(() => _vehicles = m);
        // Chuni hui gaari approved na ho to pehli approved gaari
        if (!(m[_type]?.isApproved ?? false) && _approved.isNotEmpty) {
          _setType(_approved.first.type);
        }
      },
      onError: (_) {
        if (mounted) setState(() => _vehicles = {});
      },
    );
  }

  bool _posting = false;
  String? _error;

  /// Galti sheet ke andar dikhao (SnackBar sheet ke peeche chhup jata hai)
  void _fail(String m) {
    if (mounted) setState(() => _error = m);
  }

  @override
  void dispose() {
    _fareCtrl.dispose();
    _vehSub?.cancel();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _post() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_from == null || _to == null) {
      _fail('Choose the pickup and drop-off on the map.');
      return;
    }
    if (PlaceService.km(_from!.point, _to!.point) < 0.3) {
      _fail('Pickup and drop-off are too close. Pick two places.');
      return;
    }
    final vehicle = _vehicles?[_type];
    if (vehicle == null || !vehicle.isApproved) {
      _fail('Add a verified bike or car first (Profile > Vehicles).');
      return;
    }
    final fare = int.tryParse(_fareCtrl.text.trim());
    if (fare == null || fare < 0 || fare > 20000) {
      _fail('Enter the fare per seat in rupees.');
      return;
    }
    if (_departAt.isBefore(DateTime.now().add(const Duration(minutes: 5)))) {
      _fail('That time has passed. Pick a later time or date.');
      return;
    }
    if (_prefs.contains(RidePrefs.womenOnly) &&
        widget.driver.gender != 'female') {
      _fail('Only women drivers can post a women-only ride.');
      return;
    }

    setState(() {
      _posting = true;
      _error = null;
    });
    try {
      final timeText = _time.format(context);
      final myPhone = await ContactService.myPhone(widget.driver.uid)
          .catchError((_) => '');
      final payout = await ContactService.myPayout(widget.driver.uid)
          .catchError((_) => <String, String>{});
      // Ek dafa, ya aglay dinon mein bhi (rozana university commute)
      final days = repeatDates(_departAt, _repeat);
      for (final when in days) {
        await RideService.addRide(
          driverPhone: myPhone,
          payout: payout,
          RidePool(
            departAt: when,
            prefs: _prefs.toList(),
            driverId: widget.driver.uid,
            driverName: widget.driver.name,
            from: _from!.name,
            to: _to!.name,
            fromPoint: _from!.point,
            toPoint: _to!.point,
            time: timeText,
            vehicle: vehicle.model,
            vehicleType: vehicle.type,
            vehiclePlate: vehicle.plate,
            seatsLeft: _seats,
            pricePerSeat: fare,
          ),
        );
      }
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            days.length == 1
                ? 'Ride posted. Riders can book now.'
                : '${days.length} rides posted, one for each day.',
          ),
        ),
      );
    } catch (e) {
      _fail(AuthService.friendlyError(e));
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
                    onTap: _pickDate,
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Date',
                        prefixIcon: Icon(Icons.event),
                      ),
                      child: Text(dayText(_date), style: text.titleMedium),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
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
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'The ride disappears from search 15 minutes after this time.',
              style: text.bodyMedium?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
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
            _VehicleChoice(
              vehicles: _vehicles,
              approved: _approved,
              type: _type,
              onChanged: _setType,
              driver: widget.driver,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  Icon(Icons.event_seat_outlined, color: AppColors.slate),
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
                    onPressed: _seats < _maxSeats
                        ? () => setState(() => _seats++)
                        : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
            if (_from != null && _to != null) ...[
              const SizedBox(height: 8),
              _FareHint(
                km: PlaceService.km(_from!.point, _to!.point),
                onUse: (v) => setState(() => _fareCtrl.text = '$v'),
              ),
            ],
            const SizedBox(height: 16),
            Text('Repeat', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in Repeat.values)
                  ChoiceChip(
                    label: Text(r.label),
                    selected: _repeat == r,
                    onSelected: (_) => setState(() => _repeat = r),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Ride preferences', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in RidePrefs.all)
                  FilterChip(
                    avatar: Icon(PrefChips.iconFor(p), size: 18),
                    label: Text(RidePrefs.label(p)),
                    selected: _prefs.contains(p),
                    showCheckmark: false,
                    onSelected: (on) =>
                        setState(() => on ? _prefs.add(p) : _prefs.remove(p)),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            if (_error != null) ...[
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
              const SizedBox(height: 12),
            ],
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

/// Ride kitni dafa post ho (rozana university jaane walon ke liye)
enum Repeat {
  once('Only this day'),
  weekdays('Next 5 weekdays'),
  week('Every day for 7 days');

  final String label;
  const Repeat(this.label);
}

/// [first] se shuru ho kar jin dinon ride post karni hai
List<DateTime> repeatDates(DateTime first, Repeat r) {
  switch (r) {
    case Repeat.once:
      return [first];
    case Repeat.week:
      return [for (var i = 0; i < 7; i++) first.add(Duration(days: i))];
    case Repeat.weekdays:
      final out = <DateTime>[];
      var d = first;
      while (out.length < 5) {
        if (d.weekday <= DateTime.friday) out.add(d);
        d = d.add(const Duration(days: 1));
      }
      return out;
  }
}

/// Faasle se kiraye ka andaza: Rs 40 + Rs 12 har km, 10 ke qareeb
int suggestedFare(double km) {
  final raw = 40 + 12 * km;
  return ((raw / 10).round() * 10).clamp(50, 5000).toInt();
}

class _FareHint extends StatelessWidget {
  final double km;
  final ValueChanged<int> onUse;

  const _FareHint({required this.km, required this.onUse});

  @override
  Widget build(BuildContext context) {
    final fare = suggestedFare(km);
    return Row(
      children: [
        Icon(Icons.lightbulb_outline, size: 18, color: AppColors.pine),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'About ${km.toStringAsFixed(1)} km. Suggested fare Rs $fare per seat.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        TextButton(onPressed: () => onUse(fare), child: const Text('Use')),
      ],
    );
  }
}
// ======================================================================
// Ride edit (driver): waqt, date, kiraya, seats, pasand
// ======================================================================

Future<void> showEditRideSheet(BuildContext context, RidePool ride) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _EditRideForm(ride: ride),
  );
}

class _EditRideForm extends StatefulWidget {
  final RidePool ride;

  const _EditRideForm({required this.ride});

  @override
  State<_EditRideForm> createState() => _EditRideFormState();
}

class _EditRideFormState extends State<_EditRideForm> {
  late DateTime _date = DateUtils.dateOnly(widget.ride.when);
  late TimeOfDay _time = TimeOfDay.fromDateTime(widget.ride.when);
  late int _seats = widget.ride.seatsTotal;
  late final Set<String> _prefs = {...widget.ride.prefs};
  late final _fare = TextEditingController(text: '${widget.ride.pricePerSeat}');
  bool _saving = false;
  String? _error;

  void _fail(String m) {
    if (mounted) setState(() => _error = m);
  }

  /// Jitni seats book ho chuki hain, utni se kam nahi kar sakte
  int get _booked => widget.ride.seatsTotal - widget.ride.seatsLeft;

  DateTime get _departAt =>
      DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);

  @override
  void dispose() {
    _fare.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final fare = int.tryParse(_fare.text.trim());
    if (fare == null || fare < 0 || fare > 20000) {
      _fail('Enter the fare per seat.');
      return;
    }
    if (_departAt.isBefore(DateTime.now().add(const Duration(minutes: 5)))) {
      _fail('That time has passed. Pick a later time.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await RideService.updateRide(
        widget.ride,
        departAt: _departAt,
        time: _time.format(context),
        fare: fare,
        seatsTotal: _seats,
        prefs: _prefs.toList(),
      );
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _booked > 0
                ? 'Ride updated. Booked riders see the change.'
                : 'Ride updated.',
          ),
        ),
      );
    } catch (e) {
      _fail(AuthService.friendlyError(e));
      if (mounted) setState(() => _saving = false);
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
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Edit ride', style: text.headlineMedium),
            const SizedBox(height: 4),
            Text(widget.ride.route, style: text.bodyMedium),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final now = DateTime.now();
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _date.isBefore(DateUtils.dateOnly(now))
                            ? now
                            : _date,
                        firstDate: DateUtils.dateOnly(now),
                        lastDate: now.add(const Duration(days: 30)),
                      );
                      if (d != null) setState(() => _date = d);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Date',
                        prefixIcon: Icon(Icons.event),
                      ),
                      child: Text(dayText(_date), style: text.titleMedium),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime: _time,
                      );
                      if (t != null) setState(() => _time = t);
                    },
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
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _fare,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Fare per seat',
                prefixText: 'Rs ',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _booked > 0 ? 'Seats ($_booked already booked)' : 'Seats',
                    style: text.bodyLarge,
                  ),
                ),
                IconButton(
                  onPressed: _seats > (_booked < 1 ? 1 : _booked)
                      ? () => setState(() => _seats--)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('$_seats', style: text.titleLarge),
                IconButton(
                  onPressed: _seats < 6 ? () => setState(() => _seats++) : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in RidePrefs.all)
                  FilterChip(
                    avatar: Icon(PrefChips.iconFor(p), size: 18),
                    label: Text(RidePrefs.label(p)),
                    selected: _prefs.contains(p),
                    showCheckmark: false,
                    onSelected: (on) =>
                        setState(() => on ? _prefs.add(p) : _prefs.remove(p)),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[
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
              const SizedBox(height: 12),
            ],
            FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ride ke liye gaari chunna: sirf tasdeeq shuda (approved) bike / car.
class _VehicleChoice extends StatelessWidget {
  final Map<String, Vehicle>? vehicles;
  final List<Vehicle> approved;
  final String type;
  final ValueChanged<String> onChanged;
  final AppUser driver;

  const _VehicleChoice({
    required this.vehicles,
    required this.approved,
    required this.type,
    required this.onChanged,
    required this.driver,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (vehicles == null) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (approved.isEmpty) {
      final pending = vehicles!.values.any((v) => v.isPending);
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  pending ? Icons.hourglass_top : Icons.no_crash_outlined,
                  color: pending ? const Color(0xFFB86E00) : AppColors.slate,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    pending
                        ? 'Your vehicle is under review. You can post rides once it is verified.'
                        : 'Add your bike or car with its number plate and registration card. Rides can only use a verified vehicle.',
                    style: text.bodyLarge,
                  ),
                ),
              ],
            ),
            if (!pending) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => showAddVehicleSheet(context, driver),
                icon: const Icon(Icons.add),
                label: const Text('Add vehicle'),
              ),
            ],
          ],
        ),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final v in approved)
          ChoiceChip(
            avatar: Icon(vehicleIcon(v.type), size: 18),
            label: Text(v.label),
            selected: type == v.type,
            onSelected: (_) => onChanged(v.type),
          ),
      ],
    );
  }
}
