import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/subscription_payment_model.dart';
import '../../../services/due_reminder_service.dart';
import '../../../services/subscription_payment_service.dart';
import '../../../services/theme_service.dart';

/// SuperAdmin view for recording, viewing, editing, deleting, and sharing
/// monthly software payment receipts.
class MonthlyPaymentView extends ConsumerStatefulWidget {
  const MonthlyPaymentView({super.key});

  @override
  ConsumerState<MonthlyPaymentView> createState() => _MonthlyPaymentViewState();
}

class _MonthlyPaymentViewState extends ConsumerState<MonthlyPaymentView> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'all'; // all, paid, partial, pending
  bool _isBusy = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<SubscriptionPayment> _applyFilters(List<SubscriptionPayment> list) {
    return list.where((p) {
      if (_statusFilter != 'all' && p.status != _statusFilter) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matches = p.receiptNumber.toLowerCase().contains(q) ||
            p.billingMonthLabel.toLowerCase().contains(q) ||
            p.senderName.toLowerCase().contains(q) ||
            p.receiverName.toLowerCase().contains(q) ||
            p.formattedDate.toLowerCase().contains(q) ||
            p.paymentDay.toLowerCase().contains(q) ||
            p.paymentMethodLabel.toLowerCase().contains(q) ||
            (p.referenceNumber?.toLowerCase().contains(q) ?? false) ||
            (p.notes?.toLowerCase().contains(q) ?? false);
        if (!matches) return false;
      }
      return true;
    }).toList();
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : AppColors.primaryGreen,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openPaymentForm({SubscriptionPayment? existing}) async {
    final saved = await showDialog<SubscriptionPayment>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _PaymentFormDialog(existing: existing),
    );

    if (saved == null || !mounted) return;

    _showSnack(
      existing == null
          ? 'Receipt ${saved.receiptNumber} saved.'
          : 'Receipt ${saved.receiptNumber} updated.',
    );

    if (existing == null && mounted) {
      await _showReceiptPreview(saved);
    }
  }

  Future<void> _showReceiptPreview(SubscriptionPayment payment) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _ReceiptPreviewDialog(
        payment: payment,
        onShare: () => _handleShare(payment),
        onDownload: () => _handleDownload(payment),
        onPrint: () => _handlePrint(payment),
      ),
    );
  }

  Future<void> _handleShare(SubscriptionPayment payment) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await SubscriptionPaymentService.shareReceiptPdf(payment);
    } catch (e) {
      _showSnack('Could not share receipt PDF: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleDownload(SubscriptionPayment payment) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final path = await SubscriptionPaymentService.downloadReceiptPdf(payment);
      _showSnack('Receipt PDF saved: $path');
    } catch (e) {
      _showSnack('Could not download receipt PDF: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handlePrint(SubscriptionPayment payment) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await SubscriptionPaymentService.printReceiptPdf(payment);
    } catch (e) {
      _showSnack('Could not open print preview: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _confirmDelete(SubscriptionPayment payment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete Payment Receipt?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Are you sure you want to delete ${payment.receiptNumber} (${payment.billingMonthLabel} • ₹${payment.formattedAmount})?\nThis cannot be undone.',
          style: const TextStyle(color: Color(0xFFCBD5E1), height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF94A3B8))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(subscriptionPaymentsProvider.notifier).removePayment(payment.id);
      _showSnack('Receipt ${payment.receiptNumber} deleted.');
    } catch (e) {
      _showSnack('Failed to delete receipt: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final paymentsAsync = ref.watch(subscriptionPaymentsProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isBusy ? null : () => _openPaymentForm(),
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Add Payment',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: paymentsAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.primaryGreen),
        ),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.red.shade400.withValues(alpha: 0.4)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline_rounded, color: Colors.red.shade300, size: 42),
                    const SizedBox(height: 12),
                    const Text(
                      'Could not load monthly payments',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$err',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () =>
                          ref.read(subscriptionPaymentsProvider.notifier).refresh(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        data: (allPayments) {
          final filtered = _applyFilters(allPayments);

          final totalReceived = allPayments
              .where((p) => p.status != 'pending')
              .fold<double>(0.0, (sum, p) => sum + p.amount);
          final latestPaid = allPayments
              .where((p) => p.status == 'paid')
              .fold<SubscriptionPayment?>(null, (latest, p) {
            if (latest == null) return p;
            final currKey = p.billingYear * 100 + p.billingMonth;
            final latestKey = latest.billingYear * 100 + latest.billingMonth;
            return currKey > latestKey ? p : latest;
          });

          return RefreshIndicator(
            color: AppColors.primaryGreen,
            onRefresh: () async {
              await Future.wait([
                ref.read(subscriptionPaymentsProvider.notifier).refresh(),
                ref.read(paymentDueReminderProvider.notifier).fetchReminder(),
              ]);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                // Due Date Reminder Control Card
                const _DueDateReminderCard(),
                const SizedBox(height: 16),

                // Summary Cards
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _SummaryTile(
                      label: 'TOTAL RECEIVED',
                      value:
                          '₹${NumberFormat('#,##0.00', 'en_IN').format(totalReceived)}',
                      icon: Icons.account_balance_wallet_rounded,
                      accent: const Color(0xFF34D399),
                    ),
                    _SummaryTile(
                      label: 'TOTAL RECEIPTS',
                      value: '${allPayments.length}',
                      icon: Icons.receipt_long_rounded,
                      accent: const Color(0xFF60A5FA),
                    ),
                    _SummaryTile(
                      label: 'LAST PAID MONTH',
                      value: latestPaid?.billingMonthLabel ?? 'None yet',
                      icon: Icons.calendar_month_rounded,
                      accent: const Color(0xFFFBBF24),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Search & Status Filter
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF334155)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _searchController,
                        style: const TextStyle(color: Colors.white, fontSize: 13.5),
                        onChanged: (v) =>
                            setState(() => _searchQuery = v.trim()),
                        decoration: InputDecoration(
                          hintText:
                              'Search by receipt no, month, sender, receiver, reference...',
                          hintStyle: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: Color(0xFF94A3B8),
                            size: 20,
                          ),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    color: Color(0xFF94A3B8),
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: const Color(0xFF0F172A),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                const BorderSide(color: Color(0xFF334155)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                const BorderSide(color: Color(0xFF334155)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                              color: AppColors.primaryGreen,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _filterChip('all', 'All'),
                          _filterChip('paid', 'Paid'),
                          _filterChip('partial', 'Partial'),
                          _filterChip('pending', 'Pending'),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Empty State
                if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 40,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF334155)),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.receipt_outlined,
                          size: 52,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          allPayments.isEmpty
                              ? 'No payment receipts recorded yet'
                              : 'No receipts match your filter',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          allPayments.isEmpty
                              ? 'Tap "Add Payment" below to create your first monthly payment receipt.'
                              : 'Try clearing the search text or changing the status filter.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...filtered.map(
                    (payment) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _PaymentCard(
                        payment: payment,
                        busy: _isBusy,
                        onView: () => _showReceiptPreview(payment),
                        onShare: () => _handleShare(payment),
                        onDownload: () => _handleDownload(payment),
                        onEdit: () => _openPaymentForm(existing: payment),
                        onDelete: () => _confirmDelete(payment),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _filterChip(String value, String label) {
    final selected = _statusFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _statusFilter = value),
      selectedColor: AppColors.primaryGreen,
      backgroundColor: const Color(0xFF0F172A),
      labelStyle: TextStyle(
        color: selected ? Colors.white : const Color(0xFFCBD5E1),
        fontWeight: FontWeight.w600,
        fontSize: 12,
      ),
      side: BorderSide(
        color: selected ? AppColors.primaryGreen : const Color(0xFF334155),
      ),
      showCheckmark: false,
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  const _SummaryTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 720;
    return SizedBox(
      width: isWide ? 220 : double.infinity,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF334155)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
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
}

class _PaymentCard extends StatelessWidget {
  final SubscriptionPayment payment;
  final bool busy;
  final VoidCallback onView;
  final VoidCallback onShare;
  final VoidCallback onDownload;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _PaymentCard({
    required this.payment,
    required this.busy,
    required this.onView,
    required this.onShare,
    required this.onDownload,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final (badgeBg, badgeFg) = _statusColors(payment.status);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Receipt No + Status + Amount
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          payment.receiptNumber,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            payment.statusBadgeLabel,
                            style: TextStyle(
                              color: badgeFg,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      payment.billingMonthLabel,
                      style: const TextStyle(
                        color: Color(0xFF6EE7B7),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '₹${payment.formattedAmount}',
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),
          const Divider(color: Color(0xFF334155), height: 1),
          const SizedBox(height: 12),

          // Metadata Rows
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _metaItem(
                Icons.calendar_today_rounded,
                '${payment.formattedDate} (${payment.paymentDay})',
              ),
              _metaItem(Icons.access_time_rounded, payment.paymentTime),
              _metaItem(Icons.payment_rounded, payment.paymentMethodLabel),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.swap_horiz_rounded,
                size: 16,
                color: Color(0xFF94A3B8),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: RichText(
                  text: TextSpan(
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFFCBD5E1)),
                    children: [
                      const TextSpan(
                        text: 'From: ',
                        style: TextStyle(color: Color(0xFF94A3B8)),
                      ),
                      TextSpan(
                        text: payment.senderName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const TextSpan(
                        text: '   →   To: ',
                        style: TextStyle(color: Color(0xFF94A3B8)),
                      ),
                      TextSpan(
                        text: payment.receiverName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (payment.referenceNumber != null &&
              payment.referenceNumber!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            _metaItem(
              Icons.tag_rounded,
              'Ref: ${payment.referenceNumber!.trim()}',
            ),
          ],
          if (payment.notes != null && payment.notes!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              payment.notes!.trim(),
              style: const TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],

          const SizedBox(height: 12),
          const Divider(color: Color(0xFF334155), height: 1),
          const SizedBox(height: 8),

          // Actions
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _actionBtn(
                icon: Icons.receipt_long_rounded,
                label: 'Receipt',
                color: const Color(0xFF60A5FA),
                onTap: busy ? null : onView,
              ),
              _actionBtn(
                icon: Icons.share_rounded,
                label: 'Share PDF',
                color: const Color(0xFF34D399),
                onTap: busy ? null : onShare,
              ),
              _actionBtn(
                icon: Icons.download_rounded,
                label: 'Download',
                color: const Color(0xFFFBBF24),
                onTap: busy ? null : onDownload,
              ),
              _actionBtn(
                icon: Icons.edit_outlined,
                label: 'Edit',
                color: const Color(0xFFCBD5E1),
                onTap: busy ? null : onEdit,
              ),
              _actionBtn(
                icon: Icons.delete_outline_rounded,
                label: 'Delete',
                color: const Color(0xFFF87171),
                onTap: busy ? null : onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metaItem(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: const Color(0xFF94A3B8)),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _actionBtn({
    required IconData icon,
    required String label,
    required Color color,
    VoidCallback? onTap,
  }) {
    return TextButton.icon(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: color.withValues(alpha: 0.25)),
        ),
      ),
      icon: Icon(icon, size: 15),
      label: Text(
        label,
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}

(Color, Color) _statusColors(String status) {
  switch (status) {
    case 'paid':
      return (const Color(0xFF064E3B), const Color(0xFF6EE7B7));
    case 'partial':
      return (const Color(0xFF78350F), const Color(0xFFFCD34D));
    default:
      return (const Color(0xFF7F1D1D), const Color(0xFFFCA5A5));
  }
}

// =============================================================================
// ADD / EDIT PAYMENT FORM DIALOG
// =============================================================================

class _PaymentFormDialog extends ConsumerStatefulWidget {
  final SubscriptionPayment? existing;

  const _PaymentFormDialog({this.existing});

  @override
  ConsumerState<_PaymentFormDialog> createState() => _PaymentFormDialogState();
}

class _PaymentFormDialogState extends ConsumerState<_PaymentFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  late int _billingMonth;
  late int _billingYear;
  late String _paymentMethod;
  late String _status;

  late final TextEditingController _senderController;
  late final TextEditingController _receiverController;
  late final TextEditingController _amountController;
  late final TextEditingController _referenceController;
  late final TextEditingController _notesController;

  bool _isSaving = false;
  String? _errorText;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final now = DateTime.now();

    if (e != null) {
      _selectedDate = e.paymentDate;
      _selectedTime = TimeOfDay(hour: e.paidAt.hour, minute: e.paidAt.minute);
      _billingMonth = e.billingMonth;
      _billingYear = e.billingYear;
      _paymentMethod = e.paymentMethod;
      _status = e.status;
      _senderController = TextEditingController(text: e.senderName);
      _receiverController = TextEditingController(text: e.receiverName);
      _amountController = TextEditingController(
        text: e.amount % 1 == 0
            ? e.amount.toStringAsFixed(0)
            : e.amount.toStringAsFixed(2),
      );
      _referenceController =
          TextEditingController(text: e.referenceNumber ?? '');
      _notesController = TextEditingController(text: e.notes ?? '');
    } else {
      _selectedDate = DateTime(now.year, now.month, now.day);
      _selectedTime = TimeOfDay.fromDateTime(now);
      _billingMonth = now.month;
      _billingYear = now.year;
      _paymentMethod = 'upi';
      _status = 'paid';
      // Intentionally blank each time as requested
      _senderController = TextEditingController();
      _receiverController = TextEditingController();
      _amountController = TextEditingController();
      _referenceController = TextEditingController();
      _notesController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _senderController.dispose();
    _receiverController.dispose();
    _amountController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String get _dayName => DateFormat('EEEE').format(_selectedDate);

  String _formatTimeOfDay(TimeOfDay tod) {
    final dt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      tod.hour,
      tod.minute,
    );
    return DateFormat('hh:mm a').format(dt);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) {
      setState(() {
        _selectedTime = picked;
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final amount = double.tryParse(_amountController.text.trim()) ?? 0.0;
    final paidAt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );

    final record = SubscriptionPayment(
      id: widget.existing?.id ?? '',
      receiptNumber: widget.existing?.receiptNumber ?? '',
      paymentDate: _selectedDate,
      paymentDay: _dayName,
      paymentTime: _formatTimeOfDay(_selectedTime),
      paidAt: paidAt,
      billingMonth: _billingMonth,
      billingYear: _billingYear,
      senderName: _senderController.text.trim(),
      receiverName: _receiverController.text.trim(),
      amount: amount,
      paymentMethod: _paymentMethod,
      referenceNumber: _referenceController.text.trim().isEmpty
          ? null
          : _referenceController.text.trim(),
      status: _status,
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
    );

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final notifier = ref.read(subscriptionPaymentsProvider.notifier);
      final saved = _isEditing
          ? await notifier.editPayment(record)
          : await notifier.addPayment(record);
      if (mounted) {
        Navigator.pop(context, saved);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorText = 'Failed to save payment receipt: $e';
          _isSaving = false;
        });
      }
    }
  }

  InputDecoration _inputDecoration(String label, {String? hint, IconData? icon}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
      hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
      prefixIcon: icon != null
          ? Icon(icon, color: const Color(0xFF94A3B8), size: 19)
          : null,
      filled: true,
      fillColor: const Color(0xFF0F172A),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF334155)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF334155)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.primaryGreen, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentYear = DateTime.now().year;
    final years = <int>[
      for (int y = currentYear - 3; y <= currentYear + 3; y++) y,
    ];
    if (!years.contains(_billingYear)) {
      years.add(_billingYear);
      years.sort();
    }

    return Dialog(
      backgroundColor: const Color(0xFF1E293B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Title bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.receipt_long_rounded,
                      color: Color(0xFF34D399),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEditing
                              ? 'Edit Payment Receipt'
                              : 'Add Monthly Payment',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _isEditing
                              ? 'Receipt No: ${widget.existing!.receiptNumber}'
                              : 'Receipt number will be generated automatically',
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF94A3B8)),
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(color: Color(0xFF334155), height: 1),

            // Form body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_errorText != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.red.shade900.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.red.shade400),
                          ),
                          child: Text(
                            _errorText!,
                            style: const TextStyle(
                              color: Color(0xFFFECACA),
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Date + Day (auto-filled)
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: InkWell(
                              onTap: _pickDate,
                              borderRadius: BorderRadius.circular(10),
                              child: InputDecorator(
                                decoration: _inputDecoration(
                                  'Date *',
                                  icon: Icons.calendar_today_rounded,
                                ),
                                child: Text(
                                  DateFormat('dd MMM yyyy').format(_selectedDate),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: InputDecorator(
                              decoration: _inputDecoration('Day'),
                              child: Text(
                                _dayName,
                                style: const TextStyle(
                                  color: Color(0xFF6EE7B7),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Time
                      InkWell(
                        onTap: _pickTime,
                        borderRadius: BorderRadius.circular(10),
                        child: InputDecorator(
                          decoration: _inputDecoration(
                            'Time *',
                            icon: Icons.access_time_rounded,
                          ),
                          child: Text(
                            _formatTimeOfDay(_selectedTime),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Billing Month + Year
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: DropdownButtonFormField<int>(
                              initialValue: _billingMonth,
                              dropdownColor: const Color(0xFF0F172A),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                              decoration: _inputDecoration(
                                'Billing Month *',
                                icon: Icons.date_range_rounded,
                              ),
                              items: List.generate(12, (i) {
                                final m = i + 1;
                                return DropdownMenuItem(
                                  value: m,
                                  child: Text(
                                    DateFormat('MMMM').format(DateTime(2026, m, 1)),
                                  ),
                                );
                              }),
                              onChanged: (v) {
                                if (v != null) setState(() => _billingMonth = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<int>(
                              initialValue: _billingYear,
                              dropdownColor: const Color(0xFF0F172A),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                              decoration: _inputDecoration('Year *'),
                              items: years
                                  .map(
                                    (y) => DropdownMenuItem(
                                      value: y,
                                      child: Text('$y'),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _billingYear = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Sender
                      TextFormField(
                        controller: _senderController,
                        style: const TextStyle(color: Colors.white),
                        textCapitalization: TextCapitalization.words,
                        decoration: _inputDecoration(
                          'Sender Name *',
                          hint: 'Person / store making payment',
                          icon: Icons.person_outline_rounded,
                        ),
                        validator: (v) =>
                            v == null || v.trim().isEmpty
                                ? 'Please enter sender name'
                                : null,
                      ),
                      const SizedBox(height: 14),

                      // Receiver
                      TextFormField(
                        controller: _receiverController,
                        style: const TextStyle(color: Colors.white),
                        textCapitalization: TextCapitalization.words,
                        decoration: _inputDecoration(
                          'Receiver Name *',
                          hint: 'Person / company receiving payment',
                          icon: Icons.person_rounded,
                        ),
                        validator: (v) =>
                            v == null || v.trim().isEmpty
                                ? 'Please enter receiver name'
                                : null,
                      ),
                      const SizedBox(height: 14),

                      // Amount
                      TextFormField(
                        controller: _amountController,
                        style: const TextStyle(
                          color: Color(0xFF34D399),
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d+\.?\d{0,2}'),
                          ),
                        ],
                        decoration: _inputDecoration(
                          'Amount (₹) *',
                          hint: 'Enter amount received',
                          icon: Icons.currency_rupee_rounded,
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Please enter amount';
                          }
                          final parsed = double.tryParse(v.trim());
                          if (parsed == null || parsed <= 0) {
                            return 'Enter a valid amount greater than 0';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),

                      // Payment Mode + Status
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _paymentMethod,
                              dropdownColor: const Color(0xFF0F172A),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                              ),
                              isExpanded: true,
                              decoration: _inputDecoration('Payment Mode *'),
                              items: SubscriptionPayment.methodOptions
                                  .map(
                                    (opt) => DropdownMenuItem(
                                      value: opt['value']!,
                                      child: Text(
                                        opt['label']!,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _paymentMethod = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _status,
                              dropdownColor: const Color(0xFF0F172A),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                              ),
                              decoration: _inputDecoration('Status *'),
                              items: SubscriptionPayment.statusOptions
                                  .map(
                                    (opt) => DropdownMenuItem(
                                      value: opt['value']!,
                                      child: Text(opt['label']!),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _status = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Reference / Transaction ID
                      TextFormField(
                        controller: _referenceController,
                        style: const TextStyle(color: Colors.white),
                        decoration: _inputDecoration(
                          'Reference / Transaction ID (Optional)',
                          hint: 'UPI Ref / UTR / Cheque No.',
                          icon: Icons.tag_rounded,
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Notes
                      TextFormField(
                        controller: _notesController,
                        style: const TextStyle(color: Colors.white),
                        maxLines: 2,
                        decoration: _inputDecoration(
                          'Notes / Remarks (Optional)',
                          hint: 'e.g., Monthly software maintenance fee',
                          icon: Icons.notes_rounded,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const Divider(color: Color(0xFF334155), height: 1),
            // Footer buttons
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: Color(0xFF94A3B8)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      _isSaving
                          ? 'Saving...'
                          : (_isEditing ? 'Update Receipt' : 'Save Receipt'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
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
}

// =============================================================================
// FORMAL RECEIPT PREVIEW DIALOG
// =============================================================================

class _ReceiptPreviewDialog extends StatelessWidget {
  final SubscriptionPayment payment;
  final VoidCallback onShare;
  final VoidCallback onDownload;
  final VoidCallback onPrint;

  const _ReceiptPreviewDialog({
    required this.payment,
    required this.onShare,
    required this.onDownload,
    required this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    final (badgeBg, badgeFg) = _statusColors(payment.status);

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Brand header
              Container(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 18),
                decoration: const BoxDecoration(
                  color: Color(0xFF0F2E1E),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'FRESH CANE POS',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'Monthly Software Payment Receipt',
                            style: TextStyle(
                              color: Color(0xFFBBF7D0),
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              payment.statusBadgeLabel,
                              style: TextStyle(
                                color: badgeFg,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Amount box
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'AMOUNT RECEIVED',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF64748B),
                                  letterSpacing: 0.6,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                payment.billingMonthLabel,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF0F2E1E),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '₹${payment.formattedAmount}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF15803D),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Details list
                    _receiptRow('Receipt No', payment.receiptNumber, bold: true),
                    _receiptRow('Date', payment.formattedDate),
                    _receiptRow('Day', payment.paymentDay),
                    _receiptRow('Time', payment.paymentTime),
                    _receiptRow('Billing Month', payment.billingMonthLabel),
                    _receiptRow('Sender', payment.senderName, bold: true),
                    _receiptRow('Receiver', payment.receiverName, bold: true),
                    _receiptRow('Payment Mode', payment.paymentMethodLabel),
                    if (payment.referenceNumber != null &&
                        payment.referenceNumber!.trim().isNotEmpty)
                      _receiptRow(
                        'Reference ID',
                        payment.referenceNumber!.trim(),
                      ),
                    _receiptRow('Status', payment.statusBadgeLabel),
                    if (payment.notes != null &&
                        payment.notes!.trim().isNotEmpty)
                      _receiptRow('Notes', payment.notes!.trim()),

                    const SizedBox(height: 16),
                    const Divider(color: Color(0xFFCBD5E1)),
                    const SizedBox(height: 6),
                    const Text(
                      'Thank you for your payment!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F2E1E),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // PDF Action buttons
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          onPressed: onShare,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryGreen,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.share_rounded, size: 17),
                          label: const Text('Share PDF'),
                        ),
                        OutlinedButton.icon(
                          onPressed: onDownload,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF0F2E1E),
                            side: const BorderSide(color: Color(0xFF94A3B8)),
                          ),
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: const Text('Download'),
                        ),
                        OutlinedButton.icon(
                          onPressed: onPrint,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF0F2E1E),
                            side: const BorderSide(color: Color(0xFF94A3B8)),
                          ),
                          icon: const Icon(Icons.print_rounded, size: 17),
                          label: const Text('Print'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiptRow(String label, String value, {bool bold = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.bold : FontWeight.w500,
                color: const Color(0xFF0F172A),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// DUE DATE REMINDER CONTROL CARD (Master SuperAdmin)
// =============================================================================

class _DueDateReminderCard extends ConsumerStatefulWidget {
  const _DueDateReminderCard();

  @override
  ConsumerState<_DueDateReminderCard> createState() =>
      _DueDateReminderCardState();
}

class _DueDateReminderCardState extends ConsumerState<_DueDateReminderCard> {
  bool _initialized = false;
  bool _enabled = false;
  DateTime? _billGeneratedDate;
  DateTime? _lastDate;
  final TextEditingController _amountController = TextEditingController();
  bool _isSaving = false;
  String? _lastSyncedSignature;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _syncFromProvider(PaymentDueReminder reminder) {
    final sig =
        '${reminder.enabled}|${reminder.billGeneratedDate?.toIso8601String()}|${reminder.lastDate?.toIso8601String()}|${reminder.amount}';
    if (_initialized && _lastSyncedSignature == sig) return;
    if (_isSaving) return;

    _initialized = true;
    _lastSyncedSignature = sig;
    _enabled = reminder.enabled;
    _billGeneratedDate = reminder.billGeneratedDate;
    _lastDate = reminder.lastDate;
    _amountController.text = reminder.amount != null && reminder.amount! > 0
        ? (reminder.amount! % 1 == 0
            ? reminder.amount!.toStringAsFixed(0)
            : reminder.amount!.toStringAsFixed(2))
        : '';
  }

  Future<void> _pickDate({required bool isBillGenerated}) async {
    final now = DateTime.now();
    final initial = isBillGenerated
        ? (_billGeneratedDate ?? now)
        : (_lastDate ?? _billGeneratedDate ?? now.add(const Duration(days: 7)));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    final clean = DateTime(picked.year, picked.month, picked.day);
    setState(() {
      if (isBillGenerated) {
        _billGeneratedDate = clean;
      } else {
        _lastDate = clean;
      }
    });
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : AppColors.primaryGreen,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _save({bool? overrideEnabled}) async {
    final nextEnabled = overrideEnabled ?? _enabled;
    if (nextEnabled) {
      if (_billGeneratedDate == null || _lastDate == null) {
        _showMessage(
          'Please select both Bill Generated Date and Last Date first.',
          isError: true,
        );
        return;
      }
      if (_lastDate!.isBefore(_billGeneratedDate!)) {
        _showMessage(
          'Last Date cannot be earlier than Bill Generated Date.',
          isError: true,
        );
        return;
      }
    }

    final rawAmt = _amountController.text.trim();
    double? parsedAmount;
    if (rawAmt.isNotEmpty) {
      parsedAmount = double.tryParse(rawAmt);
      if (parsedAmount == null || parsedAmount < 0) {
        _showMessage('Please enter a valid amount.', isError: true);
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      final saved = await ref
          .read(paymentDueReminderProvider.notifier)
          .saveReminder(
            enabled: nextEnabled,
            billGeneratedDate: _billGeneratedDate,
            lastDate: _lastDate,
            amount: parsedAmount,
          );
      _lastSyncedSignature = null;
      _syncFromProvider(saved);
      _showMessage(
        saved.enabled
            ? 'Due Date Reminder enabled! Store users will see the alert banner.'
            : 'Due Date Reminder turned OFF.',
      );
    } catch (e) {
      _showMessage('Failed to save reminder: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reminder = ref.watch(paymentDueReminderProvider);
    final activeTheme = ref.watch(activeFestivalThemeProvider);
    _syncFromProvider(reminder);

    final preview = PaymentDueReminder(
      enabled: _enabled,
      billGeneratedDate: _billGeneratedDate,
      lastDate: _lastDate,
      amount: double.tryParse(_amountController.text.trim()),
    );

    final cardBg = activeTheme.isDefault
        ? const Color(0xFF1E293B)
        : activeTheme.loginCard;
    final borderColor = _enabled
        ? const Color(0xFFF59E0B)
        : (activeTheme.isDefault
            ? const Color(0xFF334155)
            : activeTheme.loginBorder);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: _enabled ? 1.5 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + Enable Toggle
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: (_enabled
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFF64748B))
                      .withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _enabled
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_outlined,
                  color: _enabled
                      ? const Color(0xFFFBBF24)
                      : const Color(0xFF94A3B8),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Due Date Is Near Reminder',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _enabled
                          ? 'Visible to Admin, Cashier & Server'
                          : 'OFF — no reminder shown in app',
                      style: TextStyle(
                        color: _enabled
                            ? const Color(0xFFFCD34D)
                            : const Color(0xFF94A3B8),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _enabled,
                activeThumbColor: Colors.white,
                activeTrackColor: const Color(0xFFD97706),
                inactiveThumbColor: const Color(0xFF94A3B8),
                inactiveTrackColor: const Color(0xFF0F172A),
                onChanged: _isSaving
                    ? null
                    : (val) {
                        setState(() => _enabled = val);
                        if (!val) {
                          _save(overrideEnabled: false);
                        }
                      },
              ),
            ],
          ),

          const SizedBox(height: 14),
          const Divider(color: Color(0xFF334155), height: 1),
          const SizedBox(height: 14),

          // Bill Generated Date + Last Date Pickers
          Row(
            children: [
              Expanded(
                child: _datePickerBox(
                  label: 'Bill Generated Date',
                  value: _billGeneratedDate != null
                      ? DateFormat('dd MMM yyyy').format(_billGeneratedDate!)
                      : 'Select date',
                  onTap: () => _pickDate(isBillGenerated: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _datePickerBox(
                  label: 'Last Date (Due)',
                  value: _lastDate != null
                      ? DateFormat('dd MMM yyyy').format(_lastDate!)
                      : 'Select date',
                  onTap: () => _pickDate(isBillGenerated: false),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Optional Amount + Live Countdown Pill
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _amountController,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(r'^\d+\.?\d{0,2}'),
                    ),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Due Amount (₹ Optional)',
                    hintText: 'Leave blank if not needed',
                    labelStyle: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 12.5,
                    ),
                    hintStyle: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                    ),
                    prefixIcon: const Icon(
                      Icons.currency_rupee_rounded,
                      color: Color(0xFF94A3B8),
                      size: 18,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF0F172A),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFF334155)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFF334155)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: Color(0xFFF59E0B),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              if (preview.lastDate != null) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: (preview.isOverdue
                            ? Colors.red
                            : const Color(0xFFF59E0B))
                        .withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: preview.isOverdue
                          ? Colors.red.shade400
                          : const Color(0xFFF59E0B),
                    ),
                  ),
                  child: Text(
                    preview.countdownLabel,
                    style: TextStyle(
                      color: preview.isOverdue
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFFFCD34D),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 12),

          ElevatedButton.icon(
            onPressed: _isSaving ? null : () => _save(),
            style: ElevatedButton.styleFrom(
              backgroundColor: _enabled
                  ? const Color(0xFFD97706)
                  : AppColors.primaryGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_rounded, size: 18),
            label: Text(
              _isSaving
                  ? 'Saving...'
                  : (_enabled ? 'Save & Enable Reminder' : 'Save Reminder'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _datePickerBox({
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
          prefixIcon: const Icon(
            Icons.calendar_today_rounded,
            color: Color(0xFF94A3B8),
            size: 16,
          ),
          filled: true,
          fillColor: const Color(0xFF0F172A),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFF334155)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFF334155)),
          ),
        ),
        child: Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
