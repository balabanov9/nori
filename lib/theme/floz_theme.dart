import 'package:flutter/material.dart';

/// Nori Palette — Apple iOS 26 Liquid Glass in Deep Ocean Sapphire & Ice Cyan.
/// Keeps internal class name `FlozColors` for minimal diff while presenting the Nori identity.
class FlozColors {
  static const bg = Color(0xFF070B12);
  static const bgDeep = Color(0xFF04070C);
  static const card = Color(0xFF0E1520);
  static const cardElevated = Color(0xFF152030);
  static const hairline = Color(0x17FFFFFF);
  static const mint = Color(0xFF38BDF8); // Primary Sky Cyan
  static const mintMid = Color(0xFF7DD3FC); // Luminous Ice Blue
  static const mintSoft = Color(0xFFDCF2FF); // Frost Cyan-White
  static const mintDeep = Color(0xFF0284C7); // Deep Cobalt Sapphire
  static const mintTint = Color(0x1E38BDF8);
  static const ink = Color(0xFFF6FAFF);
  static const secondary = Color(0xFF94A3B8);
  static const tertiary = Color(0xFF5E6E85);
  static const amber = Color(0xFFF5B84B);
  static const coral = Color(0xFFFB7185);

  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [mintDeep, mint, mintSoft],
  );
}

class FlozTheme {
  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      surface: FlozColors.card,
      primary: FlozColors.mint,
      secondary: FlozColors.mintSoft,
      error: FlozColors.coral,
      onPrimary: Color(0xFF041320),
      onSurface: FlozColors.ink,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: FlozColors.bg,
      fontFamily: 'Roboto',
      dividerColor: FlozColors.hairline,
      dividerTheme: const DividerThemeData(
        color: FlozColors.hairline,
        thickness: 0.6,
        space: 0.6,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: FlozColors.mint,
          foregroundColor: const Color(0xFF041320),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: FlozColors.cardElevated,
        hintStyle: const TextStyle(color: FlozColors.tertiary),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: FlozColors.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: FlozColors.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: FlozColors.mint, width: 1.2),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF132238),
        contentTextStyle: const TextStyle(color: FlozColors.ink, fontSize: 13.5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0x387DD3FC)),
        ),
      ),
    );
  }
}
