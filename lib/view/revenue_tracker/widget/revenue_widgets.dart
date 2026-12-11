import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../auth/model/RevenueTrackerModel.dart';
import '../../../components/master_detail.dart';
import '../../../utils/inr_format.dart';
import '../../collections/widget/collections_widgets.dart';

// Variance colours: ahead of budget green, behind red, no budget grey.
const revAhead = Color(0xFF15803D);
const revAheadBg = Color(0xFFDCFCE7);
const revBehind = Color(0xFFB91C1C);
const revBehindBg = Color(0xFFFEE2E2);

// Section colours, as on the web dashboard.
const revBilling = Color(0xFF4338CA);
const revBillingSoft = Color(0xFFEEF2FF);
const revCollection = Color(0xFF15803D);
const revCollectionSoft = Color(0xFFECFDF3);
const revPending = Color(0xFFC2410C);
const revPendingSoft = Color(0xFFFFF4EA);

const _future = Color(0xFF9CA3AF);
const _tabular = [FontFeature.tabularFigures()];

Color revSectionColor(RevenueSection s) => switch (s) {
  RevenueSection.billing => revBilling,
  RevenueSection.collection => revCollection,
  RevenueSection.pending => revPending,
};

Color revSectionSoft(RevenueSection s) => switch (s) {
  RevenueSection.billing => revBillingSoft,
  RevenueSection.collection => revCollectionSoft,
  RevenueSection.pending => revPendingSoft,
};

IconData revSectionIcon(RevenueSection s) => switch (s) {
  RevenueSection.billing => Icons.receipt_long_rounded,
  RevenueSection.collection => Icons.account_balance_wallet_rounded,
  RevenueSection.pending => Icons.hourglass_bottom_rounded,
};

// ── Month strip ─────────────────────────────────────────────────────────

/// "Full year" then one chip per month, across the top. Keeps the selected
/// chip in view.
class RevMonthStrip extends StatefulWidget {
  final RevenueTracker data;

  /// 0 = Full year, i + 1 = rows[i].
  final int selected;
  final ValueChanged<int> onSelect;

  const RevMonthStrip({super.key, required this.data, required this.selected, required this.onSelect});

  @override
  State<RevMonthStrip> createState() => _RevMonthStripState();
}

class _RevMonthStripState extends State<RevMonthStrip> {
  final _keys = <int, GlobalKey>{};

  GlobalKey _key(int i) => _keys.putIfAbsent(i, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _reveal(animate: false);
  }

  @override
  void didUpdateWidget(RevMonthStrip old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal(animate: true);
  }

