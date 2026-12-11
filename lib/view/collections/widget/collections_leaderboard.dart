import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../auth/model/CollectionsMonthwiseModel.dart';
import '../../../auth/model/LeaderboardModel.dart';
import '../../../components/master_detail.dart';
import '../../../utils/inr_format.dart';
import 'collections_widgets.dart';

/// "Dec 2026", "Oct – Dec 2026", "Apr – Dec 2026" for [period] of [data].
String lbRangeLabel(CollectionsMonthwise data, LbPeriod period) {
  final r = lbRange(period, data.currentIndex);
  if (r == null || data.months.isEmpty) return '';
  final a = data.months[r.from].month, b = data.months[r.to.clamp(0, data.months.length - 1)].month;
  if (a == null || b == null) return '';
  if (r.from == r.to) return DateFormat('MMM yyyy').format(a);
  final left = a.year == b.year ? DateFormat('MMM').format(a) : DateFormat('MMM yyyy').format(a);
  return '$left – ${DateFormat('MMM yyyy').format(b)}';
}

/// True when [query] matches the person's name or role (any case; every
/// word typed must appear, so "ravi sales" finds "Venkataravi · Sales Manager").
bool lbMatches(LbMember m, String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  final hay = '${m.name} ${m.role}'.toLowerCase();
  return words.every(hay.contains);
}

/// Leaderboard tab: people ranked by money collected in the period.
class ColLeaderboard extends StatefulWidget {
  final CollectionsMonthwise data;
  final LbPeriod period;
  final ValueChanged<LbPeriod> onPeriod;

  /// Opens that person's month-by-month (Overview tab).
  final ValueChanged<LbMember> onOpen;

  const ColLeaderboard({
    super.key,
    required this.data,
    required this.period,
    required this.onPeriod,
    required this.onOpen,
  });

  @override
  State<ColLeaderboard> createState() => _ColLeaderboardState();
}

class _ColLeaderboardState extends State<ColLeaderboard> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clear() {
    _search.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data, period = widget.period, onPeriod = widget.onPeriod, onOpen = widget.onOpen;
    final list = rankEntries(leaderboardFrom(data, period));
    final searching = _query.trim().isNotEmpty;
    final matches = searching ? list.where((r) => lbMatches(r.entry.member, _query)).toList() : const <RankedEntry>[];
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final side = pageSide(context, maxWidth: colMaxWidth);
    final meIndex = list.indexWhere((r) => r.entry.isMe);
    // My rank bar would cover results while typing.
    final showMe = meIndex >= 0 && !searching && !keyboardOpen;
    final podiumCount = list.where((r) => !r.isUnranked).take(3).length;
    final top = list.take(podiumCount).toList();
    final range = lbRangeLabel(data, period);
    final topAmount = list.isEmpty ? 0.0 : list.first.entry.amount;

