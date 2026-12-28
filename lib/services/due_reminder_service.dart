import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_service.dart';

/// Non-blocking monthly payment due date reminder configured by Master SuperAdmin.
@immutable
class PaymentDueReminder {
  final bool enabled;
  final DateTime? billGeneratedDate;
  final DateTime? lastDate;
  final double? amount;

  const PaymentDueReminder({
    this.enabled = false,
    this.billGeneratedDate,
    this.lastDate,
    this.amount,
  });

  static const PaymentDueReminder empty = PaymentDueReminder();

  bool get shouldShowBanner => enabled && lastDate != null;

  /// Days remaining from today (local calendar day) until [lastDate].
  /// Negative means overdue.
  int? get daysRemaining {
    if (lastDate == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(lastDate!.year, lastDate!.month, lastDate!.day);
    return due.difference(today).inDays;
  }

  bool get isOverdue => (daysRemaining ?? 1) < 0;

  bool get isDueToday => daysRemaining == 0;

  bool get isDueVerySoon {
    final days = daysRemaining;
    return days != null && days >= 0 && days <= 3;
  }

  String get formattedBillGeneratedDate => billGeneratedDate != null
      ? DateFormat('dd MMM yyyy').format(billGeneratedDate!)
      : '-';

  String get formattedLastDate =>
      lastDate != null ? DateFormat('dd MMM yyyy').format(lastDate!) : '-';

  String? get formattedAmount => amount != null && amount! > 0
      ? NumberFormat('#,##0.00', 'en_IN').format(amount)
      : null;

  String get countdownLabel {
    final days = daysRemaining;
    if (days == null) return '';
    if (days < 0) {
      final overdueDays = days.abs();
      return overdueDays == 1
          ? 'Overdue by 1 day'
          : 'Overdue by $overdueDays days';
    }
    if (days == 0) return 'Due Today!';
    if (days == 1) return 'Due Tomorrow (1 day left)';
    return '$days days left';
  }

  factory PaymentDueReminder.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic raw) {
      if (raw == null) return null;
      final s = raw.toString().trim();
      if (s.isEmpty) return null;
      final dt = DateTime.tryParse(s);
      return dt != null ? DateTime(dt.year, dt.month, dt.day) : null;
    }

    double? parseDouble(dynamic raw) {
      if (raw == null) return null;
      return double.tryParse(raw.toString());
    }

    return PaymentDueReminder(
      enabled: json['enabled'] == true || json['is_due_reminder_enabled'] == true,
      billGeneratedDate:
          parseDate(json['bill_generated_date'] ?? json['due_bill_generated_date']),
      lastDate: parseDate(json['last_date'] ?? json['due_last_date']),
      amount: parseDouble(json['amount'] ?? json['due_amount']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'enabled': enabled,
      'bill_generated_date': billGeneratedDate != null
          ? DateFormat('yyyy-MM-dd').format(billGeneratedDate!)
          : null,
      'last_date': lastDate != null
          ? DateFormat('yyyy-MM-dd').format(lastDate!)
          : null,
      'amount': amount,
    };
  }
}

/// Real-time provider for the Monthly Payment Due Date Reminder.
final paymentDueReminderProvider =
    NotifierProvider<PaymentDueReminderNotifier, PaymentDueReminder>(() {
  return PaymentDueReminderNotifier();
});

class PaymentDueReminderNotifier extends Notifier<PaymentDueReminder> {
  static const String _prefKey = 'fresh_cane_payment_due_reminder';
  RealtimeChannel? _channel;
  bool _mounted = true;

  @override
  PaymentDueReminder build() {
    _mounted = true;
    ref.onDispose(() {
      _mounted = false;
      _channel?.unsubscribe();
    });

    Future.microtask(() async {
      await _loadCached();
      await fetchReminder();
      _subscribeToUpdates();
    });

    return PaymentDueReminder.empty;
  }

  Future<void> _loadCached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (!_mounted || raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      state = PaymentDueReminder.fromJson(decoded);
    } catch (_) {}
  }

  Future<void> _saveCached(PaymentDueReminder reminder) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, jsonEncode(reminder.toJson()));
    } catch (_) {}
  }

  Future<PaymentDueReminder> fetchReminder() async {
    try {
      final res = await SupabaseService.client.rpc('get_payment_due_reminder');
      if (res is Map) {
        final reminder =
            PaymentDueReminder.fromJson(Map<String, dynamic>.from(res));
        if (_mounted) {
          state = reminder;
        }
        await _saveCached(reminder);
        return reminder;
      }
      return state;
    } catch (e) {
      debugPrint('[PaymentDueReminder] Error fetching reminder: $e');
      return state;
    }
  }

  void _subscribeToUpdates() {
    try {
      _channel?.unsubscribe();
      _channel = SupabaseService.client
          .channel('payment_due_reminder_sync')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'store_settings',
            callback: (payload) async {
              final rec = payload.newRecord;
              if (!_mounted || !rec.containsKey('is_due_reminder_enabled')) {
                return;
              }
              final next = PaymentDueReminder.fromJson(
                Map<String, dynamic>.from(rec),
              );
              state = next;
              await _saveCached(next);
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('[PaymentDueReminder] Realtime subscription error: $e');
    }
  }

  /// Master SuperAdmin action: saves & enables/disables the due date reminder.
  Future<PaymentDueReminder> saveReminder({
    required bool enabled,
    DateTime? billGeneratedDate,
    DateTime? lastDate,
    double? amount,
  }) async {
    final res = await SupabaseService.client.rpc(
      'set_payment_due_reminder',
      params: {
        'p_enabled': enabled,
        'p_bill_generated_date': billGeneratedDate != null
            ? DateFormat('yyyy-MM-dd').format(billGeneratedDate)
            : null,
        'p_last_date':
            lastDate != null ? DateFormat('yyyy-MM-dd').format(lastDate) : null,
        'p_amount': amount,
      },
    );

    final updated = res is Map
        ? PaymentDueReminder.fromJson(Map<String, dynamic>.from(res))
        : PaymentDueReminder(
            enabled: enabled,
            billGeneratedDate: billGeneratedDate,
            lastDate: lastDate,
            amount: amount,
          );

    if (_mounted) {
      state = updated;
    }
    await _saveCached(updated);
    return updated;
  }
}
