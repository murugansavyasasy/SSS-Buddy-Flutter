import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../auth/model/CollectionsMonthwiseModel.dart';
import '../../../utils/inr_format.dart';

// ─────────────────────────────────────────────────────────────────────────
// Collections & Leaderboard design kit: light page, white cards, deep
// blue → teal hero, medal colours for ranks.
// ─────────────────────────────────────────────────────────────────────────

const colPage = Color(0xFFF4F6FA);
const colInk = Color(0xFF111827);
const colBody = Color(0xFF374151);
const colMuted = Color(0xFF6B7280);
const colLine = Color(0xFFE3E7EF);
const colAccent = Color(0xFF2563EB);
const colAccentDeep = Color(0xFF1E3A8A);
const colAccentSoft = Color(0xFFBFD3FB);
const colTint = Color(0xFFECF2FE);
const colTeal = Color(0xFF0891B2);
const colGold = Color(0xFFFFD36B);
const colShadow = [
  BoxShadow(color: Color(0x0D111827), blurRadius: 18, offset: Offset(0, 6)),
  BoxShadow(color: Color(0x08111827), blurRadius: 3, offset: Offset(0, 1)),
];
const colHeroGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [colAccentDeep, Color(0xFF1D4ED8), colTeal],
);
const colHeroGlow = [BoxShadow(color: Color(0x401D4ED8), blurRadius: 16, offset: Offset(0, 6))];

const medalGold = Color(0xFFE6A700);
const medalSilver = Color(0xFF9AA5B1);
const medalBronze = Color(0xFFB8733A);
const rankUpColor = Color(0xFF1E8E4E);
const rankDownColor = Color(0xFFC93A3A);

/// Content never stretches wider than this on an iPad.
const double colMaxWidth = 760;

Color medalFor(int rank) => switch (rank) {
  1 => medalGold,
  2 => medalSilver,
  3 => medalBronze,
  _ => const Color(0xFF94A3B8),
};

String receiptsText(int n) => '$n receipt${n == 1 ? '' : 's'}';

String peopleText(int n) => '$n ${n == 1 ? 'person' : 'people'}';

/// First name for tight spots; skips initials ("C R Venkataravi" →
/// "Venkataravi").
String shortName(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return name;
  return parts.firstWhere((p) => p.replaceAll('.', '').length > 2, orElse: () => parts.first);
}

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.elementAt(1)[0]).toUpperCase();
}

bool colReduceMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// Centres a full-width child and caps its width on tablets.
class ColCentered extends StatelessWidget {
  final Widget child;
  const ColCentered({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: colMaxWidth),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

/// White rounded card.
class ColCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const ColCard({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: colLine),
      boxShadow: colShadow,
    ),
    child: child,
  );
}

/// Section title with an optional trailing widget.
class ColSectionTitle extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const ColSectionTitle(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colInk),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Sliding-pill segmented control. [icons] is optional, one per label.
class ColSegmented extends StatelessWidget {
  final List<String> labels;
  final List<IconData>? icons;
  final int selected;
  final ValueChanged<int> onChanged;
  final double height;

