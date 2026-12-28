import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'presentation/common/festival_idle_overlay.dart';
import 'routing/app_router.dart';
import 'services/supabase_service.dart';
import 'services/theme_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize remote Supabase backend integration
  await SupabaseService.initialize();

  runApp(
    const ProviderScope(
      child: FreshCaneApp(),
    ),
  );
}

/// Root widget for Fresh Cane POS Application.
class FreshCaneApp extends ConsumerWidget {
  const FreshCaneApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTheme = ref.watch(activeFestivalThemeProvider);

    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildTheme(activeTheme),
      initialRoute: AppRouter.splash,
      onGenerateRoute: AppRouter.onGenerateRoute,
      builder: (context, child) {
        return FestivalIdleOverlay(
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
