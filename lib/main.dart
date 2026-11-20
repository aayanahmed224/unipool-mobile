import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'screens/intro_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android par config android/app/google-services.json se aati hai
  await Firebase.initializeApp();
  await ThemeController.load();
  runApp(const UniPoolApp());
}

class UniPoolApp extends StatefulWidget {
  const UniPoolApp({super.key});

  @override
  State<UniPoolApp> createState() => _UniPoolAppState();
}

class _UniPoolAppState extends State<UniPoolApp> with WidgetsBindingObserver {
  bool? _lastDark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ThemeController.mode.addListener(_onChange);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ThemeController.mode.removeListener(_onChange);
    super.dispose();
  }

  // Phone ki dark/light setting badli
  @override
  void didChangePlatformBrightness() => _onChange();

  void _onChange() => setState(() {});

  bool get _dark {
    switch (ThemeController.mode.value) {
      case ThemeMode.dark:
        return true;
      case ThemeMode.light:
        return false;
      case ThemeMode.system:
        return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = _dark;
    final theme = buildAppTheme(dark: dark);
    if (_lastDark != null && _lastDark != dark) {
      // Rang static getters hain: poora tree dobara banao
      WidgetsBinding.instance.addPostFrameCallback((_) {
        void rebuild(Element e) {
          e.markNeedsBuild();
          e.visitChildren(rebuild);
        }

        (context as Element).visitChildren(rebuild);
      });
    }
    _lastDark = dark;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'UniPool',
      theme: theme,
      themeAnimationDuration: Duration.zero,
      home: const IntroScreen(),
    );
  }
}
