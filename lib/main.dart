import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/splash_screen.dart';
import 'package:gharvest/state/marketplace_controller.dart';
import 'package:gharvest/state/theme_controller.dart';
import 'package:gharvest/auth_service.dart';
import 'package:gharvest/voice_loop_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(AuthService.instance.restoreSession());
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeController()),
        ChangeNotifierProvider(create: (_) => MarketplaceController()),
        // VoiceLoopController is the authoritative state machine for the
        // continuous voice conversation system.  It is placed at the app root
        // so that both MainShellScreen and VoiceAssistantScreen can read it
        // via context.read / context.watch / Consumer.
        ChangeNotifierProvider(create: (_) => VoiceLoopController()),
        ChangeNotifierProvider(create: (_) => AuthService.instance),
      ],
      child: Consumer<ThemeController>(
        builder: (context, themeController, _) {
          final isDark = themeController.isDark;
          return MaterialApp(
            title: 'GHarvest',
            debugShowCheckedModeBanner: false,
            theme: _buildTheme(Brightness.light),
            darkTheme: _buildTheme(Brightness.dark),
            themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
            home: const SplashScreen(),
            builder: (context, child) => MediaQuery.withClampedTextScaling(
              minScaleFactor: 1.08,
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
      ),
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final primary = isDark ? AppColors.darkPrimary : AppColors.primary;
    final accent = isDark ? AppColors.darkAccent : AppColors.accent;
    final background = isDark ? AppColors.darkBackground : AppColors.background;
    final surface = isDark ? AppColors.darkSurface : AppColors.surface;
    final text = isDark ? AppColors.darkText : AppColors.text;
    final border = isDark ? AppColors.darkBorder : AppColors.border;

    final baseTextTheme = GoogleFonts.notoSansTextTheme(
      ThemeData(brightness: brightness).textTheme,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: GoogleFonts.notoSans().fontFamily,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: primary,
        onPrimary: isDark ? AppColors.darkSecondary : Colors.white,
        secondary: accent,
        onSecondary: isDark ? AppColors.darkSecondary : AppColors.secondary,
        error: isDark ? const Color(0xFFFF8A80) : const Color(0xFFD64545),
        onError: Colors.white,
        surface: surface,
        onSurface: text,
        onSurfaceVariant: isDark ? AppColors.darkMuted : AppColors.muted,
        outline: isDark ? AppColors.darkBorder : AppColors.border,
        outlineVariant: isDark
            ? const Color(0xFF414945)
            : const Color(0xFFCFD8D1),
      ),
      scaffoldBackgroundColor: background,
      cardColor: surface,
      appBarTheme: AppBarTheme(
        backgroundColor: primary,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: isDark ? AppColors.darkSecondary : Colors.white,
          fontFamily: GoogleFonts.notoSans().fontFamily,
        ),
        iconTheme: IconThemeData(
          color: isDark ? AppColors.darkSecondary : Colors.white,
        ),
      ),
      textTheme: baseTextTheme.apply(bodyColor: text, displayColor: text),
      dividerColor: border,
      iconTheme: IconThemeData(
        color: isDark ? AppColors.darkMuted : AppColors.muted,
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(color: text, height: 1.45),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: surface,
        showDragHandle: true,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? const Color(0xFF2D3531) : AppColors.text,
        contentTextStyle: TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: primary),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: BorderSide(color: primary),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: TextStyle(
          color: isDark ? AppColors.darkMuted : AppColors.muted,
        ),
        hintStyle: TextStyle(
          color: isDark
              ? AppColors.darkMuted.withValues(alpha: .8)
              : AppColors.muted.withValues(alpha: .8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: isDark ? const Color(0xFFFF8A80) : const Color(0xFFD64545),
          ),
        ),
      ),
    );
  }
}
