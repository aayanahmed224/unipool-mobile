import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../services/contact_service.dart';
import '../theme.dart';
import '../widgets/bits.dart';
import '../widgets/uni_logo.dart';
import 'onboarding_screens.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  bool _isDriver = false;
  bool _isLogin = true;
  bool _isLoading = false;
  bool _googleLoading = false;
  bool _hidePassword = true;
  String _gender = '';
  String _vehicleType = 'bike';

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _vehicleController = TextEditingController();
  final _phoneController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _vehicleController.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    setState(() => _isLoading = true);
    try {
      if (_isLogin) {
        var user = await AuthService.signIn(email: email, password: password);
        // Ek account dono kaam kar sakta hai: jo upar chuna, usi mode mein
        if (_isDriver != user.isDriver) {
          if (_isDriver && user.vehicle.isEmpty) {
            _showMessage(
              'Logged in as a rider. Tap Driver at the top of Home to add your bike or car.',
            );
          } else {
            user = await AuthService.switchMode(user, toDriver: _isDriver);
          }
        }
        if (!mounted) return;
        goHome(context, user);
      } else {
        final user = await AuthService.signUp(
          name: _nameController.text.trim(),
          email: email,
          password: password,
          isDriver: _isDriver,
          phone: ContactService.normalize(_phoneController.text)!,
          vehicle: _isDriver ? _vehicleController.text.trim() : '',
          vehicleType: _vehicleType,
          gender: _gender,
        );
        if (!mounted) return;
        goHome(context, user);
      }
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _google() async {
    setState(() => _googleLoading = true);
    try {
      var user = await AuthService.signInWithGoogle();
      if (user != null &&
          user.isDriver != _isDriver &&
          (!_isDriver || user.vehicle.isNotEmpty)) {
        user = await AuthService.switchMode(user, toDriver: _isDriver);
      }
      if (!mounted) return;
      if (user == null) {
        // Naya Google user: role aur number
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const CompleteProfileScreen()),
          (_) => false,
        );
      } else {
        goHome(context, user);
      }
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  /// Email par password reset link (Firebase, free).
  Future<void> _forgotPassword() async {
    final ctrl = TextEditingController(text: _emailController.text.trim());
    final email = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset your password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the email you signed up with. We will send a link to set a new password.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.mail_outline),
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
            child: const Text('Send link'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (email == null) return;
    final problem = AuthService.validateEmail(email);
    if (problem != null) {
      _showMessage(problem);
      return;
    }
    try {
      await AuthService.sendPasswordReset(email);
      _showMessage(
        'If $email has an account, a reset link is on its way. Check spam too.',
      );
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    }
  }

  void _switchMode() {
    setState(() => _isLogin = !_isLogin);
    _form.currentState?.reset();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final role = _isDriver ? 'driver' : 'rider';
    final busy = _isLoading || _googleLoading;

    // Green header ke upar status bar icons safed
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Header(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                child: Form(
                  key: _form,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RoleToggle(
                        isDriver: _isDriver,
                        onChanged: (v) => setState(() => _isDriver = v),
                      ),
                      const SizedBox(height: 28),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.topLeft,
                          children: [...previous, ?current],
                        ),
                        child: Column(
                          key: ValueKey('$_isLogin$_isDriver'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isLogin
                                  ? 'Log in as a $role'
                                  : 'Create a $role account',
                              style: text.headlineMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _isDriver
                                  ? 'Offer your empty seats and split the fuel cost.'
                                  : 'Find a seat on a ride that goes your way.',
                              style: text.bodyLarge?.copyWith(
                                color: AppColors.slate,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      if (!_isLogin) ...[
                        TextFormField(
                          controller: _nameController,
                          textCapitalization: TextCapitalization.words,
                          validator: AuthService.validateName,
                          decoration: const InputDecoration(
                            labelText: 'Full name',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        validator: AuthService.validateEmail,
                        decoration: InputDecoration(
                          labelText: 'Email',
                          helperText: _isLogin ? null : 'We will send a link to verify it. A university email (.edu.pk) also gets a Verified badge.',
                          helperMaxLines: 2,
                          prefixIcon: const Icon(Icons.mail_outline),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _hidePassword,
                        autofillHints: [
                          _isLogin
                              ? AutofillHints.password
                              : AutofillHints.newPassword,
                        ],
                        validator: _isLogin
                            ? (v) => (v ?? '').isEmpty
                                  ? 'Enter your password'
                                  : null
                            : AuthService.validatePassword,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          helperText: _isLogin ? null : 'At least 8 characters with a letter and a number',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _hidePassword
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              _hidePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setState(() => _hidePassword = !_hidePassword),
                          ),
                        ),
                      ),
                      if (_isLogin)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: busy ? null : _forgotPassword,
                            child: Text(
                              'Forgot password?',
                              style: GoogleFonts.barlow(
                                fontWeight: FontWeight.w600,
                                color: AppColors.pine,
                              ),
                            ),
                          ),
                        ),
                      if (!_isLogin) ...[
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _confirmController,
                          obscureText: _hidePassword,
                          validator: (v) => v != _passwordController.text
                              ? 'Passwords do not match'
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Confirm password',
                            prefixIcon: Icon(Icons.lock_reset),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          validator: AuthService.validatePhone,
                          decoration: const InputDecoration(
                            labelText: 'Mobile number',
                            hintText: '0300 1234567',
                            helperText: 'One number per account. Only people you ride with can see it.',
                            helperMaxLines: 2,
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        GenderPicker(
                          value: _gender,
                          onChanged: (g) => setState(() => _gender = g),
                        ),
                      ],
                      if (!_isLogin && _isDriver) ...[
                        const SizedBox(height: 14),
                        VehicleTypePicker(
                          value: _vehicleType,
                          onChanged: (t) => setState(() => _vehicleType = t),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _vehicleController,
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
                        onPressed: busy ? null : _submit,
                        child: _isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Text(_isLogin ? 'Log in' : 'Create account'),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text('or', style: text.bodyMedium),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton(
                        onPressed: busy ? null : _google,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.ink,
                          minimumSize: const Size(0, 52),
                        ),
                        child: _googleLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                ),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const _GoogleG(),
                                  const SizedBox(width: 12),
                                  Text(
                                    'Continue with Google',
                                    style: GoogleFonts.barlow(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: busy ? null : _switchMode,
                        child: Text(
                          _isLogin
                              ? 'New to UniPool? Create an account'
                              : 'Already have an account? Log in',
                          style: GoogleFonts.barlow(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.pine,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Google ka rangeen "G" (bina image ke)
class _GoogleG extends StatelessWidget {
  const _GoogleG();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      child: ShaderMask(
        shaderCallback: (r) => const SweepGradient(
          colors: [
            Color(0xFFEA4335),
            Color(0xFFFBBC05),
            Color(0xFF34A853),
            Color(0xFF4285F4),
            Color(0xFFEA4335),
          ],
        ).createShader(r),
        child: Text(
          'G',
          style: GoogleFonts.roboto(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// Green header with the logo and a route line: start dot to campus pin.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.headerTop, AppColors.headerBottom],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        MediaQuery.of(context).padding.top + 28,
        24,
        28,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const UniLogo(size: 60, withBackground: false),
              const SizedBox(width: 14),
              Text(
                'UniPool',
                style: GoogleFonts.barlowSemiCondensed(
                  fontSize: 38,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'Share the ride.\nSplit the fuel.',
            style: GoogleFonts.barlow(
              fontSize: 22,
              fontWeight: FontWeight.w500,
              color: Colors.white,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 22),
          const _RouteStrip(),
        ],
      ),
    );
  }
}

class _RouteStrip extends StatelessWidget {
  const _RouteStrip();

  @override
  Widget build(BuildContext context) {
    final label = GoogleFonts.barlow(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: Colors.white.withValues(alpha: 0.85),
    );
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.signal, width: 3),
          ),
        ),
        const SizedBox(width: 8),
        Text('Pickup', style: label),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 3,
            color: Colors.white.withValues(alpha: 0.35),
          ),
        ),
        const SizedBox(width: 8),
        Text('Destination', style: label),
        const SizedBox(width: 6),
        const Icon(Icons.location_on, color: AppColors.signal, size: 20),
      ],
    );
  }
}