    final header = ColCentered(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final p in LbPeriod.values) ...[
                ColChoiceChip(label: p.label, selected: p == period, onTap: () => onPeriod(p)),
                const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.event_rounded, size: 14, color: colMuted),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  [range, 'ranked by money collected'].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: colMuted),
                ),
              ),
            ],
          ),
          if (list.length > 1) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: TextField(
                controller: _search,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                textCapitalization: TextCapitalization.words,
                style: const TextStyle(fontSize: 14, color: colInk),
                decoration: InputDecoration(
                  hintText: 'Search by name or role',
                  hintStyle: const TextStyle(fontSize: 14, color: colMuted),
                  prefixIcon: const Icon(Icons.search_rounded, size: 20, color: colMuted),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded, size: 18, color: colMuted),
                          onPressed: _clear,
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: colLine),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: colAccent, width: 1.4),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
        ],
      ),
    );

    final searchResults = <Widget>[
      ColCentered(
        child: ColSectionTitle(
          'Results',
          trailing: Text(peopleText(matches.length), style: const TextStyle(fontSize: 12.5, color: colMuted)),
        ),
      ),
      if (matches.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            children: [
              const Icon(Icons.person_search_rounded, size: 40, color: colMuted),
              const SizedBox(height: 8),
              Text(
                'No one matches "${_query.trim()}"',
                textAlign: TextAlign.center,
                style: const TextStyle(color: colMuted, fontSize: 14),
              ),
            ],
          ),
        ),
      for (final r in matches)
        ColCentered(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _RankRow(item: r, top: topAmount, onTap: () => onOpen(r.entry.member)),
          ),
        ),
    ];

    return Stack(
      children: [
        ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(side, 4, side, (showMe ? 96.0 : 24.0) + MediaQuery.paddingOf(context).bottom),
          children: [
            header,
            if (searching)
              ...searchResults
            else if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Column(
                  children: [
                    Icon(Icons.emoji_events_outlined, size: 44, color: colMuted),
                    SizedBox(height: 8),
                    Text('No one to rank yet', style: TextStyle(color: colMuted, fontSize: 14)),
                  ],
                ),
              )
            else ...[
              if (top.isNotEmpty)
                ColCentered(
                  child: _Podium(top: top, onOpen: (r) => onOpen(r.entry.member)),
                )
              else
                ColCentered(
                  child: ColCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
                    child: Column(
                      children: [
                        const Icon(Icons.hourglass_empty_rounded, size: 32, color: colMuted),
                        const SizedBox(height: 8),
                        Text(
                          range.isEmpty ? 'Nothing collected yet' : 'Nothing collected yet in $range',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colInk),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Rankings start with the first receipt.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.5, color: colMuted),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              ColCentered(
                child: ColSectionTitle(
                  top.isEmpty ? 'People' : 'Rankings',
                  trailing: Text(peopleText(list.length), style: const TextStyle(fontSize: 12.5, color: colMuted)),
                ),
              ),
              // Everyone, 1, 2 and 3 included (the podium above is the highlight).
              for (final r in list)
                ColCentered(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _RankRow(item: r, top: topAmount, onTap: () => onOpen(r.entry.member)),
                  ),
                ),
            ],
          ],
        ),
        if (showMe)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _MyRankFab(
              key: ValueKey('my-rank-$period'),
              list: list,
              meIndex: meIndex,
              range: range,
              onOpen: () => onOpen(list[meIndex].entry.member),
            ),
          ),
      ],
    );
  }
}

/// Top three: 2nd · 1st · 3rd on medal-tinted steps.
class _Podium extends StatelessWidget {
  final List<RankedEntry> top;
  final ValueChanged<RankedEntry> onOpen;
  const _Podium({required this.top, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    RankedEntry? at(int i) => i < top.length ? top[i] : null;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colLine),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFEFF4FF), Colors.white],
        ),
        boxShadow: colShadow,
      ),
      child: Stack(
        children: [
          Positioned(top: -40, left: -30, child: _bubble(120, colAccent, 0.07)),
          Positioned(top: 30, right: -24, child: _bubble(80, medalGold, 0.12)),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 16, 10, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _Step(item: at(1), height: 64, onOpen: onOpen),
                ),
                Expanded(
                  child: _Step(item: at(0), height: 92, first: true, onOpen: onOpen),
                ),
                Expanded(
                  child: _Step(item: at(2), height: 54, onOpen: onOpen),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubble(double size, Color c, double a) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: c.withValues(alpha: a),
    ),
  );
}

class _Step extends StatelessWidget {
  final RankedEntry? item;
  final double height;
  final bool first;
  final ValueChanged<RankedEntry> onOpen;

  const _Step({required this.item, required this.height, required this.onOpen, this.first = false});

