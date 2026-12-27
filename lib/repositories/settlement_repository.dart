import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/settlement_model.dart';
import '../services/supabase_service.dart';

class SettlementRepository {
  final SupabaseClient _client;

  SettlementRepository([SupabaseClient? client])
      : _client = client ?? SupabaseService.client;

  /// Fetch and compute Daily Settlement for a given date.
  /// Calculation: Opening Balance + Sales − Expenses = Closing Balance
  /// Totals are aggregated server-side via PostgreSQL SUM(...) RPC so Supabase's
  /// 1,000-row API limit can never cut off sales or freeze balances.
  Future<({
    SettlementDailySummary summary,
    List<SettlementTransactionItem> transactions,
  })> fetchDailySettlement(DateTime targetDate) async {
    final startOfDay = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    final dateStr =
        '${targetDate.year.toString().padLeft(4, '0')}-${targetDate.month.toString().padLeft(2, '0')}-${targetDate.day.toString().padLeft(2, '0')}';

    // 1. Fetch ONLY the target single day's transactions for the ledger table on screen
    final dayPaymentsFuture = _client
        .from('payments')
        .select('id, amount, payment_method, status, transaction_reference, created_at, bills(bill_number)')
        .eq('status', 'completed')
        .gte('created_at', startOfDay.toUtc().toIso8601String())
        .lt('created_at', endOfDay.toUtc().toIso8601String())
        .order('created_at', ascending: true);

    final dayExpensesFuture = _client
        .from('expense_transactions')
        .select('id, expense_name_snapshot, amount, payment_method, status, notes, created_at')
        .neq('status', 'voided')
        .gte('created_at', startOfDay.toUtc().toIso8601String())
        .lt('created_at', endOfDay.toUtc().toIso8601String())
        .order('created_at', ascending: true);

    // 2. Fetch exact aggregated totals (Opening, Sales, Expenses, Override) via read-only RPC
    Map<String, dynamic>? rpcSummary;
    Object? rpcError;
    try {
      final res = await _client.rpc('get_daily_settlement_summary', params: {
        'p_settlement_date': dateStr,
        'p_start_of_day_utc': startOfDay.toUtc().toIso8601String(),
        'p_end_of_day_utc': endOfDay.toUtc().toIso8601String(),
      });
      if (res is Map) {
        rpcSummary = Map<String, dynamic>.from(res);
      }
    } catch (e) {
      rpcError = e;
    }

    final dayPayments = await dayPaymentsFuture as List<dynamic>;
    final dayExpenses = await dayExpensesFuture as List<dynamic>;

    // Build chronological transaction list & exact day totals from single-day rows
    double salesCash = 0.0;
    double salesUpi = 0.0;
    double salesOther = 0.0;
    double expensesCash = 0.0;
    double expensesUpi = 0.0;
    double expensesOther = 0.0;
    final List<SettlementTransactionItem> dayTransactions = [];

    for (final p in dayPayments) {
      final amt = (p['amount'] as num?)?.toDouble() ?? 0.0;
      final method = (p['payment_method'] as String? ?? 'cash').toLowerCase();
      final createdAt = DateTime.tryParse(p['created_at']?.toString() ?? '')?.toLocal() ?? startOfDay;
      final billMap = p['bills'] as Map?;
      final billNum = billMap != null ? billMap['bill_number']?.toString() ?? '' : '';

      if (method == 'cash') {
        salesCash += amt;
      } else if (method == 'upi') {
        salesUpi += amt;
      } else {
        salesOther += amt;
      }

      dayTransactions.add(SettlementTransactionItem(
        id: p['id']?.toString() ?? '',
        timestamp: createdAt,
        type: 'sale',
        description: billNum.isNotEmpty ? 'Sale - Bill #$billNum' : 'Bill Sale',
        paymentMethod: method,
        amount: amt,
        reference: p['transaction_reference']?.toString(),
      ));
    }

    for (final e in dayExpenses) {
      final amt = (e['amount'] as num?)?.toDouble() ?? 0.0;
      final method = (e['payment_method'] as String? ?? 'cash').toLowerCase();
      final createdAt = DateTime.tryParse(e['created_at']?.toString() ?? '')?.toLocal() ?? startOfDay;
      final name = e['expense_name_snapshot']?.toString() ?? 'Expense';

      if (method == 'cash') {
        expensesCash += amt;
      } else if (method == 'upi') {
        expensesUpi += amt;
      } else {
        expensesOther += amt;
      }

      dayTransactions.add(SettlementTransactionItem(
        id: e['id']?.toString() ?? '',
        timestamp: createdAt,
        type: 'expense',
        description: 'Expense - $name',
        paymentMethod: method,
        amount: amt,
        reference: e['notes']?.toString(),
      ));
    }

    dayTransactions.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    if (rpcSummary != null) {
      final summary = SettlementDailySummary(
        date: targetDate,
        openingCash: (rpcSummary['opening_cash'] as num?)?.toDouble() ?? 0.0,
        openingUpi: (rpcSummary['opening_upi'] as num?)?.toDouble() ?? 0.0,
        openingOther: (rpcSummary['opening_other'] as num?)?.toDouble() ?? 0.0,
        salesCash: (rpcSummary['sales_cash'] as num?)?.toDouble() ?? salesCash,
        salesUpi: (rpcSummary['sales_upi'] as num?)?.toDouble() ?? salesUpi,
        salesOther: (rpcSummary['sales_other'] as num?)?.toDouble() ?? salesOther,
        expensesCash: (rpcSummary['expenses_cash'] as num?)?.toDouble() ?? expensesCash,
        expensesUpi: (rpcSummary['expenses_upi'] as num?)?.toDouble() ?? expensesUpi,
        expensesOther: (rpcSummary['expenses_other'] as num?)?.toDouble() ?? expensesOther,
        manualOpeningCash: (rpcSummary['manual_opening_cash'] as num?)?.toDouble(),
        manualOpeningUpi: (rpcSummary['manual_opening_upi'] as num?)?.toDouble(),
        manualClosingCash: (rpcSummary['manual_closing_cash'] as num?)?.toDouble(),
        manualClosingUpi: (rpcSummary['manual_closing_upi'] as num?)?.toDouble(),
        openingReason: rpcSummary['opening_reason']?.toString(),
        closingReason: rpcSummary['closing_reason']?.toString(),
        overrideUpdatedBy: rpcSummary['override_updated_by']?.toString(),
        overrideUpdatedAt: DateTime.tryParse(rpcSummary['override_updated_at']?.toString() ?? ''),
      );
      return (summary: summary, transactions: dayTransactions);
    }

    // Fallback path ONLY if the new RPC hasn't been created in Supabase yet (PGRST202).
    // Computes opening via existing override logic while guaranteeing today's sales are accurate.
    if (rpcError is PostgrestException && rpcError.code == 'PGRST202') {
      final summary = await _computeFallbackSummary(
        targetDate: targetDate,
        dateStr: dateStr,
        startOfDay: startOfDay,
        salesCash: salesCash,
        salesUpi: salesUpi,
        salesOther: salesOther,
        expensesCash: expensesCash,
        expensesUpi: expensesUpi,
        expensesOther: expensesOther,
      );
      return (summary: summary, transactions: dayTransactions);
    }

    // Never silently hide real database/network errors as ₹0.00
    throw rpcError ?? Exception('Failed to load daily settlement summary.');
  }

