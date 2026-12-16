class Financialyearmodel {
  final int id;
  final String label;
  final String startDate;
  final String endDate;
  final bool isActive;

  Financialyearmodel({
    required this.id,
    required this.label,
    required this.startDate,
    required this.endDate,
    required this.isActive,
  });

  factory Financialyearmodel.fromJson(Map<String, dynamic> json) {
    return Financialyearmodel(
      id: json['id'] ?? 0,
      label: json['label'] ?? '',
      startDate: json['startDate'] ?? '',
      endDate: json['endDate'] ?? '',
      isActive: json['isActive'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label,
      'startDate': startDate,
      'endDate': endDate,
      'isActive': isActive,
    };
  }
}
class Paymentmodemodel {
  final String value;
  final String label;

  Paymentmodemodel({
    required this.value,
    required this.label,
  });

  factory Paymentmodemodel.fromJson(Map<String, dynamic> json) {
    return Paymentmodemodel(
      value: json['value'] ?? '',
      label: json['label'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'value': value,
      'label': label,
    };
  }
}
/// The year to select by default: the one whose start–end dates contain
/// today; else the one the backend marks active; else the year whose label
/// starts with this financial year (Apr–Mar, e.g. "2026-2027"); else the first.
/// Null only for an empty list.
Financialyearmodel? currentFinancialYear(List<Financialyearmodel> years, {DateTime? now}) {
  if (years.isEmpty) return null;
  final today = now ?? DateTime.now();
  final day = DateTime(today.year, today.month, today.day);
  for (final y in years) {
    final start = DateTime.tryParse(y.startDate), end = DateTime.tryParse(y.endDate);
    if (start == null || end == null) continue;
    final s = DateTime(start.year, start.month, start.day), e = DateTime(end.year, end.month, end.day);
    if (!day.isBefore(s) && !day.isAfter(e)) return y;
  }
  for (final y in years) {
    if (y.isActive) return y;
  }
  final startYear = today.month >= 4 ? today.year : today.year - 1;
  for (final y in years) {
    if (y.label.trim().startsWith('$startYear')) return y;
  }
  return years.first;
}
