import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../services/contact_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/bits.dart';
import 'account_screens.dart';
import 'auth_screen.dart';
import 'main_shell.dart';

/// Login ke baad sahi screen: email verify nahi hui to [VerifyEmailScreen],
/// warna app.
Widget homeFor(AppUser user) => user.isSuspended
    // Admin ne account roka hua hai
    ? SuspendedScreen(user: user)
    : AuthService.needsEmailVerification
    ? VerifyEmailScreen(user: user)
    : MainShell(user: user);

void goHome(BuildContext context, AppUser user) {
  Navigator.of(context).pushAndRemoveUntil(
    PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, _, _) => homeFor(user),
      transitionsBuilder: (_, a, _, child) =>
          FadeTransition(opacity: a, child: child),
    ),
    (_) => false,
  );
}

Future<void> signOutToLogin(BuildContext context) async {
  await AuthService.signOut();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const AuthScreen()),
    (_) => false,
  );
}

// ======================================================================
// Email verification (account bante waqt)
// ======================================================================

class VerifyEmailScreen extends StatefulWidget {
  final AppUser user;

  const VerifyEmailScreen({super.key, required this.user});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  Timer? _poll;
  bool _busy = false;
  int _cooldown = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    // Har 4 second: link khol diya to khud aage
    _poll = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _check(silent: true),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _check({bool silent = false}) async {
    if (_busy) return;
    if (!silent) setState(() => _busy = true);
    try {
      final ok = await AuthService.reloadVerified();
      if (!mounted) return;
      if (ok) {
        _poll?.cancel();
        final fresh = await AuthService.loadCurrentProfile() ?? widget.user;
        if (!mounted) return;
        goHome(context, fresh);
      } else if (!silent) {
        _msg('Not verified yet. Open the link in the email first.');
      }
    } catch (e) {
      if (!silent) _msg(AuthService.friendlyError(e));
    } finally {
      if (mounted && !silent) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      await AuthService.resendVerificationEmail();
      _msg('Email sent again to ${widget.user.email}.');
      setState(() => _cooldown = 60);
      _cooldownTimer?.cancel();
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return t.cancel();
        setState(() => _cooldown--);
        if (_cooldown <= 0) t.cancel();
      });
    } catch (e) {
      _msg(AuthService.friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.mark_email_unread_outlined,
                  size: 56,
                  color: AppColors.pine,
                ),
              ),
            ),
            const SizedBox(height: 28),
            Text(
              'Verify your email',
              style: text.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'We sent a link to\n${widget.user.email}\nOpen it to finish creating your account. Check the spam folder too.',
              style: text.bodyLarge?.copyWith(color: AppColors.slate),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 30),
            FilledButton(
              onPressed: _busy ? null : () => _check(),
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text('I have verified'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _cooldown > 0 ? null : _resend,
              child: Text(
                _cooldown > 0 ? 'Resend in $_cooldown s' : 'Resend email',
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => signOutToLogin(context),
              child: const Text('Use a different account'),
            ),
          ],
        ),
      ),
    );
  }
}

// ======================================================================
// Google ke naye user ka profile
// ======================================================================

class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: AuthService.firebaseUser?.displayName ?? '',
  );
  final _phone = TextEditingController();
  final _vehicle = TextEditingController();
  bool _isDriver = false;
  String _gender = '';
  String _vehicleType = 'bike';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _vehicle.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final user = await AuthService.completeProfile(
        isDriver: _isDriver,
        name: _name.text.trim(),
        phone: ContactService.normalize(_phone.text)!,
        vehicle: _isDriver ? _vehicle.text.trim() : '',
        vehicleType: _vehicleType,
        gender: _gender,
      );
      if (!mounted) return;
      goHome(context, user);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AuthService.friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) signOutToLogin(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Finish your profile'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Cancel',
            onPressed: () => signOutToLogin(context),
          ),
        ),
        body: Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Text(
                'Signed in as ${AuthService.firebaseUser?.email ?? ''}. A few details and you are in.',
                style: text.bodyLarge?.copyWith(color: AppColors.slate),
              ),
              const SizedBox(height: 18),
              RoleToggle(
                isDriver: _isDriver,
                onChanged: (v) => setState(() => _isDriver = v),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                validator: AuthService.validateName,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                validator: AuthService.validatePhone,
                decoration: const InputDecoration(
                  labelText: 'Mobile number',
                  hintText: '0300 1234567',
                  helperText: 'One number per account. Shown only to people you ride with.',
                  helperMaxLines: 2,
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 14),
              GenderPicker(
                value: _gender,
                onChanged: (g) => setState(() => _gender = g),
              ),
              if (_isDriver) ...[
                const SizedBox(height: 14),
                VehicleTypePicker(
                  value: _vehicleType,
                  onChanged: (t) => setState(() => _vehicleType = t),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _vehicle,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v ?? '').trim().length < 2
                      ? (_vehicleType == 'bike'
                            ? 'Add your bike, for example Honda CG 125'
                            : 'Add your car, for example Suzuki Cultus')
                      : null,
                  decoration: InputDecoration(
                    labelText: _vehicleType == 'bike' ? 'Bike' : 'Car',
                    hintText: _vehicleType == 'bike'
                        ? 'Honda CG 125, Yamaha YBR'
                        : 'Suzuki Cultus, Toyota Corolla',
                    prefixIcon: Icon(vehicleIcon(_vehicleType)),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: const Text('Continue'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================================================================
// Shared form pieces
// ======================================================================

class RoleToggle extends StatelessWidget {
  final bool isDriver;
  final ValueChanged<bool> onChanged;

  const RoleToggle({
    super.key,
    required this.isDriver,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<bool>(
      segments: const [
        ButtonSegment(
          value: false,
          icon: Icon(Icons.hail_outlined),
          label: Text('Rider'),
        ),
        ButtonSegment(
          value: true,
          icon: Icon(Icons.two_wheeler),
          label: Text('Driver'),
        ),
      ],
      selected: {isDriver},
      showSelectedIcon: false,
      onSelectionChanged: (s) => onChanged(s.first),
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: AppColors.pine,
        selectedForegroundColor: Colors.white,
        foregroundColor: AppColors.ink,
        side: BorderSide(color: AppColors.line),
        minimumSize: const Size(0, 48),
        textStyle: GoogleFonts.barlow(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class GenderPicker extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const GenderPicker({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Gender (for women-only rides)', style: text.bodyMedium),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            for (final (v, l) in const [
              ('female', 'Female'),
              ('male', 'Male'),
              ('', 'Prefer not to say'),
            ])
              ChoiceChip(
                label: Text(l),
                selected: value == v,
                onSelected: (_) => onChanged(v),
              ),
          ],
        ),
      ],
    );
  }
}