  void _reveal({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[widget.selected]?.currentContext;
      if (!mounted || ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        duration: animate && !colReduceMotion(context) ? const Duration(milliseconds: 300) : Duration.zero,
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.data.rows;
    final ci = widget.data.currentIndex;
    return SizedBox(
      height: 58,
      child: Row(
        children: [
          // Full year stays put while the months scroll.
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: _chip(0, top: 'Overview', bottom: 'Full year', current: false, future: false),
          ),
          Container(width: 1, height: 34, color: colLine),
          const SizedBox(width: 8),
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 16),
              children: [
                for (var i = 0; i < rows.length; i++)
                  _chip(
                    i + 1,
                    top: rows[i].month == null ? rows[i].monthLabel : DateFormat('MMM').format(rows[i].month!),
                    bottom: rows[i].month == null ? '' : DateFormat('yyyy').format(rows[i].month!),
                    current: i == ci,
                    future: widget.data.isFuture(i),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(int index, {required String top, required String bottom, required bool current, required bool future}) {
    final on = index == widget.selected;
    final fg = on ? Colors.white : (future ? _future : colInk);
    return Padding(
      key: _key(index),
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: on,
        label: '$top $bottom${current ? ', this month' : ''}',
        excludeSemantics: true,
        child: Material(
          color: on ? colAccent : Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onSelect(index);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: index == 0 ? 80 : 58,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: on ? colAccent : (current ? colAccent.withValues(alpha: 0.5) : colLine)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      top,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: fg),
                    ),
                    const SizedBox(height: 1),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (current) ...[
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(color: on ? Colors.white : colAccent, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 3),
                        ],
                        Text(
                          bottom,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: on ? Colors.white.withValues(alpha: 0.85) : colMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Overview (the full year) ────────────────────────────────────────────

/// The year at a glance: totals, a month-by-month chart and every month
/// with all its numbers. Tapping a month opens it.
class RevOverview extends StatefulWidget {
  final RevenueTracker data;
  final ValueChanged<int> onOpenMonth;
  final Future<void> Function() onRefresh;

  const RevOverview({super.key, required this.data, required this.onOpenMonth, required this.onRefresh});

  @override
  State<RevOverview> createState() => _RevOverviewState();
}

class _RevOverviewState extends State<RevOverview> {
  RevenueSection _chart = RevenueSection.billing;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final side = pageSide(context);
    final ci = data.currentIndex;
    return RefreshIndicator(
      color: colAccent,
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(side, 6, side, 96 + MediaQuery.paddingOf(context).bottom),
        children: [
          RevHeroCard(data: data),
          const SizedBox(height: 16),
          RevMonthChart(
            data: data,
            section: _chart,
            onSection: (s) => setState(() => _chart = s),
            onTapMonth: widget.onOpenMonth,
          ),
          const SizedBox(height: 20),
          const ColSectionTitle('All months'),
          for (var i = 0; i < data.rows.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: RevBreakdownCard(
                row: data.rows[i],
                title: data.rows[i].monthLabel,
                current: i == ci,
                future: data.isFuture(i),
                onTap: () => widget.onOpenMonth(i),
              ),
            ),
          RevBreakdownCard(
            row: data.totals,
            title: data.financialYear.label.isEmpty ? 'Total' : 'Total · ${data.financialYear.label}',
            isTotal: true,
          ),
          const SizedBox(height: 6),
          const Text(
            'Variance in the total counts only the months that have a budget.',
            style: TextStyle(fontSize: 11.5, color: colMuted),
          ),
          const SizedBox(height: 4),
          Center(
            child: TextButton.icon(
              onPressed: () => showRevHelp(context),
              icon: const Icon(Icons.help_outline_rounded, size: 18),
              label: const Text('What do these numbers mean?'),
              style: TextButton.styleFrom(foregroundColor: colMuted),
            ),
          ),
        ],
      ),
    );
  }
}

/// Year totals on the blue gradient: Billing big, then Collection and
/// Pending; each budget variance stays within its own measure.
class RevHeroCard extends StatelessWidget {
  final RevenueTracker data;
  const RevHeroCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final t = data.totals;
    final soft = Colors.white.withValues(alpha: 0.78);
    final animate = !colReduceMotion(context);
    final fy = data.financialYear.label;

    Widget onDarkVariance(double? p) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Text(
        formatVariance(p),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: p == null || (p * 10).round() == 0 ? colMuted : (p > 0 ? revAhead : revBehind),
        ),
      ),
    );

    Widget tile(String label, double value, String sub, {double? variance, bool showVariance = false}) => Expanded(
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
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: soft),
                  ),
                ),
                if (showVariance) onDarkVariance(variance),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                inrFull(value),
                maxLines: 1,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
              ),
            ),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: soft),
            ),
          ],
        ),
      ),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        gradient: colHeroGradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: colHeroGlow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long_rounded, size: 17, color: soft),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  fy.isEmpty ? 'Billed this year' : 'Billed in $fy',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: soft, letterSpacing: 0.3),
                ),
              ),
              onDarkVariance(t.billingVariancePct),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              key: ValueKey(t.actualBilling.total),
              tween: Tween(begin: animate ? 0 : t.actualBilling.total, end: t.actualBilling.total),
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
                  fontFeatures: _tabular,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [
              'Budget ${t.budgetBilling == null ? 'not set' : inrFull(t.budgetBilling!)}',
              'Proforma ${inrShort(t.actualBilling.proforma)}',
              'Tax invoices ${inrShort(t.actualBilling.active)}',
            ].join(' · '),
            style: const TextStyle(fontSize: 12.5, height: 1.35, fontWeight: FontWeight.w600, color: Colors.white),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              tile(
                'Collected',
                t.actualCollection,
                t.budgetCollection == null ? 'No budget' : 'Budget ${inrShort(t.budgetCollection!)}',
                variance: t.collectionVariancePct,
                showVariance: true,
              ),
              const SizedBox(width: 10),
              tile('Pending', t.pendingToCollect, 'Still to collect'),
            ],
          ),
          const SizedBox(height: 8),
          Text('Variance counts only the months that have a budget.', style: TextStyle(fontSize: 11, color: soft)),
        ],
      ),
    );
  }
}

