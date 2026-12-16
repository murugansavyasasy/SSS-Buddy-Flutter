import 'package:intl/intl.dart';

final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

/// ₹ with Indian grouping, whole rupees: 8035776 → "₹80,35,776".
String inrFull(double v) => _inr.format(v);

/// ₹ in Indian short form: 8035776 → "₹80.4L", 123456789 → "₹12.3Cr",
/// 45600 → "₹45.6K", 100000 → "₹1L", 950 → "₹950".
String inrShort(double v) {
  String trim(double x) {
    final s = x.toStringAsFixed(x.abs() >= 100 ? 0 : 1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  final a = v.abs();
  if (a >= 1e7) return '₹${trim(v / 1e7)}Cr';
  if (a >= 1e5) return '₹${trim(v / 1e5)}L';
  if (a >= 1e3) return '₹${trim(v / 1e3)}K';
  return '₹${v.round()}';
}
