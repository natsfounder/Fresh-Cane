import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/festival_theme.dart';
import '../../../services/theme_service.dart';

/// SuperAdmin view to toggle app-wide festival themes (in-app theme, splash,
/// login branding, and safe background home-screen launcher icon).
class CustomizedThemesView extends ConsumerStatefulWidget {
  const CustomizedThemesView({super.key});

  @override
  ConsumerState<CustomizedThemesView> createState() =>
      _CustomizedThemesViewState();
}

class _CustomizedThemesViewState extends ConsumerState<CustomizedThemesView> {
  FestivalThemeId? _updatingId;

  Future<void> _handleToggle(FestivalThemeConfig config, bool enable) async {
    if (_updatingId != null) return;

    // Turning OFF a festival falls back to Default Fresh Cane.
    final targetId = enable ? config.id : FestivalThemeId.defaultTheme;
    setState(() => _updatingId = config.id);

    try {
      await ref
          .read(activeFestivalThemeProvider.notifier)
          .setActiveTheme(targetId);

      if (!mounted) return;
      final applied = FestivalThemeConfig.byId(targetId);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            applied.isDefault
                ? 'Default Fresh Cane theme active. Icon updates when app goes to background.'
                : '${applied.name} theme active! In-app colors updated now; home-screen icon updates when app goes to background.',
          ),
          backgroundColor: applied.primary,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update theme: $e'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _updatingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeTheme = ref.watch(activeFestivalThemeProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        // Active Theme Banner
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: activeTheme.primaryGradient,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: activeTheme.accent.withValues(alpha: 0.6),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  color: Colors.white,
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  activeTheme.iconAssetPath,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(
                    activeTheme.icon,
                    color: activeTheme.primary,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'CURRENTLY ACTIVE THEME',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      activeTheme.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (activeTheme.greeting.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        activeTheme.greeting,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Info note
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: activeTheme.isDefault
                ? const Color(0xFF1E293B)
                : activeTheme.loginCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: activeTheme.isDefault
                  ? const Color(0xFF334155)
                  : activeTheme.loginBorder,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: Colors.blue.shade300,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Only one theme can be ON at a time. Turning a festival ON changes in-app colors, splash screen, and login branding immediately. To avoid interrupting billing, the phone home-screen icon updates safely when the app is closed or sent to the background.',
                  style: TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            'FESTIVAL THEMES',
            style: TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
            ),
          ),
        ),

        ...FestivalThemeConfig.all.map((config) {
          final isSelected = activeTheme.id == config.id;
          final isBusy = _updatingId == config.id;

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: activeTheme.isDefault
                    ? const Color(0xFF1E293B)
                    : activeTheme.loginCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected
                      ? config.accent
                      : (activeTheme.isDefault
                          ? const Color(0xFF334155)
                          : activeTheme.loginBorder),
                  width: isSelected ? 1.8 : 1,
                ),
              ),
              child: Row(
                children: [
                  // Festival icon preview
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: config.accent.withValues(alpha: 0.6),
                        width: 1.5,
                      ),
                      color: config.primaryDark,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(
                      config.iconAssetPath,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(
                        config.icon,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Details + color swatches
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                config.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isSelected) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: config.accent.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'ACTIVE',
                                  style: TextStyle(
                                    color: config.accentLight,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          config.subtitle,
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _colorDot(config.primaryDark),
                            const SizedBox(width: 5),
                            _colorDot(config.primary),
                            const SizedBox(width: 5),
                            _colorDot(config.accent),
                            if (config.greeting.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  config.greeting,
                                  style: const TextStyle(
                                    color: Color(0xFFE2E8F0),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 8),

                  if (isBusy)
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primaryGreen,
                      ),
                    )
                  else
                    Switch(
                      value: isSelected,
                      activeThumbColor: Colors.white,
                      activeTrackColor: config.primary,
                      inactiveThumbColor: const Color(0xFF94A3B8),
                      inactiveTrackColor: const Color(0xFF0F172A),
                      onChanged: _updatingId != null
                          ? null
                          : (val) => _handleToggle(config, val),
                    ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _colorDot(Color color) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white54, width: 1),
      ),
    );
  }
}
