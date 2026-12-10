import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../auth/model/RevenueTrackerModel.dart';
import '../../../utils/inr_format.dart';
import '../../collections/widget/collections_widgets.dart';

// Variance colours: ahead of budget green, behind red, no budget grey.
const revAhead = Color(0xFF15803D);
const revAheadBg = Color(0xFFDCFCE7);
const revBehind = Color(0xFFB91C1C);
const revBehindBg = Color(0xFFFEE2E2);
const revPending = Color(0xFFD97706);

IconData revSectionIcon(RevenueSection s) => switch (s) {
      RevenueSection.billing => Icons.receipt_long_rounded,
      RevenueSection.collection => Icons.account_balance_wallet_rounded,
      RevenueSection.pending => Icons.hourglass_bottom_rounded,
    };

/// "+4.2%" green / "−10.7%" red / "—" grey.
class RevVarianceChip extends StatelessWidget {
  final double? pct;

  /// White-on-gradient look for the summary card.
  final bool onDark;
  const RevVarianceChip({super.key, required this.pct, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final p = pct;
    final (Color fg, Color bg, IconData? icon) = p == null || (p * 10).round() == 0
        ? (colMuted, const Color(0xFFF1F3F7), null)
        : p > 0
            ? (revAhead, revAheadBg, Icons.trending_up_rounded)
            : (revBehind, revBehindBg, Icons.trending_down_rounded);
    return Semantics(
      label: p == null
          ? 'No budget'
          : (p * 10).round() == 0
              ? 'On budget'
              : '${p > 0 ? 'Ahead of' : 'Behind'} budget by ${formatVariance(p.abs())}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: onDark ? Colors.white : bg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 3)],
            Text(formatVariance(p), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: fg)),
          ],
        ),
      ),
    );
  }
}

/// The year for one section, on the blue gradient.
class RevSummaryCard extends StatelessWidget {
  final RevenueTracker data;
  final RevenueSection section;
  const RevSummaryCard({super.key, required this.data, required this.section});

  @override
  Widget build(BuildContext context) {
    final t = data.totals;
    final soft = Colors.white.withValues(alpha: 0.78);
    final actual = t.actualFor(section);
    final budget = t.budgetFor(section);
    final animate = !colReduceMotion(context);
    final title = switch (section) {
      RevenueSection.billing => 'Billed',
      RevenueSection.collection => 'Collected',
      RevenueSection.pending => 'Pending to collect',
    };
    final note = switch (section) {
      RevenueSection.billing =>
        'Proforma ${inrShort(t.actualBilling.proforma)} · Tax invoices ${inrShort(t.actualBilling.active)}',
      RevenueSection.collection => 'Receipts by the date the money was received',
      RevenueSection.pending => 'Still unpaid today on this year\'s invoices (after TDS, waivers and credit notes)',
    };

    Widget box(String label, Widget value) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: soft)),
                const SizedBox(height: 4),
                value,
              ],
            ),
          ),
        );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(gradient: colHeroGradient, borderRadius: BorderRadius.circular(22), boxShadow: colHeroGlow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(revSectionIcon(section), size: 17, color: soft),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  [title, data.financialYear.label].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: soft, letterSpacing: 0.3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              key: ValueKey('${section.name}-$actual'),
              tween: Tween(begin: animate ? 0 : actual, end: actual),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => Text(
                inrFull(v),
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 32,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(note, style: const TextStyle(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w600, color: Colors.white)),
          if (section != RevenueSection.pending) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                box(
                  'Budget',
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(budget == null ? 'Not set' : inrFull(budget),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
                const SizedBox(width: 10),
                box('Variance', Align(alignment: Alignment.centerLeft, child: RevVarianceChip(pct: t.varianceFor(section), onDark: true))),
              ],
            ),
            const SizedBox(height: 8),
            Text('Variance counts only the months that have a budget.',
                style: TextStyle(fontSize: 11, color: soft)),
          ],
        ],
      ),
    );
  }
}

/// Actual per month as bars; the budget as a dark tick on each bar.
class RevMonthChart extends StatelessWidget {
  final RevenueTracker data;
  final RevenueSection section;
  final ValueChanged<int> onTapMonth;

  const RevMonthChart({super.key, required this.data, required this.section, required this.onTapMonth});

  static const _area = 130.0;

