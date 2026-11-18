import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../services/auth_service.dart';
import '../services/background_check.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/user_avatar.dart';
import 'auth_screen.dart';
import 'main_shell.dart';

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

  Future<void> _changePhoto() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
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
        _showMessage('You are now a verified COMSATS member.');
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

  Future<void> _logout() async {
    await AuthService.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final text = Theme.of(context).textTheme;
    final campus = isCampusEmail(user.email);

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
                      child: const Icon(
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
                  const Icon(Icons.verified, color: AppColors.pine),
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
          const SizedBox(height: 24),
          _VerificationCard(
            verified: user.isVerified,
            campusEmail: campus,
            working: _working,
            onResend: _resend,
            onCheck: _checkVerified,
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              children: [
                _InfoRow(
                  icon: user.isDriver
                      ? Icons.two_wheeler
                      : Icons.school_outlined,
                  label: 'Account type',
                  value: user.isDriver ? 'Driver' : 'Student',
                ),
                if (user.isDriver) ...[
                  const Divider(height: 1, indent: 56),
                  _InfoRow(
                    icon: Icons.directions_car_outlined,
                    label: 'Vehicle',
                    value: user.vehicle.isEmpty ? 'Not added' : user.vehicle,
                  ),
                ],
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
          const SizedBox(height: 28),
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

class _VerificationCard extends StatelessWidget {
  final bool verified;
  final bool campusEmail;
  final bool working;
  final VoidCallback onResend;
  final VoidCallback onCheck;

  const _VerificationCard({
    required this.verified,
    required this.campusEmail,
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
      title = 'Verified COMSATS member';
      body = 'Others see a green badge next to your name.';
    } else if (campusEmail) {
      title = 'Verify your COMSATS email';
      body = 'Open the link we sent to your @cuwah.edu.pk inbox to get the green badge.';
    } else {
      title = 'Standard member';
      body =
          'Sign up with your @cuwah.edu.pk email to become a verified member.';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: verified ? AppColors.mint : Colors.white,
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
          if (!verified && campusEmail) ...[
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

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListTile(
      leading: Icon(icon, color: AppColors.pine),
      title: Text(label, style: text.bodyMedium),
      subtitle: Text(value, style: text.titleMedium),
    );
  }
}