/// Stock-market style chart: a smooth line with a gradient fill through the
/// months so far, the budget as dashed marks, price-style axis on the right.
/// Touch or drag to move the crosshair; the header shows that month and its
/// change from the month before. Chips switch the measure.
class RevMonthChart extends StatefulWidget {
  final RevenueTracker data;
  final RevenueSection section;
  final ValueChanged<RevenueSection> onSection;
  final ValueChanged<int> onTapMonth;

  const RevMonthChart({
    super.key,
    required this.data,
    required this.section,
    required this.onSection,
    required this.onTapMonth,
  });

  @override
  State<RevMonthChart> createState() => _RevMonthChartState();
}

class _RevMonthChartState extends State<RevMonthChart> {
  /// Crosshair month; null = the latest month with figures.
  int? _sel;

  static const _height = 200.0;

  /// Last month the line reaches (months after this month haven't happened).
  int get _last {
    final rows = widget.data.rows;
    for (var i = rows.length - 1; i >= 0; i--) {
      if (!widget.data.isFuture(i)) return i;
    }
    return rows.length - 1;
  }

  int get _selected {
    final ci = widget.data.currentIndex;
    return (_sel ?? (ci >= 0 ? ci : _last)).clamp(0, widget.data.rows.length - 1);
  }

  void _pick(Offset local, double width) {
    final n = widget.data.rows.length;
    if (n == 0) return;
    final plotW = width - _RevLinePainter.padLeft - _RevLinePainter.padRight;
    final step = n == 1 ? plotW : plotW / (n - 1);
    final i = ((local.dx - _RevLinePainter.padLeft) / step).round().clamp(0, n - 1);
    if (i != _selected) HapticFeedback.selectionClick();
    setState(() => _sel = i);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final rows = data.rows;
    final section = widget.section;
    final color = revSectionColor(section);
    final sel = _selected;
    final last = _last;
    final values = [for (final r in rows) r.actualFor(section)];
    final budgets = [for (final r in rows) r.budgetFor(section)];
    final row = rows[sel];
    final v = values[sel];
    final future = data.isFuture(sel);

    // Change from the month before (pending going up is bad news).
    final prev = sel > 0 ? values[sel - 1] : null;
    final diff = prev == null || future ? null : v - prev;
    final good = diff == null ? true : (section == RevenueSection.pending ? diff <= 0 : diff >= 0);
    final changeColor = diff == null || diff == 0 ? colMuted : (good ? revAhead : revBehind);

    // High / low / average over the months so far.
    final sofar = values.sublist(0, last + 1);
    var hi = 0, lo = 0;
    for (var i = 0; i < sofar.length; i++) {
      if (sofar[i] > sofar[hi]) hi = i;
      if (sofar[i] < sofar[lo]) lo = i;
    }
    final avg = sofar.isEmpty ? 0.0 : sofar.reduce((a, b) => a + b) / sofar.length;
    String short(int i) => rows[i].month == null ? rows[i].monthLabel : DateFormat('MMM').format(rows[i].month!);

    return ColCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in RevenueSection.values)
                ChoiceChip(
                  label: Text(s.label),
                  selected: s == section,
                  onSelected: (_) => widget.onSection(s),
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: s == section ? Colors.white : revSectionColor(s),
                  ),
                  selectedColor: revSectionColor(s),
                  backgroundColor: revSectionSoft(s),
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Ticker header: month, value, change.
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${section == RevenueSection.pending ? 'Pending' : section.label} · ${row.monthLabel}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: colMuted),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        inrFull(v),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 24,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: future ? _future : colInk,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (diff != null)
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  '${diff >= 0 ? '▲' : '▼'} ${inrShort(diff.abs())}'
                                  '${prev != null && prev > 0 ? ' (${formatVariance(diff / prev * 100)})' : ''}',
                              style: TextStyle(fontWeight: FontWeight.w800, color: changeColor),
                            ),
                            TextSpan(text: '  vs ${short(sel - 1)}'),
                          ],
                        ),
                        style: const TextStyle(fontSize: 12.5, color: colMuted, fontFeatures: _tabular),
                      )
                    else
                      Text(
                        future ? 'Upcoming month' : 'First month of the year',
                        style: const TextStyle(fontSize: 12.5, color: colMuted),
                      ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => widget.onTapMonth(sel),
                style: TextButton.styleFrom(
                  foregroundColor: color,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Open', style: TextStyle(fontWeight: FontWeight.w700)),
                    Icon(Icons.chevron_right_rounded, size: 18),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (_, box) => Semantics(
              label:
                  '${section.label} by month: '
                  '${[for (var i = 0; i <= last; i++) '${rows[i].monthLabel} ${inrShort(values[i])}'].join(', ')}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _pick(d.localPosition, box.maxWidth),
                onHorizontalDragStart: (d) => _pick(d.localPosition, box.maxWidth),
                onHorizontalDragUpdate: (d) => _pick(d.localPosition, box.maxWidth),
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(section),
                  tween: Tween(begin: colReduceMotion(context) ? 1 : 0, end: 1),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, t, _) => CustomPaint(
                    size: Size(box.maxWidth, _height),
                    painter: _RevLinePainter(
                      values: values,
                      budgets: budgets,
                      labels: [for (var i = 0; i < rows.length; i++) short(i)],
                      last: last,
                      selected: sel,
                      current: data.currentIndex,
                      color: color,
                      reveal: t,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(width: 14, height: 2.5, color: color),
              const SizedBox(width: 5),
              const Text('Actual', style: TextStyle(fontSize: 11.5, color: colMuted)),
              if (budgets.any((b) => b != null)) ...[
                const SizedBox(width: 14),
                const _DashLegend(),
                const SizedBox(width: 5),
                const Text('Budget', style: TextStyle(fontSize: 11.5, color: colMuted)),
              ],
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Drag to explore',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 11.5, color: _future),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _ChartStat(label: 'High', value: inrShort(sofar[hi]), sub: short(hi), color: revAhead),
              const SizedBox(width: 8),
              _ChartStat(label: 'Low', value: inrShort(sofar[lo]), sub: short(lo), color: revBehind),
              const SizedBox(width: 8),
              _ChartStat(label: 'Avg / month', value: inrShort(avg), sub: '${sofar.length} months', color: color),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashLegend extends StatelessWidget {
  const _DashLegend();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(width: 2),
        Container(width: 4, height: 2.5, color: colInk),
      ],
    ],
  );
}

class _ChartStat extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final Color color;
  const _ChartStat({required this.label, required this.value, required this.sub, required this.color});

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(color: const Color(0xFFF6F7FA), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: colMuted),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color, fontFeatures: _tabular),
            ),
          ),
          Text(sub, maxLines: 1, style: const TextStyle(fontSize: 10.5, color: _future)),
        ],
      ),
    ),
  );
}

