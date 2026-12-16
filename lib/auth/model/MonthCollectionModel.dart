/// This month's totals for the home card (GET /api/mobile/collections/current-month).
/// "billing" = invoices raised this month (incl. GST); "collection" = money
/// received this month. Separate measures: shown side by side.
class MonthCollection {
  /// First day of the month.
  final DateTime? month;

  /// "Dec 2026".
  final String monthLabel;

  /// "all" (company-wide, management) or "team" (own schools + reporting line).
  final String scope;
  final double billing;
  final double collection;

  const MonthCollection({
    this.month,
    this.monthLabel = '',
    this.scope = '',
    this.billing = 0,
    this.collection = 0,
  });

  static double _num(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString().replaceAll(',', '').trim() ?? '') ?? 0;
  }

  factory MonthCollection.fromJson(Map<String, dynamic> json) => MonthCollection(
        month: DateTime.tryParse(json['month']?.toString() ?? ''),
        monthLabel: json['monthLabel']?.toString() ?? '',
        scope: json['scope']?.toString() ?? '',
        billing: _num(json['billing']),
        collection: _num(json['collection']),
      );

  Map<String, dynamic> toJson() => {
        'month': month?.toIso8601String().substring(0, 10),
        'monthLabel': monthLabel,
        'scope': scope,
        'billing': billing,
        'collection': collection,
      };

  /// Nothing billed and nothing collected: the home card is hidden.
  bool get isEmpty => billing <= 0 && collection <= 0;

  bool get isCompanyWide => scope.toLowerCase() == 'all';
}
