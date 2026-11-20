import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/uni_logo.dart';
import 'auth_screen.dart';
import 'onboarding_screens.dart';

/// First screen after the native splash: the logo's route line draws itself,
/// the campus pin drops in, then the name appears. Meanwhile the saved login
/// is checked; when both are done we go to Login or the app.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );

  late final Animation<double> _route = CurvedAnimation(
    parent: _anim,
    curve: const Interval(0.0, 0.7, curve: Curves.easeInOutCubic),
  );
  late final Animation<double> _text = CurvedAnimation(
    parent: _anim,
    curve: const Interval(0.6, 1.0, curve: Curves.easeOut),
  );

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final profile = AuthService.loadCurrentProfile().catchError((_) => null);
    // Agar user ne "reduce motion" on kiya ho to animation chhod dein
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (reduceMotion) {
      _anim.value = 1;
    } else {
      await _anim.forward();
      await Future.delayed(const Duration(milliseconds: 250));
    }
    final AppUser? user = await profile;
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, _, _) => user != null
            ? homeFor(user)
            // Google se login hua lekin profile adhoora
            : AuthService.firebaseUser != null
            ? const CompleteProfileScreen()
            : const AuthScreen(),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.headerTop,
        // Logo bilkul center mein (native splash wali jagah), text uske neeche
        body: AnimatedBuilder(
          animation: _anim,
          builder: (context, _) => Stack(
            children: [
              Center(
                child: UniLogo(
                  size: 168,
                  withBackground: false,
                  progress: _route.value,
                ),
              ),
              Align(
                alignment: const Alignment(0, 0.42),
                child: Opacity(
                  opacity: _text.value,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - _text.value)),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'UniPool',
                          style: GoogleFonts.barlowSemiCondensed(
                            fontSize: 44,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Share the ride. Split the fuel.',
                          style: GoogleFonts.barlow(
                            fontSize: 17,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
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
