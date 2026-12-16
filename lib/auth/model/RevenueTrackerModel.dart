import 'CollectionsMonthwiseModel.dart' show CollectionFinancialYear;

/// Revenue Tracker (GET /api/mobile/revenue-tracker): company-wide, one row
/// per month of the financial year, amounts in rupees including GST. Three
/// separate measures, never compared with each other: billing (vs budget),
/// collection (vs budget) and pending to collect.

double _num(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString().replaceAll(',', '').trim() ?? '') ?? 0;
}

/// null stays null (budgets and variances are null until entered).
double? _numOrNull(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().replaceAll(',', '').trim());
}

int _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? 0;
}

DateTime? _day(dynamic v) {
  final s = v?.toString() ?? '';
  if (s.isEmpty) return null;
  return DateTime.tryParse(s.length >= 10 ? s.substring(0, 10) : s);
}

/// Invoices raised: proforma + active tax invoices.
class RevenueBilling {
  final double proforma;
  final double active;
  final double total;
  final int proformaCount;
  final int activeCount;

  const RevenueBilling({
    this.proforma = 0,
    this.active = 0,
    this.total = 0,
    this.proformaCount = 0,
    this.activeCount = 0,
  });

  factory RevenueBilling.fromJson(dynamic j) {
    if (j is! Map) return RevenueBilling(total: _num(j));
    return RevenueBilling(
      proforma: _num(j['proforma']),
      active: _num(j['active']),
      total: _num(j['total']),
      proformaCount: _int(j['proformaCount']),
      activeCount: _int(j['activeCount']),
    );
  }

  Map<String, dynamic> toJson() => {
        'proforma': proforma,
        'active': active,
        'total': total,
        'proformaCount': proformaCount,
        'activeCount': activeCount,
      };
}

/// One month, or the year's totals (no month / receipts / budget history).
class RevenueRow {
  final DateTime? month;
  final String monthLabel;
  final double? budgetBilling;
  final RevenueBilling actualBilling;
  final double? billingVariancePct;
  final double? budgetCollection;
  final double actualCollection;
  final int receiptCount;
  final double? collectionVariancePct;
  final double pendingToCollect;
  final DateTime? budgetUpdatedAt;
  final String budgetUpdatedByName;

  /// > 0 when the month's budget was changed.
  final int editCount;

  const RevenueRow({
    this.month,
    this.monthLabel = '',
    this.budgetBilling,
    this.actualBilling = const RevenueBilling(),
    this.billingVariancePct,
    this.budgetCollection,
    this.actualCollection = 0,
    this.receiptCount = 0,
    this.collectionVariancePct,
    this.pendingToCollect = 0,
    this.budgetUpdatedAt,
    this.budgetUpdatedByName = '',
    this.editCount = 0,
  });

  factory RevenueRow.fromJson(Map<String, dynamic> j) => RevenueRow(
        month: _day(j['month']),
        monthLabel: j['monthLabel']?.toString() ?? '',
        budgetBilling: _numOrNull(j['budgetBilling']),
        actualBilling: RevenueBilling.fromJson(j['actualBilling']),
        billingVariancePct: _numOrNull(j['billingVariancePct']),
        budgetCollection: _numOrNull(j['budgetCollection']),
        actualCollection: _num(j['actualCollection']),
        receiptCount: _int(j['receiptCount']),
        collectionVariancePct: _numOrNull(j['collectionVariancePct']),
        pendingToCollect: _num(j['pendingToCollect']),
        budgetUpdatedAt: DateTime.tryParse(j['budgetUpdatedAt']?.toString() ?? '')?.toLocal(),
        budgetUpdatedByName: j['budgetUpdatedByName']?.toString() ?? '',
        editCount: _int(j['editCount']),
      );