  /// Fallback summary used strictly before the `get_daily_settlement_summary` RPC is deployed.
  /// Keeps today's Sales & Expenses 100% accurate from the single-day queries.
  Future<SettlementDailySummary> _computeFallbackSummary({
    required DateTime targetDate,
    required String dateStr,
    required DateTime startOfDay,
    required double salesCash,
    required double salesUpi,
    required double salesOther,
    required double expensesCash,
    required double expensesUpi,
    required double expensesOther,
  }) async {
    List<dynamic> overridesList = const [];
    try {
      overridesList = await _client
          .from('daily_settlement_overrides')
          .select()
          .lte('settlement_date', dateStr)
          .order('settlement_date', ascending: true);
    } catch (_) {}

    Map<String, dynamic>? todayOverride;
    final priorOverrides = <Map<String, dynamic>>[];

    for (final o in overridesList) {
      if (o is Map<String, dynamic>) {
        final sDate = o['settlement_date']?.toString();
        if (sDate == dateStr) {
          todayOverride = o;
        } else if (sDate != null && sDate.compareTo(dateStr) < 0) {
          priorOverrides.add(o);
        }
      }
    }

    Map<String, dynamic>? latestPrior;
    for (int i = priorOverrides.length - 1; i >= 0; i--) {
      final o = priorOverrides[i];
      final hasOpening = (o['opening_cash'] != null && (o['opening_cash'] as num) > 0) ||
          (o['opening_upi'] != null && (o['opening_upi'] as num) > 0);
      final hasClosing = o['closing_cash'] != null || o['closing_upi'] != null;
      if (hasOpening || hasClosing) {
        latestPrior = o;
        break;
      }
    }

    DateTime? accumulatorStart;
    double openingCash = 0.0;
    double openingUpi = 0.0;
    double openingOther = 0.0;

    if (latestPrior != null) {
      final priorDateStr = latestPrior['settlement_date']?.toString() ?? '';
      final parsedPriorDate = DateTime.tryParse(priorDateStr) ?? targetDate;
      final priorLocalDay = DateTime(parsedPriorDate.year, parsedPriorDate.month, parsedPriorDate.day);

      final hasClosing = latestPrior['closing_cash'] != null || latestPrior['closing_upi'] != null;
      if (hasClosing) {
        openingCash = (latestPrior['closing_cash'] as num?)?.toDouble() ?? 0.0;
        openingUpi = (latestPrior['closing_upi'] as num?)?.toDouble() ?? 0.0;
        accumulatorStart = priorLocalDay.add(const Duration(days: 1));
      } else {
        openingCash = (latestPrior['opening_cash'] as num?)?.toDouble() ?? 0.0;
        openingUpi = (latestPrior['opening_upi'] as num?)?.toDouble() ?? 0.0;
        accumulatorStart = priorLocalDay;
      }
    }

    // Prior payments & expenses up to startOfDay
    final priorPayQuery = accumulatorStart != null
        ? _client
            .from('payments')
            .select('amount, payment_method')
            .eq('status', 'completed')
            .gte('created_at', accumulatorStart.toUtc().toIso8601String())
            .lt('created_at', startOfDay.toUtc().toIso8601String())
            .order('created_at', ascending: true)
        : _client
            .from('payments')
            .select('amount, payment_method')
            .eq('status', 'completed')
            .lt('created_at', startOfDay.toUtc().toIso8601String())
            .order('created_at', ascending: true);

    final priorExpQuery = accumulatorStart != null
        ? _client
            .from('expense_transactions')
            .select('amount, payment_method')
            .neq('status', 'voided')
            .gte('created_at', accumulatorStart.toUtc().toIso8601String())
            .lt('created_at', startOfDay.toUtc().toIso8601String())
            .order('created_at', ascending: true)
        : _client
            .from('expense_transactions')
            .select('amount, payment_method')
            .neq('status', 'voided')
            .lt('created_at', startOfDay.toUtc().toIso8601String())
            .order('created_at', ascending: true);

    final priorPayments = await priorPayQuery as List<dynamic>;
    final priorExpenses = await priorExpQuery as List<dynamic>;

    for (final p in priorPayments) {
      final amt = (p['amount'] as num?)?.toDouble() ?? 0.0;
      final method = (p['payment_method'] as String? ?? 'cash').toLowerCase();
      if (method == 'cash') {
        openingCash += amt;
      } else if (method == 'upi') {
        openingUpi += amt;
      } else {
        openingOther += amt;
      }
    }

    for (final e in priorExpenses) {
      final amt = (e['amount'] as num?)?.toDouble() ?? 0.0;
      final method = (e['payment_method'] as String? ?? 'cash').toLowerCase();
      if (method == 'cash') {
        openingCash -= amt;
      } else if (method == 'upi') {
        openingUpi -= amt;
      } else {
        openingOther -= amt;
      }
    }

    return SettlementDailySummary(
      date: targetDate,
      openingCash: openingCash,
      openingUpi: openingUpi,
      openingOther: openingOther,
      salesCash: salesCash,
      salesUpi: salesUpi,
      salesOther: salesOther,
      expensesCash: expensesCash,
      expensesUpi: expensesUpi,
      expensesOther: expensesOther,
      manualOpeningCash: (todayOverride?['opening_cash'] as num?)?.toDouble(),
      manualOpeningUpi: (todayOverride?['opening_upi'] as num?)?.toDouble(),
      manualClosingCash: (todayOverride?['closing_cash'] as num?)?.toDouble(),
      manualClosingUpi: (todayOverride?['closing_upi'] as num?)?.toDouble(),
      openingReason: todayOverride?['opening_reason']?.toString(),
      closingReason: todayOverride?['closing_reason']?.toString(),
      overrideUpdatedBy: todayOverride?['updated_by']?.toString(),
      overrideUpdatedAt: DateTime.tryParse(todayOverride?['updated_at']?.toString() ?? ''),
    );
  }

