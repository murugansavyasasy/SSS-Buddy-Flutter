import 'package:intl/intl.dart';

/// Month-wise collections of a financial year
/// (GET /api/mobile/collections/monthwise). Collection = completed receipts
/// by the date the money was received; each receipt counts for the school's
/// account manager.

double _num(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString().replaceAll(',', '').trim() ?? '') ?? 0;
}

int _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? 0;
}

int? _intOrNull(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString());
}

/// "2026-04-01" → local calendar day (no time-zone shift).
DateTime? _day(dynamic v) {
  final s = v?.toString() ?? '';
  if (s.isEmpty) return null;
  return DateTime.tryParse(s.length >= 10 ? s.substring(0, 10) : s);
}

List<Map<String, dynamic>> _maps(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : const [];

class CollectionFinancialYear {
  final int id;
  final String label;
  final DateTime? startDate;
  final DateTime? endDate;

  const CollectionFinancialYear({this.id = 0, this.label = '', this.startDate, this.endDate});

  factory CollectionFinancialYear.fromJson(Map<String, dynamic> j) => CollectionFinancialYear(
        id: _int(j['id']),
        label: j['label']?.toString() ?? '',
        startDate: _day(j['startDate']),
        endDate: _day(j['endDate']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'startDate': startDate?.toIso8601String().substring(0, 10),
        'endDate': endDate?.toIso8601String().substring(0, 10),
      };
}

class CollectionMonth {
  /// First day of the month.
  final DateTime? month;

  /// "Apr 2026" (built from [month] when the API leaves it out).
  final String monthLabel;
  final double amount;
  final int receiptCount;

  const CollectionMonth({this.month, this.monthLabel = '', this.amount = 0, this.receiptCount = 0});

  factory CollectionMonth.fromJson(Map<String, dynamic> j) {
    final m = _day(j['month']);
    final label = j['monthLabel']?.toString() ?? '';
    return CollectionMonth(
      month: m,
      monthLabel: label.isNotEmpty || m == null ? label : DateFormat('MMM yyyy').format(m),
      amount: _num(j['amount']),
      receiptCount: _int(j['receiptCount']),
    );
  }

  Map<String, dynamic> toJson() => {
        'month': month?.toIso8601String().substring(0, 10),
        'monthLabel': monthLabel,
        'amount': amount,
        'receiptCount': receiptCount,
      };

  /// "Apr".
  String get shortLabel => month == null
      ? (monthLabel.length >= 3 ? monthLabel.substring(0, 3) : monthLabel)
      : DateFormat('MMM').format(month!);
}

/// One account manager's collections (a row of "byAccountManager").
class CollectionPerson {
  /// null = schools with no account manager (management only).
  final int? id;
  final String name;
  final String roleName;
  final int? reportingManagerId;
  final bool isMe;
  final double total;
  final int receiptCount;

  /// April → March.
  final List<CollectionMonth> months;

  const CollectionPerson({
    this.id,
    this.name = '',
    this.roleName = '',
    this.reportingManagerId,
    this.isMe = false,
    this.total = 0,
    this.receiptCount = 0,
    this.months = const [],
  });

  factory CollectionPerson.fromJson(Map<String, dynamic> j) => CollectionPerson(
        id: _intOrNull(j['id']),
        name: j['name']?.toString() ?? '',
        roleName: j['roleName']?.toString() ?? '',
        reportingManagerId: _intOrNull(j['reportingManagerId']),
        isMe: j['isMe'] == true,
        total: _num(j['total']),
        receiptCount: _int(j['receiptCount']),
        months: _maps(j['months']).map(CollectionMonth.fromJson).toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'roleName': roleName,
        'reportingManagerId': reportingManagerId,
        'isMe': isMe,
        'total': total,
        'receiptCount': receiptCount,
        'months': months.map((m) => m.toJson()).toList(),
      };

  bool get isUnassigned => id == null;

  String get displayName => isUnassigned ? 'No account manager' : name;

  /// Sum of months [from]..[to] (indexes into [months], inclusive).
  ({double amount, int receipts}) sumOf(int from, int to) {
    var amount = 0.0, receipts = 0;
    for (var i = from; i <= to && i < months.length; i++) {
      if (i < 0) continue;
      amount += months[i].amount;
      receipts += months[i].receiptCount;
    }
    return (amount: amount, receipts: receipts);
  }
}

class CollectionsMonthwise {
  final CollectionFinancialYear financialYear;

  /// "all" (management) or "team".
  final String scope;

  /// Set when the call was narrowed to one person.
  final int? accountManagerId;
  final DateTime? currentMonth;

  /// April → March, totals for everyone in scope.
  final List<CollectionMonth> months;
  final double totalAmount;
  final int totalReceipts;

  /// One row per person, highest first.
  final List<CollectionPerson> byAccountManager;

  const CollectionsMonthwise({
    this.financialYear = const CollectionFinancialYear(),
    this.scope = '',
    this.accountManagerId,
    this.currentMonth,
    this.months = const [],
    this.totalAmount = 0,
    this.totalReceipts = 0,
    this.byAccountManager = const [],
  });

  factory CollectionsMonthwise.fromJson(Map<String, dynamic> j) {
    final fy = j['financialYear'];
    final total = j['total'];
    return CollectionsMonthwise(
      financialYear: fy is Map ? CollectionFinancialYear.fromJson(fy.cast<String, dynamic>()) : const CollectionFinancialYear(),
      scope: j['scope']?.toString() ?? '',
      accountManagerId: _intOrNull(j['accountManagerId']),
      currentMonth: _day(j['currentMonth']),
      months: _maps(j['months']).map(CollectionMonth.fromJson).toList(),
      totalAmount: total is Map ? _num(total['amount']) : _num(total),
      totalReceipts: total is Map ? _int(total['receiptCount']) : 0,
      byAccountManager: _maps(j['byAccountManager']).map(CollectionPerson.fromJson).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'financialYear': financialYear.toJson(),
        'scope': scope,
        'accountManagerId': accountManagerId,
        'currentMonth': currentMonth?.toIso8601String().substring(0, 10),
        'months': months.map((m) => m.toJson()).toList(),
        'total': {'amount': totalAmount, 'receiptCount': totalReceipts},
        'byAccountManager': byAccountManager.map((p) => p.toJson()).toList(),
      };

  bool get isCompanyWide => scope.toLowerCase() == 'all';

  /// Index of the current month in [months]; for a past year (no month
  /// matches) the last month, so the whole year counts.
  int get currentIndex {
    final c = currentMonth;
    if (c != null) {
      final i = months.indexWhere((m) => m.month?.year == c.year && m.month?.month == c.month);
      if (i >= 0) return i;
    }
    return months.isEmpty ? 0 : months.length - 1;
  }

  /// True when today's month is one of [months] (this financial year).
  bool get hasCurrentMonth {
    final c = currentMonth;
    return c != null && months.any((m) => m.month?.year == c.year && m.month?.month == c.month);
  }

  /// True for months after the current one (nothing collected yet).
  bool isFuture(int index) {
    final c = currentMonth, m = index < months.length ? months[index].month : null;
    if (c == null || m == null) return false;
    return DateTime(m.year, m.month).isAfter(DateTime(c.year, c.month));
  }
}