class _RevLinePainter extends CustomPainter {
  final List<double> values;
  final List<double?> budgets;
  final List<String> labels;
  final int last;
  final int selected;
  final int current;
  final Color color;

  /// 0 → 1 while the line draws in.
  final double reveal;

  _RevLinePainter({
    required this.values,
    required this.budgets,
    required this.labels,
    required this.last,
    required this.selected,
    required this.current,
    required this.color,
    required this.reveal,
  });

  static const padLeft = 8.0;
  static const padRight = 50.0;
  static const padTop = 10.0;
  static const padBottom = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n == 0) return;
    final plotW = size.width - padLeft - padRight;
    final plotH = size.height - padTop - padBottom;
    final bottom = padTop + plotH;

    var top = 0.0;
    for (var i = 0; i < n; i++) {
      top = math.max(top, values[i]);
      top = math.max(top, budgets[i] ?? 0);
    }
    top = _niceCeil(top <= 0 ? 1 : top * 1.08);

    double x(int i) => padLeft + (n == 1 ? plotW / 2 : plotW * i / (n - 1));
    double y(double v) => bottom - plotH * (v / top).clamp(0.0, 1.0);

    // Grid and price-style axis on the right.
    final grid = Paint()
      ..color = const Color(0xFFE9ECF2)
      ..strokeWidth = 1;
    for (var g = 0; g <= 4; g++) {
      final v = top * g / 4;
      final gy = y(v);
      _dashedLine(canvas, Offset(padLeft, gy), Offset(padLeft + plotW, gy), grid, dash: 3, gap: 4);
      _text(canvas, inrShort(v), Offset(padLeft + plotW + 6, gy - 7), const TextStyle(fontSize: 10, color: colMuted));
    }

    // Month labels.
    for (var i = 0; i < n; i++) {
      final on = i == selected;
      _text(
        canvas,
        labels[i].length > 3 ? labels[i].substring(0, 3) : labels[i],
        Offset(x(i), bottom + 6),
        TextStyle(
          fontSize: 9.5,
          fontWeight: on || i == current ? FontWeight.w800 : FontWeight.w500,
          color: on ? color : (i > last ? _future : colMuted),
        ),
        center: true,
      );
    }

    // Budget marks.
    final budgetPaint = Paint()
      ..color = colInk.withValues(alpha: 0.75)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final half = (n == 1 ? plotW : plotW / (n - 1)) * 0.32;
    for (var i = 0; i < n; i++) {
      final b = budgets[i];
      if (b == null) continue;
      final by = y(b);
      _dashedLine(canvas, Offset(x(i) - half, by), Offset(x(i) + half, by), budgetPaint, dash: 4, gap: 3);
    }

    // The line, drawn in from the left.
    final pts = [for (var i = 0; i <= last; i++) Offset(x(i), y(values[i]))];
    if (pts.isEmpty) return;
    final line = _smooth(pts);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, padLeft + plotW * reveal + 6, size.height));
    final fill = Path.from(line)
      ..lineTo(pts.last.dx, bottom)
      ..lineTo(pts.first.dx, bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.30), color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, padTop, size.width, plotH)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();

    // Crosshair, dot and price tag at the selected month.
    final sx = x(selected);
    final sy = selected <= last ? y(values[selected]) : bottom;
    final cross = Paint()
      ..color = colInk.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    _dashedLine(canvas, Offset(sx, padTop), Offset(sx, bottom), cross, dash: 3, gap: 3);
    if (selected <= last) {
      _dashedLine(canvas, Offset(padLeft, sy), Offset(padLeft + plotW, sy), cross, dash: 3, gap: 3);
      canvas.drawCircle(Offset(sx, sy), 9, Paint()..color = color.withValues(alpha: 0.18));
      canvas.drawCircle(Offset(sx, sy), 5.5, Paint()..color = Colors.white);
      canvas.drawCircle(Offset(sx, sy), 4, Paint()..color = color);

      final tag = _layout(
        inrShort(values[selected]),
        const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white),
      );
      final tagW = math.max(tag.width + 10, padRight - 4);
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(math.min(padLeft + plotW + 2, size.width - tagW), sy - tag.height / 2 - 3, tagW, tag.height + 6),
        const Radius.circular(6),
      );
      canvas.drawRRect(r, Paint()..color = color);
      tag.paint(canvas, Offset(r.left + (r.width - tag.width) / 2, r.top + 3));
    }
  }

  /// Smooth curve that never overshoots (monotone cubic).
  static Path _smooth(List<Offset> p) {
    final path = Path()..moveTo(p.first.dx, p.first.dy);
    if (p.length == 1) return path;
    final n = p.length;
    final d = [for (var i = 0; i < n - 1; i++) (p[i + 1].dy - p[i].dy) / (p[i + 1].dx - p[i].dx)];
    final m = List<double>.filled(n, 0);
    m[0] = d[0];
    m[n - 1] = d[n - 2];
    for (var i = 1; i < n - 1; i++) {
      m[i] = d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2;
    }
    for (var i = 0; i < n - 1; i++) {
      if (d[i] == 0) {
        m[i] = 0;
        m[i + 1] = 0;
        continue;
      }
      final a = m[i] / d[i], b = m[i + 1] / d[i];
      final s = a * a + b * b;
      if (s > 9) {
        final t = 3 / math.sqrt(s);
        m[i] = t * a * d[i];
        m[i + 1] = t * b * d[i];
      }
    }
    for (var i = 0; i < n - 1; i++) {
      final h = (p[i + 1].dx - p[i].dx) / 3;
      path.cubicTo(
        p[i].dx + h,
        p[i].dy + m[i] * h,
        p[i + 1].dx - h,
        p[i + 1].dy - m[i + 1] * h,
        p[i + 1].dx,
        p[i + 1].dy,
      );
    }
    return path;
  }

  /// 1, 2, 2.5, 5 × 10^k at or above [v].
  static double _niceCeil(double v) {
    final mag = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    for (final f in [1.0, 2.0, 2.5, 5.0, 10.0]) {
      if (f * mag >= v) return f * mag;
    }
    return 10 * mag;
  }

  static TextPainter _layout(String s, TextStyle st) => TextPainter(
    text: TextSpan(text: s, style: st),
    textDirection: ui.TextDirection.ltr,
  )..layout();

  static void _text(Canvas c, String s, Offset at, TextStyle st, {bool center = false}) {
    final tp = _layout(s, st);
    tp.paint(c, center ? at - Offset(tp.width / 2, 0) : at);
  }

  static void _dashedLine(Canvas c, Offset a, Offset b, Paint p, {required double dash, required double gap}) {
    final len = (b - a).distance;
    if (len <= 0) return;
    final dir = (b - a) / len;
    for (var t = 0.0; t < len; t += dash + gap) {
      c.drawLine(a + dir * t, a + dir * math.min(t + dash, len), p);
    }
  }

  @override
  bool shouldRepaint(_RevLinePainter o) =>
      o.selected != selected || o.reveal != reveal || o.color != color || o.values != values || o.last != last;
}

