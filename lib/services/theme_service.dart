import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/theme/festival_theme.dart';
import 'supabase_service.dart';

/// Provider exposing the active app-wide festival theme across all screens.
final activeFestivalThemeProvider =
    NotifierProvider<FestivalThemeNotifier, FestivalThemeConfig>(() {
  return FestivalThemeNotifier();
});

class FestivalThemeNotifier extends Notifier<FestivalThemeConfig> {
  static const String _prefKey = 'fresh_cane_active_festival_theme';
  static const MethodChannel _iconChannel =
      MethodChannel('com.nats.freshcane.fresh_cane/app_icon');

  RealtimeChannel? _channel;
  bool _mounted = true;

  @override
  FestivalThemeConfig build() {
    _mounted = true;
    ref.onDispose(() {
      _mounted = false;
      _channel?.unsubscribe();
    });

    Future.microtask(() async {
      await _loadCachedTheme();
      await fetchActiveTheme();
      _subscribeToThemeChanges();
    });

    return FestivalThemeConfig.defaultConfig;
  }

  Future<void> _loadCachedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedKey = prefs.getString(_prefKey);
      if (!_mounted || cachedKey == null || cachedKey.isEmpty) return;
      final config = FestivalThemeConfig.byKey(cachedKey);
      state = config;
    } catch (e) {
      debugPrint('[FestivalTheme] Error loading cached theme: $e');
    }
  }

  Future<void> _persistAndQueueIcon(FestivalThemeConfig config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, config.id.key);
    } catch (_) {}

    // Queue Android home-screen icon switch safely for next background transition (onStop)
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _iconChannel.invokeMethod('setPendingAppIcon', {
          'alias': config.androidAlias,
        });
      } catch (e) {
        debugPrint('[FestivalTheme] Could not queue launcher icon: $e');
      }
    }
  }

  /// Fetches the authoritative active theme from Supabase.
  Future<FestivalThemeConfig> fetchActiveTheme() async {
    try {
      final res = await SupabaseService.client.rpc('get_active_app_theme');
      final config = FestivalThemeConfig.byKey(res?.toString());
      if (!_mounted) return config;
      state = config;
      await _persistAndQueueIcon(config);
      return config;
    } catch (e) {
      debugPrint('[FestivalTheme] Error fetching active theme: $e');
      return state;
    }
  }

  /// Subscribes to live theme updates on store_settings so all phones update instantly.
  void _subscribeToThemeChanges() {
    try {
      _channel?.unsubscribe();
      _channel = SupabaseService.client
          .channel('app_festival_theme_sync')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'store_settings',
            callback: (payload) async {
              final raw = payload.newRecord['active_theme']?.toString();
              if (raw == null || !_mounted) return;
              final next = FestivalThemeConfig.byKey(raw);
              if (next.id != state.id) {
                state = next;
                await _persistAndQueueIcon(next);
              }
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('[FestivalTheme] Realtime theme subscription error: $e');
    }
  }

  /// Master SuperAdmin action: persists active festival theme in Supabase and updates state.
  Future<void> setActiveTheme(FestivalThemeId id) async {
    final res = await SupabaseService.client.rpc(
      'set_active_app_theme',
      params: {'p_theme': id.key},
    );
    final updated = FestivalThemeConfig.byKey(res?.toString() ?? id.key);
    if (_mounted) {
      state = updated;
    }
    await _persistAndQueueIcon(updated);
  }
}
