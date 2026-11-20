import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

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
  StreamSubscription? _vehSub;

  @override
  void initState() {
    super.initState();
    // Ride post karte waqt nayi bike / car save hui ho to yahan bhi dikhe
    _vehSub = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.user.uid)
        .snapshots()
        .listen((d) {
          final u = AppUser.fromMap(d.id, d.data() ?? {});
          if (!mounted) return;
          if (u.myBike != _bike || u.myCar != _car) {
            setState(() {
              _bike = u.myBike;
              _car = u.myCar;
            });
          }
        }, onError: (_) {});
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

  // ------------------------------------------------------------------
  // Profile = menu (asal apps jaisa). Har hissa apni alag screen mein;
  // zyada nazuk cheezen (ID, block, delete) Settings ke andar.
  // ------------------------------------------------------------------

  /// Sub-screens isi state se bante hain; yahan kuch badle to woh bhi
  /// dobara banein
  final _rev = ValueNotifier(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _rev.value++;
  }

  @override
  void dispose() {
    _rev.dispose();
    super.dispose();
  }

  late String _bike = widget.user.myBike;
  late String _car = widget.user.myCar;

  void _openPage(String title, List<Widget> Function() body) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: ValueListenableBuilder<int>(
            valueListenable: _rev,
            builder: (_, _, _) => ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: body(),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editVehicle(String type) async {
    final ctrl = TextEditingController(text: type == 'bike' ? _bike : _car);
    final v = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(type == 'bike' ? 'Your bike' : 'Your car'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: type == 'bike'
                ? 'Honda CG 125, Yamaha YBR'
                : 'Suzuki Cultus, Toyota Corolla',
            prefixIcon: Icon(vehicleIcon(type)),
          ),
        ),
        actions: [
          if ((type == 'bike' ? _bike : _car).isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(context, ''),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('Remove'),
            ),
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
    if (v == null) return;
    final bike = type == 'bike' ? v : _bike;
    final car = type == 'car' ? v : _car;
    if (widget.user.isDriver && bike.isEmpty && car.isEmpty) {
      _showMessage('Drivers need at least one bike or car.');
      return;
    }
    try {
      await AuthService.updateVehicles(widget.user, bike: bike, car: car);
      setState(() {
        _bike = bike;
        _car = car;
      });
      _showMessage(v.isEmpty ? 'Removed.' : 'Saved.');
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    }
  }

  // ---------- Sub-screens ----------

  void _openPersonal() => _openPage('Personal info', () {
    final user = widget.user;
    return [
      _Card(
        children: [
          _InfoRow(icon: Icons.mail_outline, label: 'Email', value: user.email),
          _InfoRow(
            icon: Icons.phone_outlined,
            label: 'Mobile number',
            value: _phone == null
                ? 'Loading…'
                : _phone!.isEmpty
                ? 'Add your number'
                : ContactService.pretty(_phone!),
            onTap: _phone == null ? null : _editPhone,
          ),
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
          _InfoRow(
            icon: Icons.school_outlined,
            label: 'University (optional)',
            value: _university.isEmpty ? 'Not set' : _university,
            onTap: _changeUniversity,
          ),
        ],
      ),
      const SizedBox(height: 16),
      _VerificationCard(
        verified: user.isVerified,
        universityEmail: isUniversityEmail(user.email),
        working: _working,
        onResend: _resend,
        onCheck: _checkVerified,
      ),
    ];
  });

  void _openVehicles() => _openPage('Vehicles', () {
    final text = Theme.of(context).textTheme;
    return [
      Text(
        'Add the bike and / or car you drive. When you offer a ride you pick which one.',
        style: text.bodyLarge?.copyWith(color: AppColors.slate),
      ),
      const SizedBox(height: 14),
      _Card(
        children: [
          _InfoRow(
            icon: Icons.two_wheeler,
            label: 'Bike (1 seat)',
            value: _bike.isEmpty ? 'Add a bike' : _bike,
            onTap: () => _editVehicle('bike'),
          ),
          _InfoRow(
            icon: Icons.directions_car,
            label: 'Car (up to 6 seats)',
            value: _car.isEmpty ? 'Add a car' : _car,
            onTap: () => _editVehicle('car'),
          ),
        ],
      ),
    ];
  });

  void _openPayments() => _openPage('Payments', () {
    final text = Theme.of(context).textTheme;
    return [
      Text(
        'Riders pay you directly. Add a wallet so they can send the fare; otherwise they pay in cash.',
        style: text.bodyLarge?.copyWith(color: AppColors.slate),
      ),
      const SizedBox(height: 14),
      _Card(
        children: [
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
      ),
    ];
  });

  void _openSettings() => _openPage('Settings', () {
    final user = widget.user;
    final text = Theme.of(context).textTheme;
    return [
      Text('Appearance', style: text.titleMedium),
      const SizedBox(height: 10),
      ValueListenableBuilder<ThemeMode>(
        valueListenable: ThemeController.mode,
        builder: (context, mode, _) => SegmentedButton<ThemeMode>(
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
      const SizedBox(height: 24),
      Text('Privacy & safety', style: text.titleMedium),
      const SizedBox(height: 10),
      _Card(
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
          _InfoRow(
            icon: Icons.block,
            label: 'Blocked people',
            value: BlockService.blocked.isEmpty
                ? 'Nobody blocked'
                : '${BlockService.blocked.length} blocked',
            onTap: _manageBlocked,
          ),
          _InfoRow(
            icon: Icons.privacy_tip_outlined,
            label: 'Privacy policy',
            value: 'How UniPool uses your data',
            onTap: () => _push(const PrivacyPolicyScreen()),
          ),
        ],
      ),
      if (kDebugMode) ...[
        const SizedBox(height: 16),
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
      const SizedBox(height: 28),
      TextButton(
        onPressed: () => confirmDeleteAccount(context, user),
        style: TextButton.styleFrom(foregroundColor: AppColors.danger),
        child: const Text('Delete account'),
      ),
    ];
  });

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final text = Theme.of(context).textTheme;

    final personalHint = [
      if ((_phone ?? '').isNotEmpty) ContactService.pretty(_phone!),
      if (_university.isNotEmpty) _university,
    ].join(' · ');
    final vehicleHint = [
      if (_bike.isNotEmpty) _bike,
      if (_car.isNotEmpty) _car,
    ].join(' · ');

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        children: [
          // Photo, naam, rating
          Row(
            children: [
              GestureDetector(
                onTap: _photoBusy ? null : _changePhoto,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    UserAvatar(
                      uid: user.uid,
                      name: user.name,
                      radius: 38,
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
                      right: -4,
                      bottom: -4,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: AppColors.signal,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.paper, width: 3),
                        ),
                        child: const Icon(
                          Icons.photo_camera,
                          size: 15,
                          color: Color(0xFF1C2421),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.name,
                            style: text.headlineMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (user.isVerified) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.verified, color: AppColors.pine, size: 22),
                        ],
                        const SizedBox(width: 4),
                        IdBadge(uid: user.uid),
                      ],
                    ),
                    Text(
                      user.email,
                      style: text.bodyMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () =>
                          _push(ReviewsScreen(uid: user.uid, name: user.name)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RatingBadge(uid: user.uid, size: 14),
                            const SizedBox(width: 6),
                            Text(
                              'Reviews',
                              style: GoogleFonts.barlow(
                                fontWeight: FontWeight.w600,
                                color: AppColors.pine,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),
          _Card(
            children: [
              _MenuRow(
                icon: Icons.person_outline,
                title: 'Personal info',
                subtitle: personalHint.isEmpty
                    ? 'Number, gender, university'
                    : personalHint,
                onTap: _openPersonal,
              ),
              _MenuRow(
                icon: Icons.commute,
                title: 'Vehicles',
                subtitle: vehicleHint.isEmpty
                    ? 'Add your bike or car'
                    : vehicleHint,
                onTap: _openVehicles,
              ),
              if (user.isDriver)
                _MenuRow(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Payments',
                  subtitle:
                      _payout == null || (_payout!['number'] ?? '').isEmpty
                      ? 'Cash only'
                      : '${PayMethod.label(_payout!['method'] ?? '')} ${_payout!['number']}',
                  onTap: _openPayments,
                ),
            ],
          ),
          const SizedBox(height: 14),
          _Card(
            children: [
              _MenuRow(
                icon: Icons.settings_outlined,
                title: 'Settings',
                subtitle: 'Appearance, privacy & safety',
                onTap: _openSettings,
              ),
              _MenuRow(
                icon: Icons.help_outline,
                title: 'Help',
                subtitle: 'How UniPool works',
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('How UniPool works'),
                    content: const Text(
                      'Riders find a ride on Home or Search and book a seat. Drivers switch to Driver at the top of Home and offer a ride. After booking you can chat, share live location, pay and rate each other. To report someone, open the trip and tap Report.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('OK'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          OutlinedButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout),
            label: const Text('Log out'),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
          ),
        ],
      ),
    );
  }
}

/// Gol kono wala dabba, beech mein lakeerein
class _Card extends StatelessWidget {
  final List<Widget> children;

  const _Card({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 56),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Profile menu ki ek line: icon, naam, chhota sa hint, teer
class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.mint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: AppColors.pine, size: 22),
      ),
      title: Text(title, style: text.titleMedium),
      subtitle: Text(
        subtitle,
        style: text.bodyMedium,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Icon(Icons.chevron_right, color: AppColors.slate),
      onTap: onTap,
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
