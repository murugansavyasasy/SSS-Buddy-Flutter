import 'CollectionsMonthwiseModel.dart';

/// Leaderboard: people ranked by money collected (from
/// GET /api/mobile/collections/monthwise, "byAccountManager").

enum LbPeriod {
  month('Month'),
  quarter('Quarter'),
  year('Year');

  final String label;

  const LbPeriod(this.label);
}

class LbMember {
  final String id;
  final String name;
  final String role;

  const LbMember({required this.id, required this.name, this.role = ''});
}

class LbEntry {
  final LbMember member;
  final bool isMe;

  /// Money collected in the period.
  final double amount;
  final int receipts;

  /// Rank in the previous period; null if unknown (first period of the year).
  final int? previousRank;

  const LbEntry({
    required this.member,
    required this.isMe,
    required this.amount,
    this.receipts = 0,
    this.previousRank,
  });
}

/// An entry with its rank.
class RankedEntry {
  final int rank;
  final LbEntry entry;

  const RankedEntry(this.rank, this.entry);

  /// Nothing collected in the period: shown without a rank or medal.
  bool get isUnranked => entry.amount <= 0;

  /// Positive = moved up since the previous period.
  int? get rankChange =>
      entry.previousRank == null || isUnranked ? null : entry.previousRank! - rank;
}

/// Ranks by amount (desc); equal amounts share a rank (1, 2, 2, 4).
List<RankedEntry> rankEntries(List<LbEntry> entries) {
  final sorted = [...entries]
    ..sort((a, b) {
      final c = b.amount.compareTo(a.amount);
      return c != 0 ? c : a.member.name.compareTo(b.member.name);
    });
  final out = <RankedEntry>[];
  for (var i = 0; i < sorted.length; i++) {
    final tie = i > 0 && sorted[i].amount == sorted[i - 1].amount;
    out.add(RankedEntry(tie ? out[i - 1].rank : i + 1, sorted[i]));
  }
  return out;
}

/// Month indexes (into the April → March list) of [period], ending at the
/// current month [ci]: this month, this quarter (Apr–Jun, Jul–Sep, Oct–Dec,
/// Jan–Mar) so far, or the year so far. [previous] = the period before
/// (null when it falls before April).
({int from, int to})? lbRange(LbPeriod period, int ci, {bool previous = false}) {
  switch (period) {
    case LbPeriod.month:
      final m = previous ? ci - 1 : ci;
      return m < 0 ? null : (from: m, to: m);
    case LbPeriod.quarter:
      final q = ci ~/ 3 - (previous ? 1 : 0);
      if (q < 0) return null;
      return (from: q * 3, to: previous ? q * 3 + 2 : ci);
    case LbPeriod.year:
      return previous ? null : (from: 0, to: ci);
  }
}

/// Leaderboard entries for [period] from month-wise collections. Schools
/// with no account manager (id null) are left out: they are not a person.
List<LbEntry> leaderboardFrom(CollectionsMonthwise data, LbPeriod period) {
  final people = data.byAccountManager.where((p) => !p.isUnassigned).toList();
  final ci = data.currentIndex;
  final range = lbRange(period, ci)!;
  final prev = lbRange(period, ci, previous: true);

  LbMember member(CollectionPerson p) =>
      LbMember(id: p.id.toString(), name: p.name, role: p.roleName);

  // Previous rank only for people who collected something then.
  Map<String, int>? prevRank;
  if (prev != null) {
    prevRank = {
      for (final r in rankEntries([
        for (final p in people)
          LbEntry(member: member(p), isMe: false, amount: p.sumOf(prev.from, prev.to).amount),
      ]))
        if (!r.isUnranked) r.entry.member.id: r.rank,
    };
  }

  return [
    for (final p in people)
      () {
        final s = p.sumOf(range.from, range.to);
        return LbEntry(
          member: member(p),
          isMe: p.isMe,
          amount: s.amount,
          receipts: s.receipts,
          previousRank: prevRank?[p.id.toString()],
        );
      }(),
  ];
}
