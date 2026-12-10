import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Values/Colors/app_colors.dart';
import '../auth/model/SchoolVisitModel.dart';
import '../components/toolbar_layout.dart';

/// Status Report → Reports → Repeat school visits: how many times a member
/// visited each school in a month, with every visit's person, reason and
/// remarks, so a manager can ask why a school needed so many visits.
class SchoolVisitsReportView extends StatefulWidget {
  final String memberName;
  final DateTime month;

  /// From [SchoolVisitGroup.forMonth]: most visited first.
  final List<SchoolVisitGroup> groups;

  const SchoolVisitsReportView({
    super.key,
    required this.memberName,
    required this.month,
    required this.groups,
  });

  @override
  State<SchoolVisitsReportView> createState() => _SchoolVisitsReportViewState();
}

class _SchoolVisitsReportViewState extends State<SchoolVisitsReportView> {
  bool _repeatOnly = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    // Nothing repeated: start on every school rather than an empty list.
    _repeatOnly = widget.groups.any((g) => g.isRepeat);
  }

  @override
  Widget build(BuildContext context) {
    final repeats = widget.groups.where((g) => g.isRepeat).toList();
    final q = _query.trim().toLowerCase();
    final shown = (_repeatOnly ? repeats : widget.groups)
        .where((g) => q.isEmpty || g.schoolName.toLowerCase().contains(q))
        .toList();
    final month = DateFormat('MMMM yyyy').format(widget.month);

    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Column(
        children: [
          ToolbarLayout(
            title: 'School Visits',
            searchHint: 'Search school',
            onSearch: (v) => setState(() => _query = v),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: AppColors.pageBg,
                borderRadius: BorderRadius.only(topLeft: Radius.circular(25), topRight: Radius.circular(25)),
              ),
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, 20, 16, 20 + MediaQuery.paddingOf(context).bottom),
                children: [
                  _Header(memberName: widget.memberName, month: month, groups: widget.groups),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(value: true, label: Text('Repeated (${repeats.length})')),
                        ButtonSegment(value: false, label: Text('All schools (${widget.groups.length})')),
                      ],
                      selected: {_repeatOnly},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) => setState(() => _repeatOnly = s.first),
                      style: SegmentedButton.styleFrom(
                        backgroundColor: Colors.white,
                        selectedBackgroundColor: AppColors.primary.withValues(alpha: 0.15),
                        selectedForegroundColor: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
                      child: Text(
                        q.isNotEmpty
                            ? 'No school matches your search'
                            : _repeatOnly
                                ? 'No school was visited more than once in $month.'
                                : 'No school visits in $month.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, color: AppColors.subtle),
                      ),
                    ),
                  for (final g in shown)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _SchoolCard(group: g),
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

class _Header extends StatelessWidget {
  final String memberName;
  final String month;
  final List<SchoolVisitGroup> groups;

  const _Header({required this.memberName, required this.month, required this.groups});

  @override
  Widget build(BuildContext context) {
    final visits = groups.fold<int>(0, (a, g) => a + g.count);
    final repeats = groups.where((g) => g.isRepeat).length;

    Widget stat(String value, String label, {Color color = AppColors.ink}) => Expanded(
          child: Column(
            children: [
              Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
              const SizedBox(height: 2),
              Text(label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: AppColors.subtle, height: 1.25)),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(memberName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.ink)),
          const SizedBox(height: 2),
          Text(month, style: const TextStyle(fontSize: 13, color: AppColors.subtle)),
          const SizedBox(height: 14),
          Row(
            children: [
              stat('${groups.length}', 'Schools\nvisited'),
              stat('$visits', 'Total\nvisits'),
              stat('$repeats', 'Visited more\nthan once', color: repeats > 0 ? AppColors.danger : AppColors.ink),
            ],
          ),
        ],
      ),
    );
  }
}

/// One school: visit count, then every visit with person, reason, remarks.
class _SchoolCard extends StatelessWidget {
  final SchoolVisitGroup group;

  const _SchoolCard({required this.group});

  /// 2 visits = amber, 3 or more = red.
  Color get _badge => group.count >= 3
      ? AppColors.danger
      : group.count == 2
          ? AppColors.warning
          : AppColors.subtle;

  @override
  Widget build(BuildContext context) {
    final g = group;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(Icons.school_outlined, size: 20, color: AppColors.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(g.schoolName,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.ink)),
                      if (g.isRepeat) ...[
                        const SizedBox(height: 2),
                        Text('on ${g.days} ${g.days == 1 ? 'day' : 'different days'}',
                            style: const TextStyle(fontSize: 12.5, color: AppColors.subtle)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _badge.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('${g.count} ${g.count == 1 ? 'visit' : 'visits'}',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _badge)),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          for (var i = 0; i < g.visits.length; i++)
            _VisitRow(number: i + 1, visit: g.visits[i], last: i == g.visits.length - 1),
        ],
      ),
    );
  }
}

class _VisitRow extends StatelessWidget {
  final int number;
  final SchoolVisitEntry visit;
  final bool last;

  const _VisitRow({required this.number, required this.visit, required this.last});

  @override
  Widget build(BuildContext context) {
    final at = visit.at;
    final when = at == null
        ? 'Date not known'
        : visit.hasVisitTime
            ? DateFormat('EEE, dd MMM yyyy · hh:mm a').format(at)
            : DateFormat('EEE, dd MMM yyyy').format(at);

    Widget line(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '$label  ', style: const TextStyle(color: AppColors.subtle)),
              TextSpan(
                text: value.isEmpty ? 'Not entered' : value,
                style: TextStyle(
                  color: value.isEmpty ? AppColors.subtle : AppColors.ink,
                  fontStyle: value.isEmpty ? FontStyle.italic : FontStyle.normal,
                ),
              ),
            ]),
            style: const TextStyle(fontSize: 13.5, height: 1.35),
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: AppColors.tint,
            child: Text('$number',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.primary)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(when, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.ink)),
                if (visit.person.isNotEmpty) line('Met', visit.person),
                line('Reason', visit.reason),
                line('Remarks', visit.remarks),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
