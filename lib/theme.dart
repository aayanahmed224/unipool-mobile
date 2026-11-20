import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// UniPool design tokens.
///
/// Idea: campus transit. Ride cards look like boarding passes, type is
/// Barlow (inspired by highway / transit signage), green is the route colour
/// and amber is the "signal" colour for seats, fares and times.
///
/// Light aur dark dono: rang getters hain jo [AppColors.dark] dekh kar
/// badalte hain. Mode badle to [ThemeController] poori app dobara banata hai.
class AppColors {
  static bool dark = false;

  static Color get pine =>
      dark ? const Color(0xFF2F8F5B) : const Color(0xFF0F5132);
  static Color get pineDark =>
      dark ? const Color(0xFF1F6B43) : const Color(0xFF0A3A24);
  static Color get mint =>
      dark ? const Color(0xFF1B3628) : const Color(0xFFE3F1E9);
  static Color get paper =>
      dark ? const Color(0xFF0E1311) : const Color(0xFFF7F8F5);
  static Color get card => dark ? const Color(0xFF171F1B) : Colors.white;
  static const signal = Color(0xFFF2A531); // seats, fares, highlights
  static Color get ink =>
      dark ? const Color(0xFFE6ECE9) : const Color(0xFF1C2421);
  static Color get slate =>
      dark ? const Color(0xFF9AA8A2) : const Color(0xFF5E6B66);
  static Color get line =>
      dark ? const Color(0xFF29342F) : const Color(0xFFDCE3DF);
  static const danger = Color(0xFFD9443B);
  static Color get dangerSoft =>
      dark ? const Color(0xFF3A1D1B) : const Color(0xFFFCEEEE);

  /// Header ka gradient (dono modes mein gehra hara)
  static const headerTop = Color(0xFF0F5132);
  static const headerBottom = Color(0xFF0A3A24);
}

/// Light / dark / system. Pasand phone par yaad rehti hai.
class ThemeController {
  static final mode = ValueNotifier<ThemeMode>(ThemeMode.system);
  static const _key = 'theme_mode';

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getString(_key);
      mode.value = ThemeMode.values.firstWhere(
        (m) => m.name == v,
        orElse: () => ThemeMode.system,
      );
    } catch (_) {}
  }

  static Future<void> set(ThemeMode m) async {
    mode.value = m;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, m.name);
    } catch (_) {}
  }

  /// Status bar icons: halki background par gehre, gehri par safed
  static SystemUiOverlayStyle get overlay =>
      AppColors.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
}

ThemeData buildAppTheme({required bool dark}) {
  AppColors.dark = dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF0F5132),
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: AppColors.pine,
    secondary: AppColors.signal,
    surface: AppColors.card,
    onSurface: AppColors.ink,
    error: AppColors.danger,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  final TextTheme text = base.textTheme.apply(
    fontFamily: GoogleFonts.barlow().fontFamily,
    bodyColor: AppColors.ink,
    displayColor: AppColors.ink,
  );

  return base.copyWith(
    scaffoldBackgroundColor: AppColors.paper,
    // Insta jaisi smooth navigation: naya page daayen se slide hota hai
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    textTheme: text.copyWith(
      // Big signage-style numbers (departure times)
      displaySmall: GoogleFonts.barlowSemiCondensed(
        fontSize: 34,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
        height: 1.0,
      ),
      headlineMedium: GoogleFonts.barlowSemiCondensed(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
      titleLarge: GoogleFonts.barlow(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
      titleMedium: GoogleFonts.barlow(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      bodyLarge: GoogleFonts.barlow(fontSize: 16, color: AppColors.ink),
      bodyMedium: GoogleFonts.barlow(fontSize: 14.5, color: AppColors.slate),
      labelLarge: GoogleFonts.barlow(fontSize: 15, fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.paper,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: ThemeController.overlay,
      titleTextStyle: GoogleFonts.barlowSemiCondensed(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.pine,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: GoogleFonts.barlow(
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.pine,
        minimumSize: const Size(0, 48),
        side: BorderSide(color: AppColors.line, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: GoogleFonts.barlow(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.pine),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: GoogleFonts.barlow(color: AppColors.slate),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.pine, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.card,
      indicatorColor: AppColors.mint,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(
        GoogleFonts.barlow(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.pine,
      foregroundColor: Colors.white,
      extendedTextStyle: GoogleFonts.barlow(
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: GoogleFonts.barlowSemiCondensed(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.paper,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF2A3530) : const Color(0xFF1C2421),
      contentTextStyle: GoogleFonts.barlow(fontSize: 15, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.card,
      selectedColor: AppColors.mint,
      side: BorderSide(color: AppColors.line),
      labelStyle: GoogleFonts.barlow(color: AppColors.ink),
    ),
    listTileTheme: ListTileThemeData(iconColor: AppColors.pine),
    dividerTheme: DividerThemeData(color: AppColors.line, thickness: 1),
  );
}
