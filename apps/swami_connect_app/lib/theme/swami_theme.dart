import 'package:flutter/material.dart';

class SwamiColors {
  static const Color purple = Color(0xFF8572FF);
  static const Color purpleSoft = Color(0xFFA292FF);
  static const Color pink = Color(0xFFF07DF2);
  static const Color amber = Color(0xFFFBC663);
  static const Color peach = Color(0xFFFAB565);
  static const Color sky = Color(0xFF74C6F8);

  static const Color canvas = Color(0xFFF8F9FB);
  static const Color card = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF15161A);
  static const Color navDark = Color(0xFF16161B);
  static const Color muted = Color(0xFF8E929B);
  static const Color border = Color(0xFFECEEF3);

  static const Color saffron = purple;
  static const Color deepSaffron = Color(0xFF6B57F5);
  static const Color gold = amber;
  static const Color cream = canvas;
  static const Color danger = Color(0xFFEF4444);
  static const Color safeGreen = Color(0xFF16A34A);
}

class _SmoothPageTransitionsBuilder extends PageTransitionsBuilder {
  const _SmoothPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.05, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

class SwamiTheme {
  static const PageTransitionsTheme _transitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: _SmoothPageTransitionsBuilder(),
      TargetPlatform.iOS: _SmoothPageTransitionsBuilder(),
    },
  );

  static ThemeData build() {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: SwamiColors.canvas,
      pageTransitionsTheme: _transitions,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      colorScheme: ColorScheme.fromSeed(
        seedColor: SwamiColors.purple,
        primary: SwamiColors.purple,
        secondary: SwamiColors.ink,
        surface: SwamiColors.card,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: SwamiColors.canvas,
        foregroundColor: SwamiColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: SwamiColors.ink,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: SwamiColors.ink,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: SwamiColors.ink,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: SwamiColors.ink,
          side: const BorderSide(color: SwamiColors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: SwamiColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: SwamiColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: SwamiColors.purple, width: 1.6),
        ),
      ),
    );
  }
}