import 'package:flutter/material.dart';

/// Supported app-wide festival theme identifiers (matches DB check constraint).
enum FestivalThemeId {
  defaultTheme('default'),
  diwali('diwali'),
  pongal('pongal'),
  christmas('christmas'),
  newYear('new_year'),
  eid('eid'),
  independenceDay('independence_day');

  final String key;
  const FestivalThemeId(this.key);

  static FestivalThemeId fromKey(String? raw) {
    final clean = raw?.trim().toLowerCase() ?? 'default';
    for (final id in FestivalThemeId.values) {
      if (id.key == clean) return id;
    }
    return FestivalThemeId.defaultTheme;
  }
}

/// Complete visual specification for a Fresh Cane festival theme.
/// All colors are tuned for high contrast so white text stays crisp and readable.
@immutable
class FestivalThemeConfig {
  final FestivalThemeId id;
  final String name;
  final String subtitle;
  final String greeting;
  final IconData icon;
  final String androidAlias;
  final String iconAssetPath;
  final Color primary;
  final Color primaryDark;
  final Color primaryMedium;
  final Color primaryLight;
  final Color accent;
  final Color accentLight;
  final Color surfaceTint;
  final Color splashInner;
  final Color splashOuter;
  final Color loginBg;
  final Color loginCard;
  final Color loginBorder;

  const FestivalThemeConfig({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.greeting,
    required this.icon,
    required this.androidAlias,
    required this.iconAssetPath,
    required this.primary,
    required this.primaryDark,
    required this.primaryMedium,
    required this.primaryLight,
    required this.accent,
    required this.accentLight,
    required this.surfaceTint,
    required this.splashInner,
    required this.splashOuter,
    required this.loginBg,
    required this.loginCard,
    required this.loginBorder,
  });

  bool get isDefault => id == FestivalThemeId.defaultTheme;