  /// Save manual settlement override for a given date when calculated amount is zero.
  Future<void> saveSettlementOverride({
    required DateTime targetDate,
    required String overrideType, // 'opening' or 'closing'
    required double cashAmount,
    required double upiAmount,
    required String reason,
  }) async {
    final startOfDay = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    final dateStr =
        '${targetDate.year.toString().padLeft(4, '0')}-${targetDate.month.toString().padLeft(2, '0')}-${targetDate.day.toString().padLeft(2, '0')}';

    await _client.rpc('save_daily_settlement_override', params: {
      'p_settlement_date': dateStr,
      'p_override_type': overrideType,
      'p_cash_amount': cashAmount,
      'p_upi_amount': upiAmount,
      'p_reason': reason,
      'p_start_of_day_utc': startOfDay.toUtc().toIso8601String(),
      'p_end_of_day_utc': endOfDay.toUtc().toIso8601String(),
    });
  }

  /// Reset manual settlement override for a given date back to calculated zero.
  Future<void> resetSettlementOverride({
    required DateTime targetDate,
    required String overrideType, // 'opening', 'closing', or 'both'
    required String reason,
  }) async {
    final dateStr =
        '${targetDate.year.toString().padLeft(4, '0')}-${targetDate.month.toString().padLeft(2, '0')}-${targetDate.day.toString().padLeft(2, '0')}';

    await _client.rpc('reset_daily_settlement_override', params: {
      'p_settlement_date': dateStr,
      'p_override_type': overrideType,
      'p_reason': reason,
    });
  }

