import 'package:flutter/material.dart';

import '../../../auth/model/CollectionsMonthwiseModel.dart';
import '../../../components/master_detail.dart';
import '../../../utils/inr_format.dart';
import 'collections_widgets.dart';

/// Overview tab: the year's total, month-by-month chart and the top
/// collectors (everyone in scope), or one person's numbers.
class ColOverview extends StatelessWidget {
  final CollectionsMonthwise data;

  /// Set when narrowed to one person.
  final String? personName;
  final bool personIsMe;

  /// Clears the person (null = can't, e.g. opened for that person).
  final VoidCallback? onClearPerson;
  final int? selectedMonth;
  final ValueChanged<int> onSelectMonth;
  final ValueChanged<CollectionPerson> onOpenPerson;
  final VoidCallback onOpenLeaderboard;
  final Future<void> Function() onRefresh;

  const ColOverview({
    super.key,
    required this.data,
    required this.personName,
    required this.personIsMe,
    required this.onClearPerson,
    required this.selectedMonth,
    required this.onSelectMonth,
    required this.onOpenPerson,
    required this.onOpenLeaderboard,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final side = pageSide(context, maxWidth: colMaxWidth);
    final people = personName == null
        ? data.byAccountManager.where((p) => !p.isUnassigned && p.total > 0).toList()
        : const <CollectionPerson>[];
    final unassigned = personName == null
        ? data.byAccountManager.where((p) => p.isUnassigned && p.total > 0).firstOrNull
        : null;

    return RefreshIndicator(
      color: colAccent,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(side, 4, side, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (personName != null) ...[
            ColCentered(child: _PersonChip(name: personName!, isMe: personIsMe, onClear: onClearPerson)),
            const SizedBox(height: 12),
          ],
          ColCentered(child: ColHeroCard(data: data, personName: personName)),
          const SizedBox(height: 16),
          if (data.months.isNotEmpty) ...[
            ColCentered(
              child: ColMonthChart(
                data: data,
                selected: selectedMonth ?? data.currentIndex,
                onSelect: onSelectMonth,
              ),
            ),
            const SizedBox(height: 20),
          ],
          if (people.isNotEmpty)
            ColCentered(
              child: _TopCollectors(
                people: people,
                title: data.hasCurrentMonth || data.financialYear.label.isEmpty
                    ? 'Top collectors this year'
                    : 'Top collectors in ${data.financialYear.label}',
                onOpenPerson: onOpenPerson,
                onOpenLeaderboard: onOpenLeaderboard,
              ),
            ),
          if (unassigned != null) ...[
            const SizedBox(height: 12),
            ColCentered(
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(color: const Color(0xFFFFF7E6), borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    const Icon(Icons.person_off_outlined, size: 17, color: Color(0xFFB45309)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${inrFull(unassigned.total)} (${receiptsText(unassigned.receiptCount)}) from schools with no account manager.',
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFF92400E)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Top three people this year + a link to the full leaderboard.
class _TopCollectors extends StatelessWidget {
  final List<CollectionPerson> people;
  final String title;
  final ValueChanged<CollectionPerson> onOpenPerson;
  final VoidCallback onOpenLeaderboard;

  const _TopCollectors({
    required this.people,
    required this.title,
    required this.onOpenPerson,
    required this.onOpenLeaderboard,
  });

  @override
  Widget build(BuildContext context) {
    final sorted = [...people]
      ..sort((a, b) {
        final c = b.total.compareTo(a.total);
        return c != 0 ? c : a.name.compareTo(b.name);
      });
    // Equal totals share a medal (same rule as the leaderboard).
    final ranks = <int>[];
    for (var i = 0; i < sorted.length && i < 3; i++) {
      ranks.add(i > 0 && sorted[i].total == sorted[i - 1].total ? ranks[i - 1] : i + 1);
    }
    final top = sorted.take(3).toList();
    final topAmount = top.isEmpty ? 0.0 : top.first.total;
    return ColCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.emoji_events_rounded, size: 18, color: medalGold),
              const SizedBox(width: 6),
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: colInk)),
              ),
              TextButton(
                onPressed: onOpenLeaderboard,
                style: TextButton.styleFrom(
                  foregroundColor: colAccent,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                ),
                child: const Text('Leaderboard', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < top.length; i++)
            InkWell(
              onTap: () => onOpenPerson(top[i]),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: medalFor(ranks[i]), shape: BoxShape.circle),
                      child: Text('${ranks[i]}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                    const SizedBox(width: 10),
                    MemberAvatar(name: top[i].name, size: 34, highlight: top[i].isMe),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(top[i].isMe ? '${top[i].name} (you)' : top[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: colInk)),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: topAmount <= 0 ? 0 : (top[i].total / topAmount).clamp(0.0, 1.0),
                              minHeight: 5,
                              backgroundColor: const Color(0xFFE8EDF6),
                              valueColor: const AlwaysStoppedAnimation(colAccent),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(inrShort(top[i].total),
                        maxLines: 1,
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: colInk)),
                    const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFF9AA3B2)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PersonChip extends StatelessWidget {
  final String name;
  final bool isMe;
  final VoidCallback? onClear;

  const _PersonChip({required this.name, required this.isMe, this.onClear});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: EdgeInsets.fromLTRB(6, 5, onClear == null ? 14 : 4, 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colLine),
            boxShadow: colShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MemberAvatar(name: name, size: 28, highlight: isMe),
              const SizedBox(width: 8),
              Flexible(
                child: Text(isMe ? '$name (you)' : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: colInk)),
              ),
              if (onClear != null)
                SizedBox(
                  width: 32,
                  height: 28,
                  child: IconButton(
                    tooltip: 'Show everyone',
                    padding: EdgeInsets.zero,
                    onPressed: onClear,
                    icon: const Icon(Icons.close_rounded, size: 17, color: colMuted),
                  ),
                ),
            ],
          ),
        ),
      );
}
