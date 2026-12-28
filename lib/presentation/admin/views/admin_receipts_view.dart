import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/subscription_payment_model.dart';
import '../../../services/subscription_payment_service.dart';

/// Read-only view inside Store Admin -> Receipt.
///
/// Shows monthly software payment receipts entered by Master SuperAdmin.
/// Defaults to the last 3 billing months with a "View More" toggle to reveal
/// all older months' receipts.
class AdminReceiptsView extends ConsumerStatefulWidget {
  const AdminReceiptsView({super.key});

  @override
  ConsumerState<AdminReceiptsView> createState() => _AdminReceiptsViewState();
}

class _AdminReceiptsViewState extends ConsumerState<AdminReceiptsView> {
  bool _showAllMonths = false;
  String? _busyPaymentId;

  bool _isWithinLastThreeMonths(SubscriptionPayment payment) {
    final now = DateTime.now();
    final currentIndex = now.year * 12 + now.month;
    final paymentIndex = payment.billingYear * 12 + payment.billingMonth;
    // Current month + previous 2 months = last 3 months
    return paymentIndex >= (currentIndex - 2);
  }

  Future<void> _handleShare(SubscriptionPayment payment) async {
    if (_busyPaymentId != null) return;
    setState(() => _busyPaymentId = payment.id);
    try {
      await SubscriptionPaymentService.shareReceiptPdf(payment);
    } catch (e) {
      if (mounted) {
        _showSnack('Could not share receipt PDF: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _busyPaymentId = null);
    }
  }

  Future<void> _handleDownload(SubscriptionPayment payment) async {
    if (_busyPaymentId != null) return;
    setState(() => _busyPaymentId = payment.id);
    try {
      final path = await SubscriptionPaymentService.downloadReceiptPdf(payment);
      if (mounted) {
        _showSnack('Receipt saved to $path');
      }
    } catch (e) {
      if (mounted) {
        _showSnack('Could not download receipt PDF: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _busyPaymentId = null);
    }
  }

  Future<void> _handlePrint(SubscriptionPayment payment) async {
    if (_busyPaymentId != null) return;
    setState(() => _busyPaymentId = payment.id);
    try {
      await SubscriptionPaymentService.printReceiptPdf(payment);
    } catch (e) {
      if (mounted) {
        _showSnack('Could not print receipt PDF: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _busyPaymentId = null);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.primaryGreen,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openPreview(SubscriptionPayment payment) {
    showDialog<void>(
      context: context,
      builder: (ctx) => _AdminReceiptPreviewDialog(
        payment: payment,
        onShare: () {
          Navigator.pop(ctx);
          _handleShare(payment);
        },
        onDownload: () {
          Navigator.pop(ctx);
          _handleDownload(payment);
        },
        onPrint: () {
          Navigator.pop(ctx);
          _handlePrint(payment);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final paymentsAsync = ref.watch(subscriptionPaymentsProvider);

    return RefreshIndicator(
      color: AppColors.primaryGreen,
      onRefresh: () => ref.read(subscriptionPaymentsProvider.notifier).refresh(),
      child: paymentsAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.primaryGreen),
        ),
        error: (err, _) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 60),
            Icon(Icons.error_outline_rounded,
                size: 48, color: Colors.red.shade400),
            const SizedBox(height: 12),
            const Text(
              'Unable to load payment receipts',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$err',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            Center(
              child: ElevatedButton.icon(
                onPressed: () =>
                    ref.read(subscriptionPaymentsProvider.notifier).refresh(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ),
          ],
        ),
        data: (allPayments) {
          final sorted = [...allPayments]..sort((a, b) {
              final ymA = a.billingYear * 12 + a.billingMonth;
              final ymB = b.billingYear * 12 + b.billingMonth;
              if (ymB != ymA) return ymB.compareTo(ymA);
              return b.paidAt.compareTo(a.paidAt);
            });

          final recentPayments =
              sorted.where(_isWithinLastThreeMonths).toList();
          final olderCount = sorted.length - recentPayments.length;
          final displayedPayments = _showAllMonths ? sorted : recentPayments;

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              // Header row
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Monthly Payment Receipts',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _showAllMonths
                              ? 'Showing all months (${sorted.length} receipt${sorted.length == 1 ? '' : 's'})'
                              : 'Showing last 3 months (${recentPayments.length} receipt${recentPayments.length == 1 ? '' : 's'})',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh receipts',
                    onPressed: () => ref
                        .read(subscriptionPaymentsProvider.notifier)
                        .refresh(),
                    icon: const Icon(Icons.refresh_rounded,
                        color: AppColors.primaryGreen),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (sorted.isEmpty)
                _emptyCard(
                  icon: Icons.receipt_outlined,
                  title: 'No payment receipts yet',
                  subtitle:
                      'Receipts entered in SuperAdmin will appear here automatically.',
                )
              else ...[
                if (!_showAllMonths && recentPayments.isEmpty)
                  _emptyCard(
                    icon: Icons.history_rounded,
                    title: 'No receipts in the last 3 months',
                    subtitle:
                        'Tap View More below to see $olderCount older receipt${olderCount == 1 ? '' : 's'}.',
                  )
                else
                  ...displayedPayments.map(
                    (payment) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _AdminReceiptCard(
                        payment: payment,
                        busy: _busyPaymentId == payment.id,
                        onView: () => _openPreview(payment),
                        onShare: () => _handleShare(payment),
                        onDownload: () => _handleDownload(payment),
                        onPrint: () => _handlePrint(payment),
                      ),
                    ),
                  ),

                // View More / Show Last 3 Months toggle button
                if (olderCount > 0) ...[
                  const SizedBox(height: 4),
                  Center(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        setState(() => _showAllMonths = !_showAllMonths);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryGreen,
                        side: const BorderSide(
                          color: AppColors.primaryGreen,
                          width: 1.2,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: Icon(
                        _showAllMonths
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 20,
                      ),
                      label: Text(
                        _showAllMonths
                            ? 'Show Last 3 Months'
                            : 'View More ($olderCount older bill${olderCount == 1 ? '' : 's'})',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _emptyCard({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}

class _AdminReceiptCard extends StatelessWidget {
  final SubscriptionPayment payment;
  final bool busy;
  final VoidCallback onView;
  final VoidCallback onShare;
  final VoidCallback onDownload;
  final VoidCallback onPrint;

  const _AdminReceiptCard({
    required this.payment,
    required this.busy,
    required this.onView,
    required this.onShare,
    required this.onDownload,
    required this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    final (badgeBg, badgeFg) = _lightStatusColors(payment.status);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                            color: AppColors.primaryDark,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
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
                        color: AppColors.primaryGreen,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '₹${payment.formattedAmount}',
                style: const TextStyle(
                  color: AppColors.primaryDark,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(color: AppColors.borderLight, height: 1),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _metaItem(
                Icons.calendar_today_rounded,
                '${payment.formattedDate} (${payment.paymentDay})',
              ),
              _metaItem(Icons.access_time_rounded, payment.paymentTime),
              _metaItem(Icons.payment_rounded, payment.paymentMethodLabel),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.swap_horiz_rounded,
                  size: 16, color: Colors.grey.shade500),
              const SizedBox(width: 6),
              Expanded(
                child: RichText(
                  text: TextSpan(
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                    children: [
                      const TextSpan(text: 'From: '),
                      TextSpan(
                        text: payment.senderName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const TextSpan(text: '   →   To: '),
                      TextSpan(
                        text: payment.receiverName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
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
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(color: AppColors.borderLight, height: 1),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _actionBtn(
                icon: Icons.receipt_long_rounded,
                label: 'View Receipt',
                color: const Color(0xFF1D4ED8),
                onTap: busy ? null : onView,
              ),
              _actionBtn(
                icon: Icons.share_rounded,
                label: 'Share PDF',
                color: AppColors.primaryGreen,
                onTap: busy ? null : onShare,
              ),
              _actionBtn(
                icon: Icons.download_rounded,
                label: 'Download',
                color: const Color(0xFFB45309),
                onTap: busy ? null : onDownload,
              ),
              _actionBtn(
                icon: Icons.print_rounded,
                label: 'Print',
                color: Colors.blueGrey.shade700,
                onTap: busy ? null : onPrint,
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
        Icon(icon, size: 13.5, color: Colors.grey.shade500),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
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
          side: BorderSide(color: color.withValues(alpha: 0.28)),
        ),
      ),
      icon: Icon(icon, size: 15),
      label: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _AdminReceiptPreviewDialog extends StatelessWidget {
  final SubscriptionPayment payment;
  final VoidCallback onShare;
  final VoidCallback onDownload;
  final VoidCallback onPrint;

  const _AdminReceiptPreviewDialog({
    required this.payment,
    required this.onShare,
    required this.onDownload,
    required this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    final (badgeBg, badgeFg) = _lightStatusColors(payment.status);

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
                      icon: const Icon(Icons.close_rounded,
                          color: Colors.white70),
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
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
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
                              color: AppColors.primaryGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _detailRow('Receipt No', payment.receiptNumber),
                    _detailRow('Date', payment.formattedDate),
                    _detailRow('Day', payment.paymentDay),
                    _detailRow('Time', payment.paymentTime),
                    _detailRow('Paid By (Sender)', payment.senderName),
                    _detailRow('Received By', payment.receiverName),
                    _detailRow('Payment Mode', payment.paymentMethodLabel),
                    if (payment.referenceNumber != null &&
                        payment.referenceNumber!.trim().isNotEmpty)
                      _detailRow(
                          'Reference ID', payment.referenceNumber!.trim()),
                    if (payment.notes != null &&
                        payment.notes!.trim().isNotEmpty)
                      _detailRow('Notes', payment.notes!.trim()),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: [
                        OutlinedButton.icon(
                          onPressed: onPrint,
                          icon: const Icon(Icons.print_rounded, size: 17),
                          label: const Text('Print'),
                        ),
                        OutlinedButton.icon(
                          onPressed: onDownload,
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: const Text('Download'),
                        ),
                        ElevatedButton.icon(
                          onPressed: onShare,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryGreen,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.share_rounded, size: 17),
                          label: const Text('Share PDF'),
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

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF0F172A),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

(Color, Color) _lightStatusColors(String status) {
  switch (status) {
    case 'paid':
      return (const Color(0xFFDCFCE7), const Color(0xFF166534));
    case 'partial':
      return (const Color(0xFFFEF3C7), const Color(0xFF92400E));
    default:
      return (const Color(0xFFFEE2E2), const Color(0xFF991B1B));
  }
}