// ── One month (or the year total), section by section ───────────────────

const _budgetBg = Color(0xFFFDFBEA);

/// One month with every column of the web dashboard, section by section:
/// Billing (Budget, Proforma, Active, Total, Variance), Collection (Budget,
/// Actual, Variance) and Pending (To be collected). Also used for the year
/// total.
class RevBreakdownCard extends StatelessWidget {
  final RevenueRow row;

  /// Card heading; null hides it (the month page has its own title).
  final String? title;
  final bool current;
  final bool future;
  final bool isTotal;
  final VoidCallback? onTap;

  const RevBreakdownCard({
    super.key,
    required this.row,
    this.title,
    this.current = false,
    this.future = false,
    this.isTotal = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final b = row.actualBilling;
    final empty = b.total <= 0 && row.actualCollection <= 0 && row.pendingToCollect <= 0;
    final dim = future && empty;
    final onBudgetInfo = !isTotal && row.editCount > 0 ? () => showRevBudgetInfo(context, row) : null;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: dim ? _future : colInk),
                  ),
                ),
                if (current) ...[const SizedBox(width: 8), const _Tag('THIS MONTH', colAccent)],
                const Spacer(),
                if (onTap != null) const Icon(Icons.chevron_right_rounded, color: colMuted),
              ],
            ),
          ),
        _Section(
          section: RevenueSection.billing,
          rows: [
            [
              _Cell.budget(row.budgetBilling, onInfo: onBudgetInfo),
              _Cell('Proforma', inrFull(b.proforma), sub: isTotal ? null : _count(b.proformaCount)),
              _Cell('Active', inrFull(b.active), sub: isTotal ? null : _count(b.activeCount)),
            ],
            [
              _Cell('Total', inrFull(b.total), strong: true),
              _Cell.variance(row.billingVariancePct),
              const _Cell.blank(),
            ],
          ],
          dim: dim,
        ),
        _Section(
          section: RevenueSection.collection,
          rows: [
            [
              _Cell.budget(row.budgetCollection, onInfo: onBudgetInfo),
              _Cell(
                'Actual',
                inrFull(row.actualCollection),
                strong: true,
                sub: isTotal ? null : receiptsText(row.receiptCount),
              ),
              _Cell.variance(row.collectionVariancePct),
            ],
          ],
          dim: dim,
        ),
        _Section(
          section: RevenueSection.pending,
          rows: [
            [
              _Cell(
                'To be collected',
                inrFull(row.pendingToCollect),
                strong: true,
                color: row.pendingToCollect > 0 ? revPending : null,
              ),
            ],
          ],
          dim: dim,
          last: true,
        ),
      ],
    );

    final card = Container(
      decoration: BoxDecoration(
        color: isTotal ? const Color(0xFFF3F5F9) : (current ? colTint : Colors.white),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: current ? colAccent.withValues(alpha: 0.4) : colLine, width: current ? 1.4 : 1),
        boxShadow: colShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap, child: content),
            ),
    );
    return card;
  }

  static String? _count(int n) => n <= 0 ? null : '$n invoice${n == 1 ? '' : 's'}';
}

