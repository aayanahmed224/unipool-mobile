import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../theme.dart';
import '../user_data.dart';
import 'main_shell.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isDriver = false;
  bool _isLogin = true;
  bool _isLoading = false;
  bool _hidePassword = true;

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _vehicleController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _vehicleController.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final name = _nameController.text.trim();
    final vehicle = _vehicleController.text.trim();

    if (email.isEmpty || password.isEmpty || (!_isLogin && name.isEmpty)) {
      _showMessage('Fill in all the fields to continue.');
      return;
    }
    if (!_isLogin && _isDriver && vehicle.isEmpty) {
      _showMessage('Add your vehicle, for example Honda CG 125.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final AppUser user;
      if (_isLogin) {
        user = await AuthService.signIn(email: email, password: password);
        // Student portal se driver login na ho, aur ulta bhi
        if (_isDriver != user.isDriver) {
          await AuthService.signOut();
          _showMessage(
            user.isDriver
                ? 'This is a driver account. Switch to Driver above.'
                : 'This is a student account. Switch to Student above.',
          );
          return;
        }
      } else {
        user = await AuthService.signUp(
          name: name,
          email: email,
          password: password,
          isDriver: _isDriver,
          vehicle: _isDriver ? vehicle : '',
        );
        _showMessage(
          isCampusEmail(email)
              ? 'Account created. Check your COMSATS inbox to get verified.'
              : 'Account created.',
        );
      }
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => MainShell(user: user)),
      );
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final role = _isDriver ? 'driver' : 'student';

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: false,
                          icon: Icon(Icons.school_outlined),
                          label: Text('Student'),
                        ),
                        ButtonSegment(
                          value: true,
                          icon: Icon(Icons.two_wheeler),
                          label: Text('Driver'),
                        ),
                      ],
                      selected: {_isDriver},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) =>
                          setState(() => _isDriver = s.first),
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: AppColors.pine,
                        selectedForegroundColor: Colors.white,
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.line),
                        minimumSize: const Size(0, 48),
                        textStyle: GoogleFonts.barlow(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      _isLogin ? 'Log in as a $role' : 'Create a $role account',
                      style: text.headlineMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isDriver
                          ? 'Offer your empty seats and split the fuel cost.'
                          : 'Find a seat on a ride that goes your way.',
                      style: text.bodyLarge?.copyWith(color: AppColors.slate),
                    ),
                    const SizedBox(height: 22),
                    if (!_isLogin) ...[
                      TextField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Full name',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: 'Email',
                        helperText: _isLogin
                            ? null
                            : 'Use your @cuwah.edu.pk email to get verified',
                        prefixIcon: const Icon(Icons.mail_outline),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _passwordController,
                      obscureText: _hidePassword,
                      decoration: InputDecoration(
                        labelText: 'Password',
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
                    if (!_isLogin && _isDriver) ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: _vehicleController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Vehicle',
                          hintText: 'Honda CG 125, Suzuki Cultus',
                          prefixIcon: Icon(Icons.directions_car_outlined),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _isLoading ? null : _submit,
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
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => setState(() => _isLogin = !_isLogin),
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
            ],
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
      color: AppColors.pine,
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
              Container(
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Image.asset('assets/images/logo.png'),
              ),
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
            'Share the ride to campus.\nSplit the fuel.',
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
        Text('Taxila', style: label),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 3,
            color: Colors.white.withValues(alpha: 0.35),
          ),
        ),
        const SizedBox(width: 8),
        Text('COMSATS Wah', style: label),
        const SizedBox(width: 6),
        const Icon(Icons.location_on, color: AppColors.signal, size: 20),
      ],
    );
  }
}
