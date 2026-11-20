import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../services/auth_service.dart';
import '../services/background_check.dart';
import '../services/contact_service.dart';
import '../services/push_service.dart';
import '../theme.dart';
import '../data/universities.dart';
import '../user_data.dart';
import '../widgets/user_avatar.dart';
import '../widgets/bits.dart';
import 'main_shell.dart';
import '../services/admin_service.dart';
import 'account_screens.dart';
import 'onboarding_screens.dart';
import 'trip_screens.dart';

class ProfileTab extends StatefulWidget {
  final AppUser user;

  const ProfileTab({super.key, required this.user});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  bool _working = false;
  bool _photoBusy = false;
  late String _photo = widget.user.photo;
  late String _university = widget.user.university;
  String? _phone; // null = abhi load ho raha hai
  late String _gender = widget.user.gender;
  Map<String, String>? _payout;

  @override
  void initState() {
    super.initState();
    if (widget.user.isDriver) {
      ContactService.myPayout(widget.user.uid)
          .then((p) {
            if (mounted) setState(() => _payout = p);
          })
          .catchError((_) {});
    }
    ContactService.myPhone(widget.user.uid)
        .then((p) {
          if (mounted) setState(() => _phone = p);
        })
        .catchError((_) {
          if (mounted) setState(() => _phone = '');
        });
  }

  Future<void> _editPhone() async {
    final ctrl = TextEditingController(
      text: (_phone ?? '').isEmpty ? '' : ContactService.pretty(_phone!),
    );
    final entered = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mobile number'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Only people you share a ride with can see it, so you can call each other.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                hintText: '0300 1234567',
                prefixIcon: Icon(Icons.phone_outlined),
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
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (entered == null) return;
    final phone = ContactService.normalize(entered);
    if (phone == null) {
      _showMessage('Enter a mobile number like 0300 1234567.');
      return;
    }
    final old = _phone ?? '';
    if (phone == old) return;
    // Number badalna = 2-step: pehle password (ya Google) se pehchaan
    if (old.isNotEmpty && !await _confirmIdentity()) return;
    try {
      await ContactService.setMyPhone(widget.user.uid, phone, oldPhone: old);
      if (!mounted) return;
      setState(() => _phone = phone);
      _showMessage('Mobile number saved.');
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    }
  }

  /// Password dobara (Google user: Google se) — zaroori tabdeeli se pehle
  Future<bool> _confirmIdentity() async {
    if (!AuthService.usesPassword) {
      try {
        await AuthService.confirmIdentity();
        return true;
      } catch (e) {
        _showMessage(AuthService.friendlyError(e));
        return false;
      }
    }
    final ctrl = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm it is you'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'For your safety, enter your password to change your mobile number.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              autofocus: true,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                prefixIcon: Icon(Icons.lock_outline),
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
            onPressed: () => Navigator.pop(context, ctrl.text),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (pw == null || pw.isEmpty) return false;
    try {
      await AuthService.confirmIdentity(password: pw);
      return true;
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
      return false;
    }
  }