/// A coloured section band (BILLING / COLLECTION / PENDING) and its cells,
/// three to a row.
class _Section extends StatelessWidget {
  final RevenueSection section;
  final List<List<_Cell>> rows;
  final bool dim;
  final bool last;

  const _Section({required this.section, required this.rows, required this.dim, this.last = false});

  @override
  Widget build(BuildContext context) {
    final color = revSectionColor(section);
    return Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: revSectionSoft(section),
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            child: Text(
              section.label.toUpperCase(),
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: color),
            ),
          ),
          for (final r in rows)
            Container(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFEDF0F5))),
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Expanded(child: i < r.length ? r[i].build(dim: dim) : const SizedBox.shrink()),
                  ],
                ),
              ),
            ),
          if (last) const SizedBox(height: 2),
        ],
      ),
    );
  }
}

/// One labelled figure, like a column of the dashboard table.
class _Cell {
  final String label;
  final String value;
  final String? sub;
  final bool strong;
  final Color? color;
  final bool isBudget;
  final VoidCallback? onInfo;
  final bool isBlank;

  /// Variance, for its colour and screen-reader label.
  final double? pct;
  final bool isVariance;

  const _Cell(this.label, this.value, {this.sub, this.strong = false, this.color})
    : isBudget = false,
      onInfo = null,
      isBlank = false,
      pct = null,
      isVariance = false;