  @override
  Widget build(BuildContext context) {
    final r = item;
    if (r == null) return const SizedBox.shrink();
    final e = r.entry;
    final medal = medalFor(r.rank);
    final avatar = first ? 70.0 : 56.0;
    return Semantics(
      button: true,
      label: 'Rank ${r.rank}, ${e.member.name}, ${inrFull(e.amount)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onOpen(r),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (first)
                const Icon(Icons.workspace_premium_rounded, color: medalGold, size: 30)
              else
                const SizedBox(height: 30),
              const SizedBox(height: 2),
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: medal.withValues(alpha: 0.35), blurRadius: 16, spreadRadius: 1)],
                ),
                child: MemberAvatar(name: e.member.name, size: avatar, ring: medal, highlight: e.isMe),
              ),
              const SizedBox(height: 8),
              Text(
                e.isMe ? 'You' : shortName(e.member.name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colInk, fontWeight: FontWeight.w700, fontSize: first ? 14.5 : 13.5),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: medal.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  inrShort(e.amount),
                  style: TextStyle(
                    color: Color.lerp(medal, Colors.black, 0.35),
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                height: height,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color.lerp(medal, Colors.white, 0.45)!, Color.lerp(medal, Colors.white, 0.80)!],
                  ),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                ),
                alignment: Alignment.topCenter,
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  children: [
                    Text(
                      '${r.rank}',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: first ? 30 : 24,
                        height: 1.1,
                        shadows: [Shadow(color: medal.withValues(alpha: 0.6), blurRadius: 6)],
                      ),
                    ),
                    if ((r.rankChange ?? 0) != 0) RankChange(change: r.rankChange),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One person in the rankings list.
class _RankRow extends StatelessWidget {
  final RankedEntry item;
  final double top;
  final VoidCallback onTap;

  const _RankRow({required this.item, required this.top, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final e = item.entry;
    final share = top <= 0 ? 0.0 : (e.amount / top).clamp(0.0, 1.0).toDouble();
    final sub = e.member.role; // role only; no receipt count
    return Material(
      color: e.isMe ? colTint : Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: e.isMe ? colAccent.withValues(alpha: 0.35) : colLine),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!item.isUnranked && item.rank <= 3)
                      Icon(Icons.emoji_events_rounded, size: 15, color: medalFor(item.rank)),
                    Text(
                      item.isUnranked ? '–' : '${item.rank}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: !item.isUnranked && item.rank <= 3 ? medalFor(item.rank) : (e.isMe ? colAccent : colInk),
                      ),
                    ),
                    RankChange(change: item.rankChange),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              MemberAvatar(name: e.member.name, size: 42, highlight: e.isMe),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.isMe ? '${e.member.name} (you)' : e.member.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colInk),
                    ),
                    if (sub.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: colMuted),
                      ),
                    ],
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: share,
                        minHeight: 6,
                        backgroundColor: const Color(0xFFE8EDF6),
                        valueColor: const AlwaysStoppedAnimation(colAccent),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                inrShort(e.amount),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colInk),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating "my rank" pill at the bottom; tap to expand my details.
class _MyRankFab extends StatefulWidget {
  final List<RankedEntry> list;
  final int meIndex;
  final String range;
  final VoidCallback onOpen;

  const _MyRankFab({super.key, required this.list, required this.meIndex, required this.range, required this.onOpen});

  @override
  State<_MyRankFab> createState() => _MyRankFabState();
}

class _MyRankFabState extends State<_MyRankFab> {
  bool _open = false;

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
    final me = list[widget.meIndex];
    final rankText = me.isUnranked ? '–' : '#${me.rank}';
    final side = sidePadding(context);
    final reduce = colReduceMotion(context);