  Map<String, dynamic> toJson() => {
        'month': month?.toIso8601String().substring(0, 10),
        'monthLabel': monthLabel,
        'budgetBilling': budgetBilling,
        'actualBilling': actualBilling.toJson(),
        'billingVariancePct': billingVariancePct,
        'budgetCollection': budgetCollection,
        'actualCollection': actualCollection,
        'receiptCount': receiptCount,
        'collectionVariancePct': collectionVariancePct,
        'pendingToCollect': pendingToCollect,
        'budgetUpdatedAt': budgetUpdatedAt?.toUtc().toIso8601String(),
        'budgetUpdatedByName': budgetUpdatedByName,
        'editCount': editCount,
      };
}

class RevenueTracker {
  final CollectionFinancialYear financialYear;

  /// This month when it falls in the year, else null.
  final DateTime? currentMonth;
  final bool canEditBudget;

  /// April → March.
  final List<RevenueRow> rows;
  final RevenueRow totals;

  const RevenueTracker({
    this.financialYear = const CollectionFinancialYear(),
    this.currentMonth,
    this.canEditBudget = false,
    this.rows = const [],
    this.totals = const RevenueRow(),
  });

  factory RevenueTracker.fromJson(Map<String, dynamic> j) {
    final fy = j['financialYear'];
    final rows = j['rows'];
    final totals = j['totals'];
    return RevenueTracker(
      financialYear: fy is Map
          ? CollectionFinancialYear.fromJson(fy.cast<String, dynamic>())
          : const CollectionFinancialYear(),
      currentMonth: _day(j['currentMonth']),
      canEditBudget: j['canEditBudget'] == true,
      rows: rows is List
          ? rows.whereType<Map>().map((e) => RevenueRow.fromJson(e.cast<String, dynamic>())).toList()
          : const [],
      totals: totals is Map ? RevenueRow.fromJson(totals.cast<String, dynamic>()) : const RevenueRow(),
    );
  }

  Map<String, dynamic> toJson() => {
        'financialYear': financialYear.toJson(),
        'currentMonth': currentMonth?.toIso8601String().substring(0, 10),
        'canEditBudget': canEditBudget,
        'rows': rows.map((r) => r.toJson()).toList(),
        'totals': totals.toJson(),
      };

  /// Index of [currentMonth] in [rows], or -1.
  int get currentIndex {
    final c = currentMonth;
    if (c == null) return -1;
    return rows.indexWhere((r) => r.month?.year == c.year && r.month?.month == c.month);
  }

  bool isFuture(int index) {
    final c = currentMonth, m = rows[index].month;
    if (c == null || m == null) return false;
    return DateTime(m.year, m.month).isAfter(DateTime(c.year, c.month));
  }
}

/// The three separate measures of the tracker.
enum RevenueSection {
  billing('Billing'),
  collection('Collection'),
  pending('Pending');

  final String label;
  const RevenueSection(this.label);
}

extension RevenueRowSection on RevenueRow {
  double actualFor(RevenueSection s) => switch (s) {
        RevenueSection.billing => actualBilling.total,
        RevenueSection.collection => actualCollection,
        RevenueSection.pending => pendingToCollect,
      };

  /// Pending has no budget.
  double? budgetFor(RevenueSection s) => switch (s) {
        RevenueSection.billing => budgetBilling,
        RevenueSection.collection => budgetCollection,
        RevenueSection.pending => null,
      };

  double? varianceFor(RevenueSection s) => switch (s) {
        RevenueSection.billing => billingVariancePct,
        RevenueSection.collection => collectionVariancePct,
        RevenueSection.pending => null,
      };
}

/// "+4.2%", "−10.7%", "0%"; "—" when there's no budget.
String formatVariance(double? pct) {
  if (pct == null) return '—';
  final r = (pct * 10).round() / 10;
  final s = r.abs() == r.abs().truncateToDouble() ? r.abs().toStringAsFixed(0) : r.abs().toStringAsFixed(1);
  if (r > 0) return '+$s%';
  if (r < 0) return '−$s%';
  return '0%';
}