  const _Cell.blank()
    : label = '',
      value = '',
      sub = null,
      strong = false,
      color = null,
      isBudget = false,
      onInfo = null,
      isBlank = true,
      pct = null,
      isVariance = false;

  _Cell.budget(double? v, {this.onInfo})
    : label = 'Budget',
      value = v == null ? '—' : inrFull(v),
      sub = 'incl. GST',
      strong = false,
      color = v == null ? _future : null,
      isBudget = true,
      isBlank = false,
      pct = null,
      isVariance = false;

  _Cell.variance(double? p)
    : label = 'Variance',
      value = formatVariance(p),
      sub = p == null ? 'no budget' : null,
      strong = true,
      color = p == null || (p * 10).round() == 0 ? _future : (p > 0 ? revAhead : revBehind),
      isBudget = false,
      onInfo = null,
      isBlank = false,
      pct = p,
      isVariance = true;

  Widget build({required bool dim}) {
    if (isBlank) return const SizedBox.shrink();
    final valueText = Text(
      value,
      maxLines: 1,
      style: TextStyle(
        fontSize: 15,
        fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
        color: dim ? _future : (color ?? colInk),
        fontFeatures: _tabular,
      ),
    );
    final p = pct;
    return Container(
      color: isBudget ? _budgetBg : null,
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: colMuted),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: isVariance
                      ? Semantics(
                          label: p == null
                              ? 'No budget'
                              : (p * 10).round() == 0
                              ? 'On budget'
                              : '${p > 0 ? 'Ahead of' : 'Behind'} budget by ${formatVariance(p.abs())}',
                          excludeSemantics: true,
                          child: valueText,
                        )
                      : valueText,
                ),
              ),
              if (onInfo != null)
                Tooltip(
                  message: 'Budget history',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onInfo,
                    child: const Padding(
                      padding: EdgeInsets.all(3),
                      child: Icon(Icons.info_outline_rounded, size: 16, color: revAhead),
                    ),
                  ),
                ),
            ],
          ),
          if (sub != null)
            Text(
              sub!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: _future),
            ),
        ],
      ),
    );
  }
}