  /// Fetch Monthly Settlement for a selected month (aggregated server-side via SQL SUM RPC).
  Future<List<SettlementMonthlyDay>> fetchMonthlySettlement(DateTime selectedMonth) async {
    final startOfMonth = DateTime(selectedMonth.year, selectedMonth.month, 1);
    final daysInMonth = DateTime(selectedMonth.year, selectedMonth.month + 1, 0).day;
    final nextMonthStart = DateTime(selectedMonth.year, selectedMonth.month + 1, 1);

    final Map<int, ({
      double salesCash,
      double salesUpi,
      double salesOther,
      double expCash,
      double expUpi,
      double expOther,
    })> dayMap = {
      for (int i = 1; i <= daysInMonth; i++)
        i: (salesCash: 0, salesUpi: 0, salesOther: 0, expCash: 0, expUpi: 0, expOther: 0),
    };

    try {
      final rpcRows = await _client.rpc('get_monthly_settlement_summary', params: {
        'p_month_start_utc': startOfMonth.toUtc().toIso8601String(),
        'p_month_end_utc': nextMonthStart.toUtc().toIso8601String(),
      });

      if (rpcRows is List) {
        for (final row in rpcRows) {
          if (row is Map) {
            final dt = DateTime.tryParse(row['date']?.toString() ?? '');
            if (dt != null && dt.day >= 1 && dt.day <= daysInMonth) {
              dayMap[dt.day] = (
                salesCash: (row['sales_cash'] as num?)?.toDouble() ?? 0.0,
                salesUpi: (row['sales_upi'] as num?)?.toDouble() ?? 0.0,
                salesOther: (row['sales_other'] as num?)?.toDouble() ?? 0.0,
                expCash: (row['expenses_cash'] as num?)?.toDouble() ?? 0.0,
                expUpi: (row['expenses_upi'] as num?)?.toDouble() ?? 0.0,
                expOther: (row['expenses_other'] as num?)?.toDouble() ?? 0.0,
              );
            }
          }
        }
        return [
          for (int d = 1; d <= daysInMonth; d++)
            SettlementMonthlyDay(
              date: DateTime(selectedMonth.year, selectedMonth.month, d),
              salesCash: dayMap[d]!.salesCash,
              salesUpi: dayMap[d]!.salesUpi,
              salesOther: dayMap[d]!.salesOther,
              expensesCash: dayMap[d]!.expCash,
              expensesUpi: dayMap[d]!.expUpi,
              expensesOther: dayMap[d]!.expOther,
            ),
        ];
      }
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202') rethrow;
    }

    // Fallback path ONLY if get_monthly_settlement_summary RPC is not deployed yet
    final endOfMonth = DateTime(selectedMonth.year, selectedMonth.month, daysInMonth, 23, 59, 59);
    final paymentsResponse = await _client
        .from('payments')
        .select('amount, payment_method, status, created_at')
        .eq('status', 'completed')
        .gte('created_at', startOfMonth.toUtc().toIso8601String())
        .lte('created_at', endOfMonth.toUtc().toIso8601String());

    final expensesResponse = await _client
        .from('expense_transactions')
        .select('amount, payment_method, status, created_at')
        .neq('status', 'voided')
        .gte('created_at', startOfMonth.toUtc().toIso8601String())
        .lte('created_at', endOfMonth.toUtc().toIso8601String());

    for (final p in paymentsResponse) {
      final amt = (p['amount'] as num?)?.toDouble() ?? 0.0;
      final method = (p['payment_method'] as String? ?? 'cash').toLowerCase();
      final dt = DateTime.tryParse(p['created_at']?.toString() ?? '')?.toLocal();
      if (dt != null && dt.month == selectedMonth.month && dt.year == selectedMonth.year) {
        final existing = dayMap[dt.day]!;
        dayMap[dt.day] = (
          salesCash: existing.salesCash + (method == 'cash' ? amt : 0),
          salesUpi: existing.salesUpi + (method == 'upi' ? amt : 0),
          salesOther: existing.salesOther + (method != 'cash' && method != 'upi' ? amt : 0),
          expCash: existing.expCash,
          expUpi: existing.expUpi,
          expOther: existing.expOther,
        );
      }
    }

    for (final e in expensesResponse) {
      final amt = (e['amount'] as num?)?.toDouble() ?? 0.0;
      final method = (e['payment_method'] as String? ?? 'cash').toLowerCase();
      final dt = DateTime.tryParse(e['created_at']?.toString() ?? '')?.toLocal();
      if (dt != null && dt.month == selectedMonth.month && dt.year == selectedMonth.year) {
        final existing = dayMap[dt.day]!;
        dayMap[dt.day] = (
          salesCash: existing.salesCash,
          salesUpi: existing.salesUpi,
          salesOther: existing.salesOther,
          expCash: existing.expCash + (method == 'cash' ? amt : 0),
          expUpi: existing.expUpi + (method == 'upi' ? amt : 0),
          expOther: existing.expOther + (method != 'cash' && method != 'upi' ? amt : 0),
        );
      }
    }

    return [
      for (int d = 1; d <= daysInMonth; d++)
        SettlementMonthlyDay(
          date: DateTime(selectedMonth.year, selectedMonth.month, d),
          salesCash: dayMap[d]!.salesCash,
          salesUpi: dayMap[d]!.salesUpi,
          salesOther: dayMap[d]!.salesOther,
          expensesCash: dayMap[d]!.expCash,
          expensesUpi: dayMap[d]!.expUpi,
          expensesOther: dayMap[d]!.expOther,
        ),
    ];
  }
}