    final pill = Semantics(
      button: true,
      label: 'Your rank ${me.isUnranked ? 'none' : me.rank}, ${inrFull(me.entry.amount)}. Tap for details.',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('my-rank-pill'),
          borderRadius: BorderRadius.circular(30),
          onTap: _toggle,
          child: Ink(
            decoration: BoxDecoration(
              gradient: colHeroGradient,
              borderRadius: BorderRadius.circular(30),
              boxShadow: colHeroGlow,
            ),
            padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
                  child: const Icon(Icons.emoji_events_rounded, size: 20, color: colGold),
                ),
                const SizedBox(width: 10),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Your rank', style: TextStyle(fontSize: 10.5, color: Colors.white.withValues(alpha: 0.8))),
                    Text(
                      '$rankText · ${inrShort(me.entry.amount)}',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(width: 6),
                const Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(side, 0, side, 14),
        child: Align(
          alignment: Alignment.bottomRight,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: colMaxWidth),
            child: AnimatedSwitcher(
              duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(
                  scale: Tween(begin: 0.92, end: 1.0).animate(a),
                  alignment: Alignment.bottomRight,
                  child: child,
                ),
              ),
              child: _open
                  ? _MyRankDetails(
                      key: const ValueKey('my-rank-details'),
                      list: list,
                      meIndex: widget.meIndex,
                      range: widget.range,
                      onClose: _toggle,
                      onOpen: widget.onOpen,
                    )
                  : KeyedSubtree(key: const ValueKey('my-rank-closed'), child: pill),
            ),
          ),
        ),
      ),
    );
  }
}

/// The expanded card: my amount, rank, share and the gaps around me.
class _MyRankDetails extends StatelessWidget {
  final List<RankedEntry> list;
  final int meIndex;
  final String range;
  final VoidCallback onClose;
  final VoidCallback onOpen;

  const _MyRankDetails({
    super.key,
    required this.list,
    required this.meIndex,
    required this.range,
    required this.onClose,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final me = list[meIndex];
    final amount = me.entry.amount;
    final ranked = list.where((r) => !r.isUnranked).toList();
    final total = list.fold<double>(0, (t, r) => t + r.entry.amount);
    final share = total <= 0 ? 0.0 : amount / total * 100;
    final ahead = me.isUnranked
        ? (ranked.isEmpty ? null : ranked.last)
        : list.take(meIndex).where((r) => r.rank < me.rank).lastOrNull;
    final behind = me.isUnranked
        ? null
        : list.skip(meIndex + 1).where((r) => !r.isUnranked && r.rank > me.rank).firstOrNull;
    final leader = ranked.isEmpty ? null : ranked.first;
    final soft = Colors.white.withValues(alpha: 0.78);

    final String headline;
    if (amount <= 0) {
      headline = 'Nothing collected yet in this period';
    } else if (me.rank == 1) {
      headline = "You're leading — keep it up! 🏆";
    } else if (ahead != null) {
      headline =
          '${inrShort(ahead.entry.amount - amount)} more to pass #${ahead.rank} ${shortName(ahead.entry.member.name)}';
    } else {
      headline = '';
    }

    Widget stat(String label, String value, {String? sub}) => Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: soft),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
              ),
            ),
            if (sub != null)
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: soft),
              ),
          ],
        ),
      ),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 14),
      decoration: BoxDecoration(
        gradient: colHeroGradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: colHeroGlow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              MemberAvatar(name: me.entry.member.name, size: 38, highlight: true),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me.isUnranked
                          ? 'Your rank · not ranked yet'
                          : 'Your rank · #${me.rank} of ${peopleText(list.length)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                    if (range.isNotEmpty) Text(range, maxLines: 1, style: TextStyle(fontSize: 11.5, color: soft)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Collected', style: TextStyle(fontSize: 11.5, color: soft)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    inrFull(amount),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 26,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (headline.isNotEmpty)
                  Text(
                    headline,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colGold),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    stat('Share of total', '${share.toStringAsFixed(share >= 10 ? 0 : 1)}%'),
                    const SizedBox(width: 8),
                    stat(
                      'Gap to #1',
                      leader == null || me.rank == 1 && !me.isUnranked ? '—' : inrShort(leader.entry.amount - amount),
                      sub: leader == null ? null : shortName(leader.entry.member.name),
                    ),
                    const SizedBox(width: 8),
                    stat(
                      'Lead over next',
                      behind == null ? '—' : inrShort(amount - behind.entry.amount),
                      sub: behind == null ? null : '#${behind.rank} ${shortName(behind.entry.member.name)}',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onOpen,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: colAccentDeep,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.insights_rounded, size: 18),
                    label: const Text('See my month by month', style: TextStyle(fontWeight: FontWeight.w700)),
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