/// One month on its own page.
class RevPeriodView extends StatelessWidget {
  final RevenueRow row;
  final String title;
  final bool current;
  final bool future;
  final Future<void> Function() onRefresh;

  const RevPeriodView({
    super.key,
    required this.row,
    required this.title,
    required this.onRefresh,
    this.current = false,
    this.future = false,
  });

  @override
  Widget build(BuildContext context) {
    final side = pageSide(context);
    return RefreshIndicator(
      color: colAccent,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(side, 6, side, 96 + MediaQuery.paddingOf(context).bottom),
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: colInk),
                ),
              ),
              if (current) ...[const SizedBox(width: 8), const _Tag('THIS MONTH', colAccent)],
              if (future) ...[const SizedBox(width: 8), const _Tag('UPCOMING', _future)],
            ],
          ),
          const SizedBox(height: 12),
          RevBreakdownCard(row: row, future: future),
          const SizedBox(height: 16),
          Center(
            child: TextButton.icon(
              onPressed: () => showRevHelp(context),
              icon: const Icon(Icons.help_outline_rounded, size: 18),
              label: const Text('What do these numbers mean?'),
              style: TextButton.styleFrom(foregroundColor: colMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
    child: Text(
      text,
      style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.4),
    ),
  );
}

/// Plain-language definitions, on demand.
void showRevHelp(BuildContext context) {
  Widget item(String title, String body) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$title: ',
            style: const TextStyle(fontWeight: FontWeight.w800, color: colInk),
          ),
          TextSpan(text: body),
        ],
      ),
      style: const TextStyle(fontSize: 14, height: 1.4, color: colBody),
    ),
  );
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'About these numbers',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: colInk),
            ),
            const SizedBox(height: 12),
            item(
              'Billing',
              'proforma + tax invoices (incl. GST), in the month each was first raised. '
                  'Discarded and cancelled invoices are left out.',
            ),
            item('Collection', 'receipts, by the date the money was received.'),
            item(
              'Pending',
              "what is still unpaid today on that month's invoices, after receipts, TDS, waivers and credit notes.",
            ),
            item(
              'Variance',
              '(actual − budget) ÷ budget. Green means ahead of budget, red means behind. '
                  'It shows "—" until a budget is entered.',
            ),
            const Text(
              'Billing, Collection and Pending are three separate measures; they are not compared with each other.',
              style: TextStyle(fontSize: 12.5, color: colMuted),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Who changed a month's budget, and when.
void showRevBudgetInfo(BuildContext context, RevenueRow r) {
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
            Text(
              'Budget for ${r.monthLabel}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: colInk),
            ),
            const SizedBox(height: 10),
            Text(
              'Changed ${r.editCount} time${r.editCount == 1 ? '' : 's'}.',
              style: const TextStyle(fontSize: 14, color: colBody),
            ),
            if (by.isNotEmpty || when.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Last updated${by.isNotEmpty ? ' by $by' : ''}${when.isNotEmpty ? ' on $when' : ''}.',
                style: const TextStyle(fontSize: 14, color: colBody),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Billing budget: ${r.budgetBilling == null ? 'not set' : inrFull(r.budgetBilling!)}',
              style: const TextStyle(fontSize: 13.5, color: colMuted),
            ),
            Text(
              'Collection budget: ${r.budgetCollection == null ? 'not set' : inrFull(r.budgetCollection!)}',
              style: const TextStyle(fontSize: 13.5, color: colMuted),
            ),
          ],
        ),
      ),
    ),
  );
}