  const ColSegmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.icons,
    this.height = 44,
  });

  static const _fontSize = 13.5;
  static const _iconSize = 17.0;
  static const _iconGap = 6.0;
  static const _cellPad = 8.0;

  @override
  Widget build(BuildContext context) {
    // Large phone font sizes: grow with them, but cap so the bar stays a bar.
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: Builder(builder: _build));
  }

  Widget _build(BuildContext context) {
    final n = labels.length;
    final scaler = MediaQuery.textScalerOf(context);
    // Taller with bigger text so labels never spill out of the pill.
    final barHeight = height + (scaler.scale(_fontSize) - _fontSize) * 1.6;
    final dir = Directionality.of(context);

    TextStyle style(bool sel) => TextStyle(
      fontSize: _fontSize,
      fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
      color: sel ? colInk : colMuted,
    );

    return LayoutBuilder(
      builder: (context, c) {
        final cell = (c.maxWidth - 8) / n - _cellPad * 2;
        // Icons only when every label (in bold, as when selected) still fits
        // beside its icon; otherwise text only, so neighbours never touch.
        var showIcons = icons != null;
        if (showIcons) {
          for (final l in labels) {
            final tp = TextPainter(
              text: TextSpan(text: l, style: DefaultTextStyle.of(context).style.merge(style(true))),
              textDirection: dir,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            final need = tp.width + _iconSize + _iconGap;
            tp.dispose();
            if (need > cell) {
              showIcons = false;
              break;
            }
          }
        }

        return Container(
          height: barHeight,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: const Color(0xFFE6EAF2), borderRadius: BorderRadius.circular(16)),
          child: Stack(
            children: [
              AnimatedAlign(
                duration: colReduceMotion(context) ? Duration.zero : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment(n == 1 ? 0 : -1 + 2 * selected / (n - 1), 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / n,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: const [BoxShadow(color: Color(0x1A111827), blurRadius: 8, offset: Offset(0, 2))],
                    ),
                  ),
                ),
              ),
              // Fill the bar so labels sit in the vertical centre of the pill.
              Positioned.fill(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < n; i++)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: i == selected,
                          label: labels[i],
                          excludeSemantics: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (i == selected) return;
                              HapticFeedback.selectionClick();
                              onChanged(i);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: _cellPad),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (showIcons) ...[
                                    Icon(icons![i], size: _iconSize, color: i == selected ? colAccent : colMuted),
                                    const SizedBox(width: _iconGap),
                                  ],
                                  Flexible(
                                    child: Text(
                                      labels[i],
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.ellipsis,
                                      style: style(i == selected),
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
      },
    );
  }
}

/// Small rounded chip used for period / filter choices.
class ColChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const ColChoiceChip({super.key, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? colAccent : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? colAccent : colLine),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected ? Colors.white : colBody,
          ),
        ),
      ),
    ),
  );
}

/// Initials in a circle, with an optional medal ring.
class MemberAvatar extends StatelessWidget {
  final String name;
  final double size;
  final Color ring;
  final bool highlight;

