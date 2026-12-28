import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/subscription_payment_model.dart';
import 'supabase_service.dart';

/// Provider managing SuperAdmin monthly payment receipts.
final subscriptionPaymentsProvider = AsyncNotifierProvider<
    SubscriptionPaymentsNotifier, List<SubscriptionPayment>>(() {
  return SubscriptionPaymentsNotifier();
});

class SubscriptionPaymentsNotifier
    extends AsyncNotifier<List<SubscriptionPayment>> {
  @override
  Future<List<SubscriptionPayment>> build() async {
    return await SubscriptionPaymentService.fetchPayments();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => SubscriptionPaymentService.fetchPayments(),
    );
  }

  Future<SubscriptionPayment> addPayment(SubscriptionPayment payment) async {
    final created = await SubscriptionPaymentService.createPayment(payment);
    await refresh();
    return created;
  }

  Future<SubscriptionPayment> editPayment(SubscriptionPayment payment) async {
    final updated = await SubscriptionPaymentService.updatePayment(payment);
    await refresh();
    return updated;
  }

  Future<void> removePayment(String id) async {
    await SubscriptionPaymentService.deletePayment(id);
    await refresh();
  }
}

/// Data + formal PDF receipt generator for SuperAdmin monthly software payments.
class SubscriptionPaymentService {
  const SubscriptionPaymentService._();

  static const String _tableName = 'software_subscription_payments';

