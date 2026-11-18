import 'package:flutter/material.dart';

import '../screens/location_picker_screen.dart';
import '../services/place_service.dart';
import '../theme.dart';

/// A form field that shows a chosen place; tapping it opens the map picker.
class PlaceField extends StatelessWidget {
  final String label;
  final bool isPickup;
  final Place? value;
  final ValueChanged<Place> onChanged;

  /// Optional clear button (e.g. "Anywhere" in search).
  final VoidCallback? onClear;
  final String emptyText;

  const PlaceField({
    super.key,
    required this.label,
    required this.isPickup,
    required this.value,
    required this.onChanged,
    this.onClear,
    this.emptyText = 'Choose on map',
  });

  Future<void> _open(BuildContext context) async {
    final picked = await pickLocation(
      context,
      title: label,
      isPickup: isPickup,
      initial: value,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _open(context),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(
            isPickup ? Icons.trip_origin : Icons.location_on,
            color: isPickup ? AppColors.pine : AppColors.signal,
          ),
          suffixIcon: value != null && onClear != null
              ? IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close),
                  onPressed: onClear,
                )
              : const Icon(Icons.map_outlined, color: AppColors.slate),
        ),
        child: Text(
          value?.name ?? emptyText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: value == null
              ? text.bodyLarge?.copyWith(color: AppColors.slate)
              : text.titleMedium,
        ),
      ),
    );
  }
}