  LinearGradient get primaryGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [primaryDark, primary, primaryMedium],
      );

  RadialGradient get splashGradient => RadialGradient(
        center: Alignment.center,
        radius: 1.1,
        colors: [splashInner, splashOuter],
      );

  static const FestivalThemeConfig defaultConfig = FestivalThemeConfig(
    id: FestivalThemeId.defaultTheme,
    name: 'Default Fresh Cane',
    subtitle: 'Original signature green look',
    greeting: '',
    icon: Icons.eco_rounded,
    androidAlias: 'LauncherDefault',
    iconAssetPath: 'assets/images/fresh_cane_logo.png',
    primary: Color(0xFF2D6A4F),
    primaryDark: Color(0xFF0F2E1E),
    primaryMedium: Color(0xFF266540),
    primaryLight: Color(0xFFE8F5E9),
    accent: Color(0xFF7CB342),
    accentLight: Color(0xFFF1F8E9),
    surfaceTint: Color(0xFFFAF9F6),
    splashInner: Color(0xFF1B4332),
    splashOuter: Color(0xFF081C15),
    loginBg: Color(0xFF0A2215),
    loginCard: Color(0xFF133824),
    loginBorder: Color(0xFF265036),
  );

  static const FestivalThemeConfig diwali = FestivalThemeConfig(
    id: FestivalThemeId.diwali,
    name: 'Diwali',
    subtitle: 'Royal maroon & warm diya gold',
    greeting: 'Happy Diwali ✨',
    icon: Icons.auto_awesome_rounded,
    androidAlias: 'LauncherDiwali',
    iconAssetPath: 'assets/images/themes/diwali.png',
    primary: Color(0xFF881337),
    primaryDark: Color(0xFF3B071E),
    primaryMedium: Color(0xFF6D1030),
    primaryLight: Color(0xFFFFF1F2),
    accent: Color(0xFFD97706),
    accentLight: Color(0xFFFEF3C7),
    surfaceTint: Color(0xFFF2DDE3),
    splashInner: Color(0xFF6D1030),
    splashOuter: Color(0xFF2A0415),
    loginBg: Color(0xFF2A0415),
    loginCard: Color(0xFF450B25),
    loginBorder: Color(0xFF831843),
  );

  static const FestivalThemeConfig pongal = FestivalThemeConfig(
    id: FestivalThemeId.pongal,
    name: 'Pongal',
    subtitle: 'Harvest terracotta & turmeric gold',
    greeting: 'Happy Pongal 🌾',
    icon: Icons.wb_sunny_rounded,
    androidAlias: 'LauncherPongal',
    iconAssetPath: 'assets/images/themes/pongal.png',
    primary: Color(0xFF9A3412),
    primaryDark: Color(0xFF4A1D08),
    primaryMedium: Color(0xFF7C2D12),
    primaryLight: Color(0xFFFFF7ED),
    accent: Color(0xFFCA8A04),
    accentLight: Color(0xFFFEF9C3),
    surfaceTint: Color(0xFFF4E1CE),
    splashInner: Color(0xFF7C2D12),
    splashOuter: Color(0xFF361304),
    loginBg: Color(0xFF361304),
    loginCard: Color(0xFF54210A),
    loginBorder: Color(0xFF9A3412),
  );

  static const FestivalThemeConfig christmas = FestivalThemeConfig(
    id: FestivalThemeId.christmas,
    name: 'Christmas',
    subtitle: 'Festive evergreen & berry crimson',
    greeting: 'Merry Christmas 🎄',
    icon: Icons.park_rounded,
    androidAlias: 'LauncherChristmas',
    iconAssetPath: 'assets/images/themes/christmas.png',
    primary: Color(0xFF991B1B),
    primaryDark: Color(0xFF0B3D24),
    primaryMedium: Color(0xFF7F1D1D),
    primaryLight: Color(0xFFFEF2F2),
    accent: Color(0xFF15803D),
    accentLight: Color(0xFFDCFCE7),
    surfaceTint: Color(0xFFD6E4EE),
    splashInner: Color(0xFF14532D),
    splashOuter: Color(0xFF2D0A0A),
    loginBg: Color(0xFF092818),
    loginCard: Color(0xFF133E27),
    loginBorder: Color(0xFF991B1B),
  );

  static const FestivalThemeConfig newYear = FestivalThemeConfig(
    id: FestivalThemeId.newYear,
    name: 'New Year',
    subtitle: 'Midnight royal navy & celebration gold',
    greeting: 'Happy New Year 🎉',
    icon: Icons.celebration_rounded,
    androidAlias: 'LauncherNewYear',
    iconAssetPath: 'assets/images/themes/new_year.png',
    primary: Color(0xFF1E3A8A),
    primaryDark: Color(0xFF0B1536),
    primaryMedium: Color(0xFF1D4ED8),
    primaryLight: Color(0xFFEFF6FF),
    accent: Color(0xFFD97706),
    accentLight: Color(0xFFFEF3C7),
    surfaceTint: Color(0xFFD7E0F2),
    splashInner: Color(0xFF1E2F6B),
    splashOuter: Color(0xFF070E24),
    loginBg: Color(0xFF070E24),
    loginCard: Color(0xFF13224A),
    loginBorder: Color(0xFF2E4791),
  );

  static const FestivalThemeConfig eid = FestivalThemeConfig(
    id: FestivalThemeId.eid,
    name: 'Eid',
    subtitle: 'Emerald teal & crescent gold',
    greeting: 'Eid Mubarak 🌙',
    icon: Icons.nights_stay_rounded,
    androidAlias: 'LauncherEid',
    iconAssetPath: 'assets/images/themes/eid.png',
    primary: Color(0xFF0F766E),
    primaryDark: Color(0xFF063B3A),
    primaryMedium: Color(0xFF0B5D56),
    primaryLight: Color(0xFFF0FDFA),
    accent: Color(0xFFD97706),
    accentLight: Color(0xFFFEF3C7),
    surfaceTint: Color(0xFFCEE8E4),
    splashInner: Color(0xFF0B5D56),
    splashOuter: Color(0xFF032322),
    loginBg: Color(0xFF032322),
    loginCard: Color(0xFF093E3C),
    loginBorder: Color(0xFF115E59),
  );

  static const FestivalThemeConfig independenceDay = FestivalThemeConfig(
    id: FestivalThemeId.independenceDay,
    name: 'Independence Day',
    subtitle: 'Chakra navy, saffron & India green',
    greeting: 'Happy Independence Day 🇮🇳',
    icon: Icons.flag_rounded,
    androidAlias: 'LauncherIndependenceDay',
    iconAssetPath: 'assets/images/themes/independence_day.png',
    primary: Color(0xFF1E3A8A),
    primaryDark: Color(0xFF0D1F4B),
    primaryMedium: Color(0xFF138808),
    primaryLight: Color(0xFFFFF7ED),
    accent: Color(0xFFEA580C),
    accentLight: Color(0xFFFFEDD5),
    surfaceTint: Color(0xFFDFE6F2),
    splashInner: Color(0xFF1A326E),
    splashOuter: Color(0xFF081433),
    loginBg: Color(0xFF081433),
    loginCard: Color(0xFF13265A),
    loginBorder: Color(0xFFEA580C),
  );

  static const List<FestivalThemeConfig> all = [
    defaultConfig,
    diwali,
    pongal,
    christmas,
    newYear,
    eid,
    independenceDay,
  ];

  static FestivalThemeConfig byId(FestivalThemeId id) {
    return all.firstWhere(
      (t) => t.id == id,
      orElse: () => defaultConfig,
    );
  }

  static FestivalThemeConfig byKey(String? key) {
    return byId(FestivalThemeId.fromKey(key));
  }
}
