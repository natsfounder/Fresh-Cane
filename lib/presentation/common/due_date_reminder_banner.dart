import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/due_reminder_service.dart';

/// Compact, non-blocking warning strip + repeating 3-hour popup tooltip shown
/// to Admin, Cashier (Biller), and Server when Master SuperAdmin enables the
/// Monthly Payment Due Date Reminder.
class DueDateReminderBanner extends ConsumerStatefulWidget {
  const DueDateReminderBanner({super.key});

  @override
  ConsumerState<DueDateReminderBanner> createState() =>
      _DueDateReminderBannerState();
}

class _DueDateReminderBannerState extends ConsumerState<DueDateReminderBanner>
    with WidgetsBindingObserver {
  static const Duration _repeatInterval = Duration(hours: 3);
  static const String _prefLastShownKey = 'fresh_cane_due_popup_last_shown_ms';
  static const String _prefLastSigKey = 'fresh_cane_due_popup_last_sig';

  Timer? _repeatTimer;
  Timer? _retryTimer;
  bool _isDialogOpen = false;
  bool _isEvaluating = false;
  bool _clearedForDisabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _evaluatePopup(ref.read(paymentDueReminderProvider));
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _repeatTimer?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _evaluatePopup(ref.read(paymentDueReminderProvider));
    }
  }

  String _signatureFor(PaymentDueReminder reminder) {
    final billDate = reminder.billGeneratedDate?.toIso8601String() ?? '';
    final lastDate = reminder.lastDate?.toIso8601String() ?? '';
    final amount = reminder.amount?.toStringAsFixed(2) ?? '';
    return '${reminder.enabled}|$billDate|$lastDate|$amount';
  }

  Future<void> _clearSavedPopupState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefLastShownKey);
      await prefs.remove(_prefLastSigKey);
    } catch (_) {}
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 15), () {
      if (!mounted) return;
      _evaluatePopup(ref.read(paymentDueReminderProvider));
    });
  }

  void _scheduleNextCheck(Duration delay) {
    _repeatTimer?.cancel();
    final safeDelay = delay.isNegative ? Duration.zero : delay;
    _repeatTimer = Timer(safeDelay, () {
      if (!mounted) return;
      _evaluatePopup(ref.read(paymentDueReminderProvider));
    });
  }

  Future<void> _evaluatePopup(PaymentDueReminder reminder) async {
    if (!mounted || _isEvaluating) return;
    _isEvaluating = true;

    try {
      if (!reminder.shouldShowBanner) {
        _repeatTimer?.cancel();
        _retryTimer?.cancel();
        if (!_clearedForDisabled) {
          _clearedForDisabled = true;
          await _clearSavedPopupState();
        }
        return;
      }

      _clearedForDisabled = false;
      final sig = _signatureFor(reminder);
      final prefs = await SharedPreferences.getInstance();
      final lastSig = prefs.getString(_prefLastSigKey);
      final lastShownMs = prefs.getInt(_prefLastShownKey);
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      final isNewReminder = lastSig != sig || lastShownMs == null;
      final elapsed = lastShownMs != null
          ? Duration(milliseconds: (nowMs - lastShownMs).clamp(0, 1 << 31))
          : _repeatInterval;
      final isDueNow = isNewReminder || elapsed >= _repeatInterval;

      if (!isDueNow) {
        _retryTimer?.cancel();
        _scheduleNextCheck(_repeatInterval - elapsed);
        return;
      }

      if (!mounted) return;
      final route = ModalRoute.of(context);
      final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
      if (_isDialogOpen || keyboardOpen || (route != null && !route.isCurrent)) {
        _scheduleRetry();
        return;
      }

      // Persist before opening so navigating across tabs/screens won't re-pop.
      await prefs.setString(_prefLastSigKey, sig);
      await prefs.setInt(_prefLastShownKey, nowMs);

      if (!mounted) return;
      _isDialogOpen = true;
      _retryTimer?.cancel();
      _scheduleNextCheck(_repeatInterval);

      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (ctx) => _DueDateTooltipDialog(reminder: reminder),
      );
    } catch (_) {
      // Never block POS operations if SharedPreferences or dialog fails.
    } finally {
      _isDialogOpen = false;
      _isEvaluating = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PaymentDueReminder>(paymentDueReminderProvider, (prev, next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _evaluatePopup(next);
        }
      });
    });

    final reminder = ref.watch(paymentDueReminderProvider);
    if (!reminder.shouldShowBanner) {
      return const SizedBox.shrink();
    }

    final style = _DueStyle.fromReminder(reminder);
    final details = <String>[
      if (reminder.billGeneratedDate != null)
        'Bill Generated: ${reminder.formattedBillGeneratedDate}',
      'Last Date: ${reminder.formattedLastDate}',
      if (reminder.formattedAmount != null)
        'Amount: ₹${reminder.formattedAmount}',
    ].join('  •  ');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: style.bgColor,
        border: Border(
          bottom: BorderSide(color: style.borderColor, width: 1.2),
        ),
      ),
      child: Row(
        children: [
          Icon(style.icon, color: style.fgColor, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  style.headline,
                  style: TextStyle(
                    color: style.fgColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  details,
                  style: TextStyle(
                    color: style.fgColor.withValues(alpha: 0.9),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
            decoration: BoxDecoration(
              color: style.badgeBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: style.borderColor),
            ),
            child: Text(
              reminder.countdownLabel,
              style: TextStyle(
                color: style.fgColor,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DueDateTooltipDialog extends StatelessWidget {
  final PaymentDueReminder reminder;

  const _DueDateTooltipDialog({required this.reminder});

  @override
  Widget build(BuildContext context) {
    final style = _DueStyle.fromReminder(reminder);

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
              decoration: BoxDecoration(
                color: style.bgColor,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(18)),
                border: Border(
                  bottom: BorderSide(color: style.borderColor, width: 1.2),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: style.badgeBg,
                      shape: BoxShape.circle,
                      border: Border.all(color: style.borderColor),
                    ),
                    child: Icon(style.icon, color: style.fgColor, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          style.headline,
                          style: TextStyle(
                            color: style.fgColor,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: style.badgeBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: style.borderColor),
                          ),
                          child: Text(
                            reminder.countdownLabel,
                            style: TextStyle(
                              color: style.fgColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: style.fgColor),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (reminder.billGeneratedDate != null)
                    _infoRow(
                      'Bill Generated Date',
                      reminder.formattedBillGeneratedDate,
                    ),
                  _infoRow('Last Date to Pay', reminder.formattedLastDate),
                  if (reminder.formattedAmount != null)
                    _infoRow('Amount Due', '₹${reminder.formattedAmount}',
                        bold: true),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'This reminder repeats every 3 hours until the SuperAdmin turns it off.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey.shade700,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: style.fgColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'OK, Got It',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey.shade700,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 15 : 13.5,
              color: const Color(0xFF0F172A),
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _DueStyle {
  final Color bgColor;
  final Color borderColor;
  final Color fgColor;
  final Color badgeBg;
  final IconData icon;
  final String headline;

  const _DueStyle({
    required this.bgColor,
    required this.borderColor,
    required this.fgColor,
    required this.badgeBg,
    required this.icon,
    required this.headline,
  });

  factory _DueStyle.fromReminder(PaymentDueReminder reminder) {
    final isOverdue = reminder.isOverdue;
    final isUrgent = isOverdue || reminder.isDueToday || reminder.isDueVerySoon;

    if (isOverdue) {
      return const _DueStyle(
        bgColor: Color(0xFFFEF2F2),
        borderColor: Color(0xFFFCA5A5),
        fgColor: Color(0xFF991B1B),
        badgeBg: Color(0xFFFEE2E2),
        icon: Icons.error_outline_rounded,
        headline: 'Monthly Payment Overdue',
      );
    } else if (isUrgent) {
      return const _DueStyle(
        bgColor: Color(0xFFFFF7ED),
        borderColor: Color(0xFFFDBA74),
        fgColor: Color(0xFF9A3412),
        badgeBg: Color(0xFFFFEDD5),
        icon: Icons.notifications_active_rounded,
        headline: 'Payment Due Date Is Near',
      );
    } else {
      return const _DueStyle(
        bgColor: Color(0xFFFFFBEB),
        borderColor: Color(0xFFFCD34D),
        fgColor: Color(0xFF92400E),
        badgeBg: Color(0xFFFEF3C7),
        icon: Icons.schedule_rounded,
        headline: 'Upcoming Monthly Payment',
      );
    }
  }
}