  @override
  Widget build(BuildContext context) {
    final rows = data.rows;
    var top = 0.0;
    for (final r in rows) {
      top = math.max(top, math.max(r.actualFor(section), r.budgetFor(section) ?? 0));
    }
    final ci = data.currentIndex;
    final animate = !colReduceMotion(context);
    final color = section == RevenueSection.pending ? revPending : colAccent;
    final hasBudget = rows.any((r) => r.budgetFor(section) != null);

    return ColCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bar_chart_rounded, size: 18, color: color),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('Month by month', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: colInk)),
              ),
              if (hasBudget) ...[
                Container(width: 14, height: 3, decoration: BoxDecoration(color: colInk, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 5),
                const Text('Budget', style: TextStyle(fontSize: 11.5, color: colMuted)),
              ],
            ],
          ),
          const SizedBox(height: 2),
          const Text('Tap a bar to jump to that month.', style: TextStyle(fontSize: 12, color: colMuted)),
          const SizedBox(height: 12),
          SizedBox(
            height: _area + 22,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < rows.length; i++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: '${rows[i].monthLabel}: ${inrFull(rows[i].actualFor(section))}',
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onTapMonth(i);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2.5),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              SizedBox(
                                height: _area,
                                child: Stack(
                                  alignment: Alignment.bottomCenter,
                                  children: [
                                    Container(
                                      decoration: BoxDecoration(
                                        color: i == ci ? colTint : const Color(0xFFF3F5F9),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                    TweenAnimationBuilder<double>(
                                      key: ValueKey(section),
                                      tween: Tween(begin: animate ? 0 : 1, end: 1),
                                      duration: const Duration(milliseconds: 800),
                                      curve: Curves.easeOutCubic,
                                      builder: (_, f, _) {
                                        final v = rows[i].actualFor(section);
                                        return Container(
                                          height: top <= 0 ? 0 : math.max(v > 0 ? 3.0 : 0.0, _area * v / top * f),
                                          decoration: BoxDecoration(
                                            color: i == ci ? color : color.withValues(alpha: 0.35),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                        );
                                      },
                                    ),
                                    if (rows[i].budgetFor(section) case final b? when top > 0)
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: (_area * b / top - 1.5).clamp(0.0, _area - 3),
                                        child: Container(
                                          height: 3,
                                          decoration:
                                              BoxDecoration(color: colInk, borderRadius: BorderRadius.circular(2)),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 16,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    rows[i].month == null
                                        ? rows[i].monthLabel
                                        : DateFormat('MMM').format(rows[i].month!),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: i == ci ? FontWeight.w800 : FontWeight.w500,
                                      color: data.isFuture(i)
                                          ? const Color(0xFFB0B7C3)
                                          : (i == ci ? color : colMuted),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One month of one section.
class RevMonthCard extends StatelessWidget {
  final RevenueRow row;
  final RevenueSection section;
  final bool current;
  final bool future;

  /// Largest pending in the year (pending bars are relative to it).
  final double maxPending;

  const RevMonthCard({
    super.key,
    required this.row,
    required this.section,
    required this.current,
    required this.future,
    required this.maxPending,
  });

  @override
  Widget build(BuildContext context) {
    final actual = row.actualFor(section);
    final budget = row.budgetFor(section);
    final isPending = section == RevenueSection.pending;
    final color = isPending ? revPending : colAccent;
    final double progress = isPending
        ? (maxPending <= 0 ? 0 : actual / maxPending)
        : (budget == null || budget <= 0 ? 0 : actual / budget);
    final over = !isPending && budget != null && budget > 0 && actual > budget;
    final detail = switch (section) {
      RevenueSection.billing =>
        'Proforma ${inrShort(row.actualBilling.proforma)} (${row.actualBilling.proformaCount}) · '
            'Tax invoice ${inrShort(row.actualBilling.active)} (${row.actualBilling.activeCount})',
      RevenueSection.collection => receiptsText(row.receiptCount),
      RevenueSection.pending => 'Unpaid today on invoices raised in ${row.monthLabel}',
    };

    return Opacity(
      opacity: future && actual <= 0 ? 0.55 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(
          color: current ? colTint : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: current ? colAccent.withValues(alpha: 0.4) : colLine, width: current ? 1.4 : 1),
          boxShadow: colShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(row.monthLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: colInk)),
                      ),
                      if (current) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: colAccent, borderRadius: BorderRadius.circular(20)),
                          child: const Text('THIS MONTH',
                              style: TextStyle(
                                  fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.4)),
                        ),
                      ],
                      if (!isPending && row.editCount > 0)
                        SizedBox(
                          width: 30,
                          height: 26,
                          child: IconButton(
                            tooltip: 'Budget history',
                            padding: EdgeInsets.zero,
                            onPressed: () => _showBudgetInfo(context, row),
                            icon: const Icon(Icons.info_outline_rounded, size: 17, color: colMuted),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!isPending) ...[const SizedBox(width: 6), RevVarianceChip(pct: row.varianceFor(section))],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(isPending ? 'Pending' : 'Actual', style: const TextStyle(fontSize: 11.5, color: colMuted)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(inrFull(actual),
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: colInk)),
                      ),
                    ],
                  ),
                ),
                if (!isPending)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('Budget', style: TextStyle(fontSize: 11.5, color: colMuted)),
                      Text(budget == null ? '—' : inrFull(budget),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colBody)),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: const Color(0xFFE8EDF6),
                valueColor: AlwaysStoppedAnimation(over ? revAhead : color),
              ),
            ),
            const SizedBox(height: 6),
            Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: colMuted)),
          ],
        ),
      ),
    );
  }

  static void _showBudgetInfo(BuildContext context, RevenueRow r) {
    final when = r.budgetUpdatedAt == null ? '' : DateFormat('d MMM yyyy, h:mm a').format(r.budgetUpdatedAt!);
    final by = r.budgetUpdatedByName;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Budget for ${r.monthLabel}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: colInk)),
              const SizedBox(height: 10),
              Text('Changed ${r.editCount} time${r.editCount == 1 ? '' : 's'}.',
                  style: const TextStyle(fontSize: 14, color: colBody)),
              if (by.isNotEmpty || when.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Last updated${by.isNotEmpty ? ' by $by' : ''}${when.isNotEmpty ? ' on $when' : ''}.',
                  style: const TextStyle(fontSize: 14, color: colBody),
                ),
              ],
              const SizedBox(height: 12),
              Text('Billing budget: ${r.budgetBilling == null ? 'not set' : inrFull(r.budgetBilling!)}',
                  style: const TextStyle(fontSize: 13.5, color: colMuted)),
              Text('Collection budget: ${r.budgetCollection == null ? 'not set' : inrFull(r.budgetCollection!)}',
                  style: const TextStyle(fontSize: 13.5, color: colMuted)),
            ],
          ),
        ),
      ),
    );
  }
}
