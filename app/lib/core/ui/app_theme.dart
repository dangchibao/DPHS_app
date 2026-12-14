import 'package:material_ui/material_ui.dart';

/// Bảng màu dùng chung cho toàn bộ giao diện (Web PWA và native).
class AppColors {
  const AppColors._();
  static const primary = Color(0xff1763c0);
  static const primaryDark = Color(0xff0f4a94);
  static const primarySoft = Color(0xffe6f0fb);
  static const background = Color(0xfff3f6fa);
  static const surface = Colors.white;
  static const border = Color(0xffdbe3ee);
  static const text = Color(0xff0f172a);
  static const muted = Color(0xff475569);
  static const success = Color(0xff15803d);
  static const successSoft = Color(0xffe3f6e9);
  static const warning = Color(0xffb45309);
  static const warningSoft = Color(0xfffff1d6);
  static const danger = Color(0xffb91c1c);
  static const dangerSoft = Color(0xffffe4e6);
  static const info = Color(0xff1d4ed8);
  static const infoSoft = Color(0xffdbeafe);
}

/// Khoảng cách chuẩn: dùng các bội số này thay cho số tùy ý.
class Gap {
  const Gap._();
  static const xs = 4.0, sm = 8.0, md = 16.0, lg = 24.0, xl = 32.0;
}

/// Điểm ngắt bố cục: điện thoại < 700, máy tính bảng < 1100, máy tính còn lại.
class Breakpoints {
  const Breakpoints._();
  static const phone = 700.0, tablet = 1100.0;
}

ThemeData buildAppTheme() {
  const radius = 12.0;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    primary: AppColors.primary,
    surface: AppColors.surface,
    error: AppColors.danger,
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: color, width: width),
      );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'NotoSans',
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    dividerColor: AppColors.border,
    textTheme: const TextTheme(
      headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
      titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      bodyLarge: TextStyle(fontSize: 16, height: 1.4),
      bodyMedium: TextStyle(fontSize: 15, height: 1.4),
      bodySmall: TextStyle(fontSize: 13, height: 1.35),
    ).apply(bodyColor: AppColors.text, displayColor: AppColors.text),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(AppColors.border),
      enabledBorder: border(AppColors.border),
      focusedBorder: border(AppColors.primary, 2),
      errorBorder: border(AppColors.danger),
      focusedErrorBorder: border(AppColors.danger, 2),
    ),
    appBarTheme: const AppBarThemeData(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 1,
      titleTextStyle: TextStyle(
        fontFamily: 'NotoSans',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: shape,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(96, 48),
        shape: shape,
        textStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(96, 48),
        shape: shape,
        side: const BorderSide(color: AppColors.border),
        textStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 44),
        shape: shape,
        textStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: const BorderSide(color: AppColors.border),
      backgroundColor: Colors.white,
      selectedColor: AppColors.primarySoft,
    ),
    dataTableTheme: const DataTableThemeData(
      headingRowColor: WidgetStatePropertyAll(Color(0xfff1f5f9)),
      headingTextStyle: TextStyle(
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
      dividerThickness: 0.6,
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.primarySoft,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: AppColors.muted,
      selectedColor: AppColors.primaryDark,
      selectedTileColor: AppColors.primarySoft,
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, space: 1),
  );
}
