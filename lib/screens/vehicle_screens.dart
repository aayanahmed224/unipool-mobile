import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/auth_service.dart';
import '../services/vehicle_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/bits.dart';

/// Profile > Vehicles: bike aur car, har ek ki tasdeeq ki haalat.
class VehiclesScreen extends StatelessWidget {
  final AppUser user;

  const VehiclesScreen({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Vehicles')),
      body: StreamBuilder<Map<String, Vehicle>>(
        stream: VehicleService.watchMine(user.uid),
        builder: (context, snap) {
          final mine = snap.data ?? const <String, Vehicle>{};
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Text(
                'To offer rides, add your bike or car with its number plate and a photo of its registration card. The UniPool team checks it before you can use it.',
                style: text.bodyLarge?.copyWith(color: AppColors.slate),
              ),
              const SizedBox(height: 16),
              if (!snap.hasData)
                const Center(child: CircularProgressIndicator())
              else
                for (final type in const ['bike', 'car']) ...[
                  _VehicleTile(user: user, type: type, vehicle: mine[type]),
                  const SizedBox(height: 12),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _VehicleTile extends StatelessWidget {
  final AppUser user;
  final String type;
  final Vehicle? vehicle;

  const _VehicleTile({required this.user, required this.type, this.vehicle});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final v = vehicle;
    final (pill, color) = v == null
        ? ('Not added', AppColors.slate)
        : v.isApproved
        ? ('Verified', AppColors.pine)
        : v.isPending
        ? ('Under review', const Color(0xFFB86E00))
        : ('Not approved', AppColors.danger);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(vehicleIcon(type), color: AppColors.pine, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type == 'bike' ? 'Bike (1 seat)' : 'Car (up to 6 seats)',
                      style: text.bodyMedium,
                    ),
                    Text(
                      v?.label ?? 'No ${type == 'bike' ? 'bike' : 'car'} added',
                      style: text.titleMedium,
                    ),
                  ],
                ),
              ),
              StatusPill(label: pill, color: color),
            ],
          ),
          if (v != null && v.isRejected && v.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Reason: ${v.note}',
              style: text.bodyMedium?.copyWith(color: AppColors.danger),
            ),
          ],
          if (v != null && v.isPending) ...[
            const SizedBox(height: 8),
            Text(
              'The UniPool team is checking the registration card.',
              style: text.bodyMedium,
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => showAddVehicleSheet(context, user, type: type),
            icon: Icon(v == null ? Icons.add : Icons.edit_outlined),
            label: Text(
              v == null
                  ? 'Add ${type == 'bike' ? 'bike' : 'car'}'
                  : v.isRejected
                  ? 'Send again'
                  : 'Change',
            ),
          ),
        ],
      ),
    );
  }
}

/// Gaari add / badalne ka form: model, number plate, registration card ki
/// photo. Teeno lazmi.
Future<bool?> showAddVehicleSheet(
  BuildContext context,
  AppUser user, {
  String type = 'bike',
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _AddVehicleForm(user: user, type: type),
  );
}

class _AddVehicleForm extends StatefulWidget {
  final AppUser user;
  final String type;

  const _AddVehicleForm({required this.user, required this.type});

  @override
  State<_AddVehicleForm> createState() => _AddVehicleFormState();
}

class _AddVehicleFormState extends State<_AddVehicleForm> {
  late String _type = widget.type;
  final _model = TextEditingController();
  final _plate = TextEditingController();
  String? _photo; // base64 JPEG
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _model.dispose();
    _plate.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 55,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 220000) {
        setState(
          () => _error =
              'That photo is too large. Try again a little further away.',
        );
        return;
      }
      setState(() {
        _photo = base64Encode(bytes);
        _error = null;
      });
    } catch (_) {
      setState(() => _error = 'Could not open the camera or gallery.');
    }
  }

  Future<void> _submit() async {
    final model = _model.text.trim();
    final plate = VehicleService.normalizePlate(_plate.text);
    String? err;
    if (model.length < 3) {
      err = _type == 'bike'
          ? 'Write the bike model, for example Honda CG 125.'
          : 'Write the car model, for example Suzuki Cultus.';
    } else if (plate == null) {
      err = 'Enter the number plate, for example LEA-1234.';
    } else if (_photo == null) {
      err = 'Add a photo of the registration card.';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await VehicleService.submit(
        uid: widget.user.uid,
        ownerName: widget.user.name,
        type: _type,
        model: model,
        plate: plate!,
        cardPhoto: _photo!,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Sent for review. You can offer rides once it is verified.',
          ),
        ),
      );
    } catch (e) {
      setState(() {
        _busy = false;
        _error = AuthService.friendlyError(e);
      });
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
            Text('Add a vehicle', style: text.headlineMedium),
            const SizedBox(height: 4),
            Text(
              'Only the UniPool team sees the registration card. Riders see the model and number plate.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 16),
            VehicleTypePicker(
              value: _type,
              onChanged: (t) => setState(() => _type = t),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _model,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: _type == 'bike' ? 'Bike model' : 'Car model',
                hintText: _type == 'bike' ? 'Honda CG 125' : 'Suzuki Cultus',
                prefixIcon: Icon(vehicleIcon(_type)),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _plate,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Number plate',
                hintText: 'LEA-1234',
                prefixIcon: Icon(Icons.pin_outlined),
              ),
            ),
            const SizedBox(height: 14),
            Material(
              color: _photo != null ? AppColors.mint : AppColors.card,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _busy ? null : _pickPhoto,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _photo != null ? AppColors.pine : AppColors.line,
                    ),
                  ),
                  child: Row(
                    children: [
                      if (_photo != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            base64Decode(_photo!),
                            width: 64,
                            height: 44,
                            fit: BoxFit.cover,
                          ),
                        )
                      else
                        Icon(Icons.add_a_photo_outlined, color: AppColors.pine),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _photo != null
                              ? 'Registration card added. Tap to change.'
                              : 'Photo of the registration card (required)',
                          style: text.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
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
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: const Text('Send for review'),
            ),
          ],
        ),
      ),
    );
  }
}
