import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../services/admin_service.dart';
import '../services/auth_service.dart';
import '../services/push_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/bits.dart';
import 'onboarding_screens.dart';

// ======================================================================
// ID verification (admin panel approve / reject karega)
// ======================================================================

class VerificationScreen extends StatefulWidget {
  final AppUser user;

  const VerificationScreen({super.key, required this.user});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final Map<String, String> _images = {};
  final _cnic = TextEditingController();
  bool _busy = false;

  List<(String, String, bool)> get _slots => [
    ('cnicFront', 'CNIC front', true),
    ('cnicBack', 'CNIC back', true),
    if (widget.user.isDriver) ('licence', 'Driving licence', true),
    ('studentCard', 'Student / staff card (optional)', false),
  ];

  @override
  void dispose() {
    _cnic.dispose();
    super.dispose();
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _pick(String key) async {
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
        _msg('That photo is too large. Try again a little further away.');
        return;
      }
      setState(() => _images[key] = base64Encode(bytes));
    } catch (_) {
      _msg('Could not open the camera or gallery.');
    }
  }

  Future<void> _submit() async {
    final missing = _slots.where((s) => s.$3 && !_images.containsKey(s.$1));
    if (missing.isNotEmpty) {
      _msg('Add a photo of your ${missing.first.$2}.');
      return;
    }
    final cnic = _cnic.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (cnic.length != 13) {
      _msg('Enter your 13-digit CNIC number.');
      return;
    }
    setState(() => _busy = true);
    try {
      await VerificationService.submit(widget.user, _images, cnicNumber: cnic);
      _msg('Sent. The UniPool team will review it soon.');
    } catch (e) {
      _msg(AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Verify your identity')),
      body: StreamBuilder<Verification>(
        stream: VerificationService.watch(widget.user.uid),
        builder: (context, snap) {
          final v = snap.data ?? const Verification();
          if (widget.user.idVerified || v.isApproved) {
            return _StatusView(
              icon: Icons.verified_user,
              color: AppColors.pine,
              title: 'Identity verified',
              body: 'Riders and drivers see a "ID verified" badge on your profile.',
            );
          }
          if (v.isPending) {
            return _StatusView(
              icon: Icons.hourglass_top,
              color: const Color(0xFFB86E00),
              title: 'Under review',
              body: 'The UniPool team is checking your documents. You will see the badge once it is approved.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              if (v.isRejected)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.dangerSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Not approved${v.note.isEmpty ? '' : ': ${v.note}'}. Please send clearer photos.',
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
              Text(
                widget.user.isDriver
                    ? 'Drivers with a verified ID and licence get more bookings. Only the UniPool team sees these photos.'
                    : 'A verified ID makes drivers trust you. Only the UniPool team sees these photos.',
                style: text.bodyLarge?.copyWith(color: AppColors.slate),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _cnic,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'CNIC number',
                  hintText: '37405-1234567-1',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 14),
              for (final (key, label, needed) in _slots)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _PhotoSlot(
                    label: label,
                    done: _images.containsKey(key),
                    needed: needed,
                    onTap: () => _pick(key),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: const Text('Send for review'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PhotoSlot extends StatelessWidget {
  final String label;
  final bool done;
  final bool needed;
  final VoidCallback onTap;

  const _PhotoSlot({
    required this.label,
    required this.done,
    required this.needed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: done ? AppColors.mint : AppColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: done ? AppColors.pine : AppColors.line),
          ),
          child: Row(
            children: [
              Icon(
                done ? Icons.check_circle : Icons.add_a_photo_outlined,
                color: AppColors.pine,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(
                done ? 'Added' : (needed ? 'Required' : 'Optional'),
                style: GoogleFonts.barlow(color: AppColors.slate),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusView extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String body;

  const _StatusView({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: color),
            const SizedBox(height: 16),
            Text(
              title,
              style: text.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(body, style: text.bodyLarge, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

// ======================================================================
// Suspended account
// ======================================================================

class SuspendedScreen extends StatelessWidget {
  final AppUser user;

  const SuspendedScreen({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.block, size: 64, color: AppColors.danger),
              const SizedBox(height: 18),
              Text(
                'Account suspended',
                style: text.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                user.statusNote.isEmpty
                    ? 'The UniPool team has paused this account. Contact support if you think this is a mistake.'
                    : 'The UniPool team has paused this account: ${user.statusNote}',
                style: text.bodyLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              OutlinedButton(
                onPressed: () => signOutToLogin(context),
                child: const Text('Log out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================================================================
// Report a user
// ======================================================================

Future<void> showReportSheet(
  BuildContext context, {
  required AppUser me,
  required String againstUid,
  required String againstName,
  String bookingId = '',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ReportSheet(
      me: me,
      againstUid: againstUid,
      againstName: againstName,
      bookingId: bookingId,
    ),
  );
}

class _ReportSheet extends StatefulWidget {
  final AppUser me;
  final String againstUid;
  final String againstName;
  final String bookingId;

  const _ReportSheet({
    required this.me,
    required this.againstUid,
    required this.againstName,
    required this.bookingId,
  });

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  String _reason = ReportService.reasons.first;
  final _details = TextEditingController();
  bool _block = true;
  bool _busy = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ReportService.report(
        from: widget.me,
        againstUid: widget.againstUid,
        againstName: widget.againstName,
        reason: _reason,
        details: _details.text,
        bookingId: widget.bookingId,
      );
      if (_block) await BlockService.block(widget.me.uid, widget.againstUid);
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _block
                ? 'Reported and blocked. You will not see their rides.'
                : 'Reported. The UniPool team will look into it.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthService.friendlyError(e))),
      );
      if (mounted) setState(() => _busy = false);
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
            Text(
              'Report ${widget.againstName.split(' ').first}',
              style: text.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Reports go to the UniPool team. ${widget.againstName.split(' ').first} is not told who reported.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in ReportService.reasons)
                  ChoiceChip(
                    label: Text(r),
                    selected: _reason == r,
                    onSelected: (_) => setState(() => _reason = r),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _details,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                hintText: 'What happened? (optional)',
              ),
            ),
            SwitchListTile(
              value: _block,
              onChanged: (v) => setState(() => _block = v),
              contentPadding: EdgeInsets.zero,
              title: const Text('Also block them'),
              subtitle: const Text('Their rides will not show up for you'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _send,
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              child: const Text('Send report'),
            ),
          ],
        ),
      ),
    );
  }
}

// ======================================================================
// Privacy policy (Play Store ki shart)
// ======================================================================

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const sections = [
    (
      'What we collect',
      'Your name, email, mobile number, gender (optional), university (optional), profile photo (optional), vehicle (drivers), the rides you post or book, chat messages, ratings and reviews. If you ask for ID verification we also keep photos of your CNIC, licence or student card.',
    ),
    (
      'Location',
      'We use your location only when you pick a place on the map or open Live location. Live location is shared with the other person on that booking while the screen is open, and removed when you close it.',
    ),
    (
      'Who can see what',
      'Your name, photo and rating are visible to other users. Your mobile number and payment account are shown only to people you share a ride with. ID documents are seen only by the UniPool team.',
    ),
    (
      'Payments',
      'UniPool does not process or hold money. Riders pay drivers directly in cash or through their own wallet. We only store what each person marks (paid, refunded) to make receipts.',
    ),
    (
      'Notifications',
      'We send notifications about bookings, rides, chat messages and payments using Firebase Cloud Messaging.',
    ),
    (
      'Storage and security',
      'Data is stored in Google Firebase (Cloud Firestore). Access is protected by security rules so people can only read what they are allowed to.',
    ),
    (
      'Your choices',
      'You can edit your profile, remove your number or photo, and delete your account from Profile > Delete account. Deleting removes your personal data; past rides show you as "Deleted user" to the other person.',
    ),
    (
      'Contact',
      'For questions or reports, use the Report button in the app or contact the UniPool team through your university.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy policy')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Text('Last updated: 20 November 2026', style: text.bodyMedium),
          const SizedBox(height: 12),
          for (final (title, body) in sections) ...[
            Text(title, style: text.titleLarge),
            const SizedBox(height: 6),
            Text(body, style: text.bodyLarge),
            const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}

// ======================================================================
// Delete account
// ======================================================================

Future<void> confirmDeleteAccount(BuildContext context, AppUser user) async {
  final sure = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete your account?'),
      content: const Text(
        'Your profile, number, payment account and ID photos are removed and your upcoming rides are cancelled. This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep account'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (sure != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);

  // Pehle pehchaan (password ya Google)
  try {
    if (AuthService.usesPassword) {
      final ctrl = TextEditingController();
      final pw = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Enter your password'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            obscureText: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.lock_outline),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('Delete account'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (pw == null || pw.isEmpty) return;
      await AuthService.confirmIdentity(password: pw);
    } else {
      await AuthService.confirmIdentity();
    }
    await AccountService.deleteAccount(user);
    if (!context.mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('Your account was deleted.')),
    );
    await signOutToLogin(context);
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(AuthService.friendlyError(e))),
    );
  }
}

// ======================================================================
// Rider <-> Driver mode switch (Home header ka button + Profile)
// ======================================================================

/// Ek hi account se dono kaam. Driver mode pehli dafa: gaari ka naam.
Future<void> switchModeFlow(BuildContext context, AppUser user) async {
  final toDriver = !user.isDriver;
  final messenger = ScaffoldMessenger.of(context);
  var vehicle = '';
  var vehicleType = 'bike';

  if (toDriver && !user.hasVehicle) {
    final ctrl = TextEditingController();
    final v = await showDialog<(String, String)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Start driving'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('What will you drive? Riders see it on your rides.'),
              const SizedBox(height: 12),
              VehicleTypePicker(
                value: vehicleType,
                onChanged: (t) => setDialog(() => vehicleType = t),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: vehicleType == 'bike' ? 'Bike' : 'Car',
                  hintText: vehicleType == 'bike'
                      ? 'Honda CG 125, Yamaha YBR'
                      : 'Suzuki Cultus, Toyota Corolla',
                  prefixIcon: Icon(vehicleIcon(vehicleType)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, (ctrl.text.trim(), vehicleType)),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (v == null) return;
    if (v.$1.length < 2) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Add your bike or car to drive, for example Honda CG 125.',
          ),
        ),
      );
      return;
    }
    vehicle = v.$1;
    vehicleType = v.$2;
  }
  if (!context.mounted) return;

  // Chhota sa "badal raha hai" pardah
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                toDriver ? Icons.two_wheeler : Icons.hail,
                size: 40,
                color: AppColors.pine,
              ),
              const SizedBox(height: 12),
              Text(
                toDriver ? 'Switching to Driver…' : 'Switching to Rider…',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              const SizedBox(width: 120, child: LinearProgressIndicator()),
            ],
          ),
        ),
      ),
    ),
  );
  try {
    final next = await AuthService.switchMode(
      user,
      toDriver: toDriver,
      vehicle: vehicle,
    );
    // Naye mode ki notifications (riders "new-rides" topic par)
    await PushService.start(next);
    if (!context.mounted) return;
    goHome(context, next);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          toDriver
              ? 'Driver mode. Offer a ride from Home.'
              : 'Rider mode. Find and book a seat.',
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    messenger.showSnackBar(
      SnackBar(content: Text(AuthService.friendlyError(e))),
    );
  }
}