  Future<void> _editPayout() async {
    final current = await ContactService.myPayout(widget.user.uid)
        .catchError((_) => <String, String>{});
    if (!mounted) return;
    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _PayoutSheet(current: current),
    );
    if (result == null) return;
    try {
      await ContactService.saveMyPayout(widget.user.uid, result);
      if (!mounted) return;
      setState(() => _payout = result);
      _showMessage(
        result.isEmpty
            ? 'Payment account removed. Riders pay in cash.'
            : 'Saved. Riders see it on rides you post from now on.',
      );
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    }
  }

  Future<void> _changeGender() async {
    var g = _gender;
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Gender'),
          content: GenderPicker(
            value: g,
            onChanged: (v) => setState(() => g = v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, g),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (picked == null || picked == _gender) return;
    try {
      await AuthService.updateGender(widget.user.uid, picked);
      if (mounted) setState(() => _gender = picked);
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    }
  }

  Future<void> _changeUniversity() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _UniversityPicker(current: _university),
    );
    if (picked == null || picked == _university) return;
    try {
      await AuthService.updateUniversity(widget.user.uid, picked);
      if (!mounted) return;
      setState(() => _university = picked);
      _showMessage(
        picked.isEmpty ? 'University removed.' : 'University set to $picked.',
      );
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    }
  }

  Future<void> _changePhoto() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(context, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(context, 'camera'),
              ),
              if (_photo.isNotEmpty)
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                  ),
                  title: const Text(
                    'Remove photo',
                    style: TextStyle(color: AppColors.danger),
                  ),
                  onTap: () => Navigator.pop(context, 'remove'),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null) return;

    String newPhoto = '';
    if (choice != 'remove') {
      final XFile? file;
      try {
        // Chhoti tasveer: 320px tak, JPEG quality 70 (~20-40 KB)
        file = await ImagePicker().pickImage(
          source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 320,
          maxHeight: 320,
          imageQuality: 70,
        );
      } catch (_) {
        _showMessage('Could not open the camera or gallery.');
        return;
      }
      if (file == null) return; // user ne cancel kiya
      final bytes = await file.readAsBytes();
      if (bytes.length > 100000) {
        _showMessage('That photo is too large. Try a different one.');
        return;
      }
      newPhoto = base64Encode(bytes);
    }

    setState(() => _photoBusy = true);
    try {
      await AuthService.updatePhoto(widget.user.uid, newPhoto);
      UserAvatar.evict(widget.user.uid);
      if (!mounted) return;
      setState(() => _photo = newPhoto);
      _showMessage(newPhoto.isEmpty ? 'Photo removed.' : 'Photo updated.');
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _resend() async {
    setState(() => _working = true);
    try {
      await AuthService.resendVerificationEmail();
      _showMessage('Verification email sent to ${widget.user.email}.');
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _checkVerified() async {
    setState(() => _working = true);
    try {
      final fresh = await AuthService.loadCurrentProfile();
      if (!mounted || fresh == null) return;
      if (fresh.isVerified) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => MainShell(user: fresh)),
        );
        _showMessage('Your university email is verified.');
      } else {
        _showMessage(
          'Not verified yet. Open the link in the email, then try again.',
        );
      }
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// Ek account se dono kaam: driver ko kabhi ride leni ho to rider mode
  Future<void> _switchMode() async {
    final user = widget.user;
    final toDriver = !user.isDriver;
    var vehicle = user.vehicle;
    if (toDriver && vehicle.isEmpty) {
      final ctrl = TextEditingController();
      final v = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Your vehicle'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              hintText: 'Honda CG 125, Suzuki Cultus',
              prefixIcon: Icon(Icons.directions_car_outlined),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, ctrl.text.trim()),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (v == null) return;
      if (v.length < 2) {
        _showMessage('Add your vehicle to drive, for example Honda CG 125.');
        return;
      }
      vehicle = v;
    }
    setState(() => _working = true);
    try {
      final next = await AuthService.switchMode(
        user,
        toDriver: toDriver,
        vehicle: vehicle,
      );
      // Naye mode ki notifications (riders "new-rides" topic par)
      await PushService.start(next);
      if (!mounted) return;
      goHome(context, next);
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
      if (mounted) setState(() => _working = false);
    }
  }

  void _push(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> _manageBlocked() async {
    final ids = BlockService.blocked.toList();
    if (ids.isEmpty) {
      _showMessage(
        'You have not blocked anyone. Use Report on a trip to block.',
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: StatefulBuilder(
          builder: (context, setSheet) => ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              for (final id in ids)
                ListTile(
                  leading: UserAvatar(uid: id, name: '?', radius: 18),
                  title: FutureBuilder<String>(
                    future: UserAvatar.nameOf(id),
                    builder: (_, s) => Text(s.data ?? 'User'),
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      await BlockService.unblock(widget.user.uid, id);
                      setSheet(() => ids.remove(id));
                      if (mounted) setState(() {});
                    },
                    child: const Text('Unblock'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await PushService.stop(widget.user.uid);
    if (!mounted) return;
    await signOutToLogin(context);
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final text = Theme.of(context).textTheme;
    final uniEmail = isUniversityEmail(user.email);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
        children: [
          Center(
            child: GestureDetector(
              onTap: _photoBusy ? null : _changePhoto,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  UserAvatar(
                    uid: user.uid,
                    name: user.name,
                    radius: 48,
                    photo: _photo,
                  ),
                  if (_photoBusy)
                    const Positioned.fill(
                      child: CircularProgressIndicator(
                        color: AppColors.signal,
                        strokeWidth: 3,
                      ),
                    ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppColors.signal,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.paper, width: 3),
                      ),
                      child: Icon(
                        Icons.photo_camera,
                        size: 18,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: TextButton(
              onPressed: _photoBusy ? null : _changePhoto,
              child: Text(
                _photo.isEmpty ? 'Add photo' : 'Change photo',
                style: GoogleFonts.barlow(
                  fontWeight: FontWeight.w600,
                  color: AppColors.pine,
                ),
              ),
            ),
          ),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(user.name, style: text.headlineMedium),
                if (user.isVerified) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.verified, color: AppColors.pine),
                ],
              ],
            ),
          ),
          Center(
            child: Text(
              user.email,
              style: text.bodyLarge?.copyWith(color: AppColors.slate),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ReviewsScreen(uid: user.uid, name: user.name),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RatingBadge(uid: user.uid, size: 15),
                    const SizedBox(width: 6),
                    Text(
                      'See reviews',
                      style: GoogleFonts.barlow(
                        fontWeight: FontWeight.w600,
                        color: AppColors.pine,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _VerificationCard(
            verified: user.isVerified,
            universityEmail: uniEmail,
            working: _working,
            onResend: _resend,
            onCheck: _checkVerified,
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              children: [
                _InfoRow(
                  icon: user.isDriver ? Icons.two_wheeler : Icons.hail_outlined,
                  label: 'Mode (tap to switch)',
                  value: user.isDriver
                      ? 'Driver. Switch to rider to book a seat'
                      : 'Rider. Switch to driver to offer rides',
                  onTap: _working ? null : _switchMode,
                ),
                const Divider(height: 1, indent: 56),
                _InfoRow(
                  icon: Icons.phone_outlined,
                  label: 'Mobile number',
                  value: _phone == null
                      ? 'Loading…'
                      : _phone!.isEmpty
                      ? 'Add so riders can call you'
                      : ContactService.pretty(_phone!),
                  onTap: _phone == null ? null : _editPhone,
                ),
                const Divider(height: 1, indent: 56),
                _InfoRow(
                  icon: Icons.school_outlined,
                  label: 'University (optional)',
                  value: _university.isEmpty ? 'Not set' : _university,
                  onTap: _changeUniversity,
                ),
                const Divider(height: 1, indent: 56),
                _InfoRow(
                  icon: Icons.wc,
                  label: 'Gender',
                  value: switch (_gender) {
                    'female' => 'Female',
                    'male' => 'Male',
                    _ => 'Not set',
                  },
                  onTap: _changeGender,
                ),
                if (user.isDriver) ...[
                  const Divider(height: 1, indent: 56),
                  _InfoRow(
                    icon: Icons.directions_car_outlined,
                    label: 'Vehicle',
                    value: user.vehicle.isEmpty ? 'Not added' : user.vehicle,
                  ),
                  const Divider(height: 1, indent: 56),
                  _InfoRow(
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'Get paid by',
                    value: _payout == null
                        ? 'Loading…'
                        : (_payout!['number'] ?? '').isEmpty
                        ? 'Cash only. Add JazzCash / Easypaisa'
                        : '${PayMethod.label(_payout!['method'] ?? '')} ${_payout!['number']}',
                    onTap: _payout == null ? null : _editPayout,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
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
                    Icon(Icons.dark_mode_outlined, color: AppColors.pine),
                    const SizedBox(width: 12),
                    Text('Appearance', style: text.titleMedium),
                  ],
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: ThemeController.mode,
                  builder: (context, mode, _) => SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode_outlined),
                          label: Text('Light'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode_outlined),
                          label: Text('Dark'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.system,
                          icon: Icon(Icons.phone_android),
                          label: Text('Auto'),
                        ),
                      ],
                      selected: {mode},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) => ThemeController.set(s.first),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (kDebugMode) ...[
            const SizedBox(height: 16),
            // Sirf debug build: background notification ka test
            TextButton.icon(
              onPressed: () async {
                await BackgroundCheck.scheduleTest();
                _showMessage(
                  'Minimize the app. A test notification arrives in about 20 seconds.',
                );
              },
              icon: const Icon(Icons.bug_report_outlined),
              label: const Text('Test background notification'),
            ),
          ],
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              children: [
                StreamBuilder<Verification>(
                  stream: VerificationService.watch(user.uid),
                  builder: (context, snap) {
                    final v = snap.data ?? const Verification();
                    return _InfoRow(
                      icon: Icons.verified_user_outlined,
                      label: 'ID verification',
                      value: user.idVerified || v.isApproved
                          ? 'Verified by UniPool'
                          : v.isPending
                          ? 'Under review'
                          : v.isRejected
                          ? 'Not approved. Tap to send again'
                          : 'Get an "ID verified" badge',
                      onTap: () => _push(VerificationScreen(user: user)),
                    );
                  },
                ),
                const Divider(height: 1, indent: 56),
                _InfoRow(
                  icon: Icons.block,
                  label: 'Blocked people',
                  value: BlockService.blocked.isEmpty
                      ? 'Nobody blocked'
                      : '${BlockService.blocked.length} blocked. Tap to manage',
                  onTap: _manageBlocked,
                ),
                const Divider(height: 1, indent: 56),
                _InfoRow(
                  icon: Icons.privacy_tip_outlined,
                  label: 'Privacy policy',
                  value: 'How UniPool uses your data',
                  onTap: () => _push(const PrivacyPolicyScreen()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          OutlinedButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout),
            label: const Text('Log out'),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => confirmDeleteAccount(context, user),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
  }
}

class _VerificationCard extends StatelessWidget {
  final bool verified;
  final bool universityEmail;
  final bool working;
  final VoidCallback onResend;
  final VoidCallback onCheck;

  const _VerificationCard({
    required this.verified,
    required this.universityEmail,
    required this.working,
    required this.onResend,
    required this.onCheck,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final String title;
    final String body;
    if (verified) {
      title = 'Verified university email';
      body = 'Others see a green badge next to your name.';
    } else if (universityEmail) {
      title = 'Verify your university email';
      body = 'Open the link we sent to your university inbox to get the green badge.';
    } else {
      title = 'Standard member';
      body = 'Accounts made with a university email (.edu.pk) get a green Verified badge.';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: verified ? AppColors.mint : AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: verified ? AppColors.pine : AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                verified ? Icons.verified : Icons.verified_outlined,
                color: verified ? AppColors.pine : AppColors.slate,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: text.titleMedium)),
            ],
          ),
          const SizedBox(height: 6),
          Text(body, style: text.bodyMedium),
          if (!verified && universityEmail) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: working ? null : onResend,
                    child: const Text('Resend email'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: working ? null : onCheck,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    child: const Text('I have verified'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListTile(
      leading: Icon(icon, color: AppColors.pine),
      title: Text(label, style: text.bodyMedium),
      subtitle: Text(value, style: text.titleMedium),
      trailing: onTap == null
          ? null
          : Icon(Icons.chevron_right, color: AppColors.slate),
      onTap: onTap,
    );
  }
}

/// Searchable list of universities, plus "No university".
class _UniversityPicker extends StatefulWidget {
  final String current;

  const _UniversityPicker({required this.current});

  @override
  State<_UniversityPicker> createState() => _UniversityPickerState();
}

class _UniversityPickerState extends State<_UniversityPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final list = universities
        .where((u) => u.toLowerCase().contains(_q.toLowerCase()))
        .toList();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text('Your university', style: text.headlineMedium),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                'Optional. Riders from the same university see it on your profile.',
                style: text.bodyMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: TextField(
                autofocus: false,
                onChanged: (v) => setState(() => _q = v),
                decoration: const InputDecoration(
                  hintText: 'Search universities',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  ListTile(
                    leading: Icon(Icons.block, color: AppColors.slate),
                    title: const Text('No university'),
                    trailing: widget.current.isEmpty
                        ? Icon(Icons.check, color: AppColors.pine)
                        : null,
                    onTap: () => Navigator.pop(context, ''),
                  ),
                  for (final u in list)
                    ListTile(
                      leading: Icon(
                        Icons.school_outlined,
                        color: AppColors.pine,
                      ),
                      title: Text(u),
                      trailing: widget.current == u
                          ? Icon(Icons.check, color: AppColors.pine)
                          : null,
                      onTap: () => Navigator.pop(context, u),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Driver ka payment account (JazzCash / Easypaisa / bank). Khaali = cash.
class _PayoutSheet extends StatefulWidget {
  final Map<String, String> current;

  const _PayoutSheet({required this.current});

  @override
  State<_PayoutSheet> createState() => _PayoutSheetState();
}

class _PayoutSheetState extends State<_PayoutSheet> {
  final _form = GlobalKey<FormState>();
  late String _method = widget.current['method'] ?? PayMethod.jazzcash;
  late final _number = TextEditingController(text: widget.current['number']);
  late final _title = TextEditingController(text: widget.current['title']);

  @override
  void dispose() {
    _number.dispose();
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isBank = _method == PayMethod.bank;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Get paid', style: text.headlineMedium),
              const SizedBox(height: 4),
              Text(
                'Riders who booked your ride see this account and send the fare to it. UniPool never holds the money.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  for (final m in const [
                    PayMethod.jazzcash,
                    PayMethod.easypaisa,
                    PayMethod.bank,
                  ])
                    ChoiceChip(
                      label: Text(PayMethod.label(m)),
                      selected: _method == m,
                      onSelected: (_) => setState(() => _method = m),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _number,
                keyboardType: isBank ? TextInputType.text : TextInputType.phone,
                validator: (v) {
                  final t = (v ?? '').replaceAll(' ', '');
                  if (isBank) {
                    return t.length < 10
                        ? 'Enter the account number or IBAN'
                        : null;
                  }
                  return RegExp(r'^03\d{9}$').hasMatch(t)
                      ? null
                      : 'Enter the wallet number, like 03001234567';
                },
                decoration: InputDecoration(
                  labelText: isBank ? 'Account number / IBAN' : 'Wallet number',
                  prefixIcon: const Icon(Icons.numbers),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _title,
                textCapitalization: TextCapitalization.words,
                validator: (v) => (v ?? '').trim().length < 3
                    ? 'Enter the account title'
                    : null,
                decoration: InputDecoration(
                  labelText: isBank
                      ? 'Account title and bank'
                      : 'Account title',
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () {
                  if (!_form.currentState!.validate()) return;
                  Navigator.pop(context, {
                    'method': _method,
                    'number': _number.text.replaceAll(' ', ''),
                    'title': _title.text.trim(),
                  });
                },
                child: const Text('Save account'),
              ),
              if ((widget.current['number'] ?? '').isNotEmpty)
                TextButton(
                  onPressed: () => Navigator.pop(context, <String, String>{}),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  child: const Text('Remove, cash only'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