  static Future<List<SubscriptionPayment>> fetchPayments() async {
    final response = await SupabaseService.client
        .from(_tableName)
        .select()
        .order('paid_at', ascending: false);

    return (response as List<dynamic>)
        .map((row) =>
            SubscriptionPayment.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  static Future<SubscriptionPayment> createPayment(
    SubscriptionPayment payment,
  ) async {
    final response = await SupabaseService.client
        .from(_tableName)
        .insert(payment.toInsertJson())
        .select()
        .single();

    return SubscriptionPayment.fromJson(
      Map<String, dynamic>.from(response),
    );
  }

  static Future<SubscriptionPayment> updatePayment(
    SubscriptionPayment payment,
  ) async {
    final response = await SupabaseService.client
        .from(_tableName)
        .update(payment.toUpdateJson())
        .eq('id', payment.id)
        .select()
        .single();

    return SubscriptionPayment.fromJson(
      Map<String, dynamic>.from(response),
    );
  }

  static Future<void> deletePayment(String id) async {
    await SupabaseService.client.from(_tableName).delete().eq('id', id);
  }

  /// Generates a clean, formal A4 PDF receipt suitable for WhatsApp / Email / Print.
  static Future<Uint8List> generateReceiptPdf(
    SubscriptionPayment payment,
  ) async {
    final pdf = pw.Document();

    pw.Font? regularFont;
    pw.Font? boldFont;
    String currency = '₹';

    try {
      regularFont = await PdfGoogleFonts.robotoRegular();
      boldFont = await PdfGoogleFonts.robotoBold();
    } catch (e) {
      debugPrint(
        '[SubscriptionPaymentService] Roboto font unavailable, falling back: $e',
      );
      currency = 'Rs. ';
    }

    final theme = regularFont != null && boldFont != null
        ? pw.ThemeData.withFont(base: regularFont, bold: boldFont)
        : pw.ThemeData.base();

    final primary = PdfColor.fromHex('#0F2E1E');
    final accent = PdfColor.fromHex('#15803D');
    final lightBg = PdfColor.fromHex('#F1F5F9');
    final border = PdfColor.fromHex('#CBD5E1');
    final muted = PdfColor.fromHex('#475569');

    PdfColor statusBg;
    PdfColor statusFg;
    switch (payment.status) {
      case 'paid':
        statusBg = PdfColor.fromHex('#DCFCE7');
        statusFg = PdfColor.fromHex('#166534');
        break;
      case 'partial':
        statusBg = PdfColor.fromHex('#FEF3C7');
        statusFg = PdfColor.fromHex('#92400E');
        break;
      default:
        statusBg = PdfColor.fromHex('#FEE2E2');
        statusFg = PdfColor.fromHex('#991B1B');
        break;
    }

    final formattedAmount = '$currency${payment.formattedAmount}';
    final generatedAt =
        DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        theme: theme,
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // Top Brand Header
              pw.Container(
                padding: const pw.EdgeInsets.all(22),
                decoration: pw.BoxDecoration(
                  color: primary,
                  borderRadius: pw.BorderRadius.circular(10),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'FRESH CANE POS',
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 22,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'Monthly Software Payment Receipt',
                          style: pw.TextStyle(
                            color: PdfColor.fromHex('#BBF7D0'),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: pw.BoxDecoration(
                            color: statusBg,
                            borderRadius: pw.BorderRadius.circular(20),
                          ),
                          child: pw.Text(
                            payment.statusBadgeLabel,
                            style: pw.TextStyle(
                              color: statusFg,
                              fontSize: 10,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        pw.Text(
                          'Receipt No: ${payment.receiptNumber}',
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              pw.SizedBox(height: 22),

              // Amount Highlight Card
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                decoration: pw.BoxDecoration(
                  color: lightBg,
                  borderRadius: pw.BorderRadius.circular(10),
                  border: pw.Border.all(color: border),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'AMOUNT RECEIVED',
                          style: pw.TextStyle(
                            fontSize: 10,
                            color: muted,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          'For Billing Month: ${payment.billingMonthLabel}',
                          style: pw.TextStyle(
                            fontSize: 11,
                            color: primary,
                          ),
                        ),
                      ],
                    ),
                    pw.Text(
                      formattedAmount,
                      style: pw.TextStyle(
                        fontSize: 26,
                        fontWeight: pw.FontWeight.bold,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),

              pw.SizedBox(height: 22),

              // Parties (Sender -> Receiver)
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(14),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: border),
                        borderRadius: pw.BorderRadius.circular(8),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'PAID BY (SENDER)',
                            style: pw.TextStyle(
                              fontSize: 9,
                              color: muted,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.6,
                            ),
                          ),
                          pw.SizedBox(height: 5),
                          pw.Text(
                            payment.senderName,
                            style: pw.TextStyle(
                              fontSize: 14,
                              fontWeight: pw.FontWeight.bold,
                              color: primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 14),
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(14),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: border),
                        borderRadius: pw.BorderRadius.circular(8),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'RECEIVED BY (RECEIVER)',
                            style: pw.TextStyle(
                              fontSize: 9,
                              color: muted,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.6,
                            ),
                          ),
                          pw.SizedBox(height: 5),
                          pw.Text(
                            payment.receiverName,
                            style: pw.TextStyle(
                              fontSize: 14,
                              fontWeight: pw.FontWeight.bold,
                              color: primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              pw.SizedBox(height: 22),

              // Payment Details Table
              pw.Text(
                'PAYMENT DETAILS',
                style: pw.TextStyle(
                  fontSize: 10,
                  color: muted,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Container(
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: border),
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  children: [
                    _pdfDetailRow('Receipt Number', payment.receiptNumber,
                        border: border),
                    _pdfDetailRow('Billing Month', payment.billingMonthLabel,
                        border: border),
                    _pdfDetailRow('Payment Date', payment.formattedDate,
                        border: border),
                    _pdfDetailRow('Day', payment.paymentDay, border: border),
                    _pdfDetailRow('Time', payment.paymentTime, border: border),
                    _pdfDetailRow(
                      'Payment Mode',
                      payment.paymentMethodLabel,
                      border: border,
                    ),
                    if (payment.referenceNumber != null &&
                        payment.referenceNumber!.trim().isNotEmpty)
                      _pdfDetailRow(
                        'Reference / Transaction ID',
                        payment.referenceNumber!.trim(),
                        border: border,
                      ),
                    _pdfDetailRow(
                      'Status',
                      payment.statusBadgeLabel,
                      border: border,
                    ),
                    _pdfDetailRow(
                      'Amount',
                      formattedAmount,
                      border: border,
                      isLast: true,
                      isBold: true,
                    ),
                  ],
                ),
              ),

              if (payment.notes != null && payment.notes!.trim().isNotEmpty) ...[
                pw.SizedBox(height: 18),
                pw.Container(
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    color: lightBg,
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: border),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'NOTES / REMARKS',
                        style: pw.TextStyle(
                          fontSize: 9,
                          color: muted,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 0.6,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        payment.notes!.trim(),
                        style: const pw.TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],

              pw.Spacer(),

              // Acknowledgement & Footer
              pw.Divider(color: border),
              pw.SizedBox(height: 10),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Thank you for your payment!',
                        style: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          color: primary,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'This is a computer-generated payment receipt.',
                        style: pw.TextStyle(fontSize: 9, color: muted),
                      ),
                    ],
                  ),
                  pw.Text(
                    'Generated: $generatedAt',
                    style: pw.TextStyle(fontSize: 9, color: muted),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _pdfDetailRow(
    String label,
    String value, {
    required PdfColor border,
    bool isLast = false,
    bool isBold = false,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: isLast
          ? null
          : pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: border)),
            ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 11,
              color: PdfColor.fromHex('#475569'),
            ),
          ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Text(
              value,
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(
                fontSize: isBold ? 13 : 11,
                fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: PdfColor.fromHex('#0F172A'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _safeFilename(SubscriptionPayment payment) {
    final safeReceipt = payment.receiptNumber.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '_',
    );
    return 'Payment_Receipt_$safeReceipt.pdf';
  }

  /// Opens the native share sheet (WhatsApp, Email, Drive, etc.) with the PDF receipt.
  static Future<bool> shareReceiptPdf(SubscriptionPayment payment) async {
    final pdfBytes = await generateReceiptPdf(payment);
    return await Printing.sharePdf(
      bytes: pdfBytes,
      filename: _safeFilename(payment),
      subject: 'Payment Receipt - ${payment.receiptNumber}',
      body:
          'Monthly Software Payment Receipt (${payment.receiptNumber}) for ${payment.billingMonthLabel} - Rs.${payment.formattedAmount} (${payment.statusBadgeLabel}).',
    );
  }

  /// Saves the PDF receipt directly into Downloads and opens it.
  static Future<String> downloadReceiptPdf(SubscriptionPayment payment) async {
    final pdfBytes = await generateReceiptPdf(payment);
    final fileName = _safeFilename(payment);
    final dir = await _getDownloadDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(pdfBytes, flush: true);

    try {
      await OpenFilex.open(file.path);
    } catch (_) {}

    return file.path;
  }

  /// Opens system print preview for the PDF receipt.
  static Future<bool> printReceiptPdf(SubscriptionPayment payment) async {
    final pdfBytes = await generateReceiptPdf(payment);
    return await Printing.layoutPdf(
      name: _safeFilename(payment),
      onLayout: (PdfPageFormat format) async => pdfBytes,
    );
  }

  static Future<Directory> _getDownloadDirectory() async {
    if (!kIsWeb && Platform.isAndroid) {
      final publicDownload = Directory('/storage/emulated/0/Download');
      try {
        if (await publicDownload.exists()) {
          return publicDownload;
        }
      } catch (_) {}

      try {
        final externalDirs = await getExternalStorageDirectories(
          type: StorageDirectory.downloads,
        );
        if (externalDirs != null && externalDirs.isNotEmpty) {
          return externalDirs.first;
        }
      } catch (_) {}
    }

    try {
      final downloadsDir = await getDownloadsDirectory();
      if (downloadsDir != null) return downloadsDir;
    } catch (_) {}

    return await getApplicationDocumentsDirectory();
  }
}