  const MemberAvatar({
    super.key,
    required this.name,
    this.size = 40,
    this.ring = Colors.transparent,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(ring == Colors.transparent ? 0 : 2.5),
    decoration: BoxDecoration(color: ring, shape: BoxShape.circle),
    child: Container(
      decoration: BoxDecoration(
        gradient: highlight
            ? const LinearGradient(
                colors: [colAccent, colAccentDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: highlight ? null : const Color(0xFFE8EEFB),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(
        initialsOf(name),
        style: TextStyle(
          fontSize: size * 0.32,
          fontWeight: FontWeight.w800,
          color: highlight ? Colors.white : colAccentDeep,
        ),
      ),
    ),
  );
}

/// ▲2 / ▼1 / — since the previous period; nothing when unknown.
class RankChange extends StatelessWidget {
  final int? change;
  const RankChange({super.key, required this.change});

  @override
  Widget build(BuildContext context) {
    final c = change;
    if (c == null) return const SizedBox(height: 14);
    if (c == 0) return Icon(Icons.remove_rounded, size: 14, color: Colors.grey.shade400);
    final up = c > 0;
    final color = up ? rankUpColor : rankDownColor;
    return Semantics(
      label: up ? 'Up ${c.abs()}' : 'Down ${c.abs()}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(up ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded, size: 18, color: color),
          Text(
            '${c.abs()}',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

/// Year total on the blue gradient, with this month and the best month.
class ColHeroCard extends StatelessWidget {
  final CollectionsMonthwise data;

  /// Name of the person the screen is narrowed to (null = everyone in scope).
  final String? personName;
  const ColHeroCard({super.key, required this.data, this.personName});

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withValues(alpha: 0.78);
    final animate = !colReduceMotion(context);
    final ci = data.currentIndex;
    final thisMonth = data.hasCurrentMonth ? data.months[ci] : null;
    CollectionMonth? best;
    for (final m in data.months) {
      if (m.amount > 0 && (best == null || m.amount > best.amount)) best = m;
    }
    // No scope label ("Whole company" etc.); only a person's name when narrowed.
    final who = personName;

    Widget stat(String label, String value, String sub) => Expanded(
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
            Text(
              label,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: soft),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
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
              Icon(Icons.auto_awesome_rounded, size: 17, color: soft),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  data.financialYear.label.isEmpty ? 'Collected' : 'Collected in ${data.financialYear.label}',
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
              key: ValueKey(data.totalAmount),
              tween: Tween(begin: animate ? 0 : data.totalAmount, end: data.totalAmount),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => Text(
                inrFull(v),
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 34,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [receiptsText(data.totalReceipts), ?who].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white),
          ),
          if (thisMonth != null || best != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                if (thisMonth != null)
                  stat('This month', inrFull(thisMonth.amount), receiptsText(thisMonth.receiptCount)),
                if (thisMonth != null && best != null) const SizedBox(width: 10),
                if (best != null) stat('Best month', inrFull(best.amount), best.monthLabel),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Twelve bars, April → March. Tap a bar to see that month.
class ColMonthChart extends StatelessWidget {
  final CollectionsMonthwise data;
  final int selected;
  final ValueChanged<int> onSelect;

  const ColMonthChart({super.key, required this.data, required this.selected, required this.onSelect});

  static const _barArea = 140.0;

  @override
  Widget build(BuildContext context) {
    final months = data.months;
    final top = months.fold<double>(0, (m, e) => math.max(m, e.amount));
    final animate = !colReduceMotion(context);
    final int sel = months.isEmpty ? 0 : selected.clamp(0, months.length - 1);
    final picked = months.isEmpty ? null : months[sel];

    return ColCard(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bar_chart_rounded, size: 18, color: colAccent),
              SizedBox(width: 6),
              Text(
                'Month by month',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: colInk),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            'Money received in each month. Tap a bar to see it.',
            style: TextStyle(fontSize: 12, color: colMuted),
          ),
          const SizedBox(height: 12),
          if (picked != null)
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: Row(
                key: ValueKey(sel),
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          picked.monthLabel,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colMuted),
                        ),
                        Text(
                          inrFull(picked.amount),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: colInk),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: colTint, borderRadius: BorderRadius.circular(20)),
                    child: Text(
                      data.isFuture(sel) ? 'Not started' : receiptsText(picked.receiptCount),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colAccent),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          Semantics(
            label: 'Collections per month',
            child: SizedBox(
              height: _barArea + 22,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < months.length; i++)
                    Expanded(
                      child: _Bar(
                        month: months[i],
                        fraction: top <= 0 ? 0 : months[i].amount / top,
                        selected: i == sel,
                        current: data.hasCurrentMonth && i == data.currentIndex,
                        future: data.isFuture(i),
                        animate: animate,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSelect(i);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  final CollectionMonth month;
  final double fraction;
  final bool selected;
  final bool current;
  final bool future;
  final bool animate;
  final VoidCallback onTap;

  const _Bar({
    required this.month,
    required this.fraction,
    required this.selected,
    required this.current,
    required this.future,
    required this.animate,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${month.monthLabel}: ${inrFull(month.amount)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2.5),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SizedBox(
                height: ColMonthChart._barArea,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: selected ? colTint : const Color(0xFFF3F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: animate ? 0 : fraction, end: fraction),
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeOutCubic,
                      builder: (_, f, _) => Container(
                        height: math.max(month.amount > 0 ? 3.0 : 0.0, ColMonthChart._barArea * f),
                        decoration: BoxDecoration(
                          gradient: selected
                              ? const LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: [colAccent, colTeal],
                                )
                              : null,
                          color: selected ? null : colAccentSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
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
                    month.shortLabel,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: selected || current ? FontWeight.w800 : FontWeight.w500,
                      color: future ? const Color(0xFFB0B7C3) : (selected ? colAccent : colMuted),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
