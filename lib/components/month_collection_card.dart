import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/model/MonthCollectionModel.dart';
import '../utils/inr_format.dart';
import '../viewModel/collections_viewmodel.dart';
import 'app_motion.dart';

String _full(double v) => inrFull(v);

// Card colours: deep blue → brand blue → teal, white text.
const _gradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF1E3A8A), Color(0xFF1D4ED8), Color(0xFF0891B2)],
);
const _billingBar = Colors.white;
const _collectionBar = Color(0xFF86EFAC);
const _factIcon = Color(0xFFFFD36B);
final _soft = Colors.white.withValues(alpha: 0.78);

/// Home section: this month's billing and collection in one card.
/// Hidden while loading, on error, and when both are zero.
class MonthCollectionSection extends ConsumerWidget {
  const MonthCollectionSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(monthCollectionProvider).value;
    final show = data != null && !data.isEmpty;
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: show
          ? AppEntrance(
              index: 3,
              delay: const Duration(milliseconds: 120),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: MonthCollectionCard(data: data),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}

class MonthCollectionCard extends StatelessWidget {
  final MonthCollection data;
  const MonthCollectionCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    Widget fact(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Icon(icon, size: 13, color: _factIcon),
              const SizedBox(width: 5),
              Expanded(
                child: Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, height: 1.25, fontWeight: FontWeight.w600, color: Colors.white)),
              ),
            ],
          ),
        );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 12),
      decoration: BoxDecoration(
        gradient: _gradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Color(0x331D4ED8), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 15, color: _soft),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  ['This month', data.monthLabel].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _soft, letterSpacing: 0.3),
                ),
              ),
              SizedBox(
                width: 32,
                height: 32,
                child: IconButton(
                  tooltip: 'What do these mean?',
                  padding: EdgeInsets.zero,
                  onPressed: () => _showHelp(context),
                  icon: Icon(Icons.info_outline_rounded, size: 18, color: _soft),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          // Bars + headline number and facts
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _Bars(billing: data.billing, collection: data.collection, animate: animate),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(data.collection <= 0 ? 'No payments received yet' : 'Collected',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _soft)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: animate ? 0 : data.collection, end: data.collection),
                          duration: const Duration(milliseconds: 900),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, _) => Text(
                            _full(v),
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 24,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      fact(Icons.receipt_long_rounded, 'Billed: ${_full(data.billing)}'),
                      fact(Icons.groups_rounded, data.isCompanyWide ? 'Whole company' : 'Your schools and your team'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showHelp(BuildContext context) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('This month'),
          content: const Text(
            'Billing: invoices raised this month (proforma and tax invoice, including GST).\n\n'
            'Collection: payments received this month, by the date the money came in.\n\n'
            'They are separate measures: money collected this month can be for invoices from earlier months.',
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
}

/// Two vertical bars on one scale, value above and label below each.
class _Bars extends StatelessWidget {
  final double billing;
  final double collection;
  final bool animate;
  const _Bars({required this.billing, required this.collection, required this.animate});

  static const _height = 78.0, _barWidth = 24.0, _valueH = 17.0, _labelH = 15.0;

  @override
  Widget build(BuildContext context) {
    final top = math.max(1.0, math.max(billing, collection));
    const barMax = _height - _valueH - _labelH;

    Widget column(double v, Color c, String label) => SizedBox(
          width: _barWidth + 26,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SizedBox(
                height: _valueH,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(inrShort(v),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
              ),
              SizedBox(
                width: _barWidth,
                height: barMax,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(_barWidth / 4),
                      ),
                    ),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: animate ? 0 : v / top, end: v / top),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, f, _) => Container(
                        height: math.max(v > 0 ? 3.0 : 0.0, barMax * f),
                        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(_barWidth / 4)),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: _labelH,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: _soft)),
                  ),
                ),
              ),
            ],
          ),
        );

    return Semantics(
      label: 'Billing ${_full(billing)}, collection ${_full(collection)}',
      excludeSemantics: true,
      child: SizedBox(
        height: _height,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            column(billing, _billingBar, 'Billing'),
            column(collection, _collectionBar, 'Collection'),
          ],
        ),
      ),
    );
  }
}
