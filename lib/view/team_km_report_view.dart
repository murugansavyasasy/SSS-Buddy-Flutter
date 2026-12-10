import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Values/Colors/app_colors.dart';
import '../auth/model/TeamKmModel.dart';
import '../components/toolbar_layout.dart';

/// Status Report → Export → View in app: the same team kilometres report as
/// the Excel / PDF export (TeamKmPdfExporter), shown as a table.
class TeamKmReportView extends StatelessWidget {
  final DateTime month;
  final List<TeamKmRow> rows;

  const TeamKmReportView({super.key, required this.month, required this.rows});

  static final _num = NumberFormat('#,##0.00', 'en_IN');
  static String km(double v) => _num.format(v);
  static String rupees(double v) => '₹${_num.format(v)}';

  @override
  Widget build(BuildContext context) {
    final prev = TeamKmRow.previousMonth(month);
    final rate = TeamKmRow.ratePerKm;
    final monthFmt = DateFormat('MMMM yyyy');

    Widget info(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 120,
                child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.subtle)),
              ),
              Expanded(
                child: Text(value,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink)),
              ),
            ],
          ),
        );

    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Column(
        children: [
          const ToolbarLayout(title: 'Team Kilometres'),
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
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Team Kilometres',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary)),
                        const SizedBox(height: 8),
                        info('Month', monthFmt.format(month)),
                        info('Previous Month', monthFmt.format(prev)),
                        info('Rate per Km', '₹${rate % 1 == 0 ? rate.toInt() : rate}'),
                        info('Members', '${rows.length}'),
                        const SizedBox(height: 6),
                        const Text('Approx. road km, as shown in Status Report.',
                            style: TextStyle(fontSize: 12, color: AppColors.subtle)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _ReportTable(rows: rows, prevLabel: DateFormat('MMM yyyy').format(prev)),
                  const SizedBox(height: 8),
                  const Text('Swipe the numbers sideways to see every column.',
                      style: TextStyle(fontSize: 12, color: AppColors.subtle)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// S.No · Member · Total Km · Total Amount · Previous Month Km · Previous
/// Month Amount, then a Total row. S.No and Member stay put while the
/// number columns scroll sideways on a phone.
class _ReportTable extends StatelessWidget {
  final List<TeamKmRow> rows;
  final String prevLabel;

  const _ReportTable({required this.rows, required this.prevLabel});

  static const _rule = Color(0xFFD0D7E2);
  static const _zebra = Color(0xFFF7F9FC);
  static const _totalBg = Color(0xFFDDEBF7);

  // Fixed heights keep the two halves of each row lined up.
  static const _headH = 56.0;
  static const _rowH = 46.0;

  @override
  Widget build(BuildContext context) {
    final t = TeamKmTotals.of(rows);
    const base = TextStyle(fontSize: 13, color: AppColors.ink);
    const bold = TextStyle(fontSize: 13, color: AppColors.ink, fontWeight: FontWeight.w700);
    const head = TextStyle(fontSize: 12.5, color: Colors.white, fontWeight: FontWeight.w700, height: 1.3);

    Widget cell(String text, {TextStyle style = base, bool right = false, double h = _rowH}) => SizedBox(
          height: h,
          child: Align(
            alignment: right ? Alignment.centerRight : Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(text,
                  style: style,
                  maxLines: h == _headH ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: right ? TextAlign.right : TextAlign.left),
            ),
          ),
        );

    BoxDecoration? rowBg(int i) => i.isOdd ? const BoxDecoration(color: _zebra) : null;
    const headBg = BoxDecoration(color: AppColors.primary);
    const totalBg = BoxDecoration(color: _totalBg);
    const border = TableBorder(horizontalInside: BorderSide(color: _rule, width: 0.6));

    final fixed = Table(
      border: border,
      columnWidths: const {0: FixedColumnWidth(58), 1: FixedColumnWidth(136)},
      children: [
        TableRow(decoration: headBg, children: [
          cell('S.No', style: head, right: true, h: _headH),
          cell('Member', style: head, h: _headH),
        ]),
        for (var i = 0; i < rows.length; i++)
          TableRow(decoration: rowBg(i), children: [cell('${i + 1}', right: true), cell(rows[i].name)]),
        TableRow(decoration: totalBg, children: [cell(''), cell('Total', style: bold)]),
      ],
    );

    final scrolling = Table(
      border: border,
      columnWidths: const {
        0: FixedColumnWidth(100),
        1: FixedColumnWidth(120),
        2: FixedColumnWidth(150),
        3: FixedColumnWidth(170),
      },
      children: [
        TableRow(decoration: headBg, children: [
          for (final h in [
            'Total Km',
            'Total Amount',
            'Previous Month Km\n($prevLabel)',
            'Previous Month Amount\n($prevLabel)',
          ])
            cell(h, style: head, right: true, h: _headH),
        ]),
        for (var i = 0; i < rows.length; i++)
          rows[i].error != null
              ? TableRow(decoration: rowBg(i), children: [
                  cell("Couldn't load", style: base.copyWith(color: AppColors.danger), right: true),
                  for (var c = 0; c < 3; c++) cell(''),
                ])
              : TableRow(decoration: rowBg(i), children: [
                  cell(TeamKmReportView.km(rows[i].km), right: true),
                  cell(TeamKmReportView.rupees(rows[i].amount), right: true),
                  cell(TeamKmReportView.km(rows[i].prevKm), right: true),
                  cell(TeamKmReportView.rupees(rows[i].prevAmount), right: true),
                ]),
        TableRow(decoration: totalBg, children: [
          cell(TeamKmReportView.km(t.km), style: bold, right: true),
          cell(TeamKmReportView.rupees(t.amount), style: bold, right: true),
          cell(TeamKmReportView.km(t.prevKm), style: bold, right: true),
          cell(TeamKmReportView.rupees(t.prevAmount), style: bold, right: true),
        ]),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: const BoxDecoration(border: Border(right: BorderSide(color: _rule))),
              child: fixed,
            ),
            Expanded(
              child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: scrolling),
            ),
          ],
        ),
      ),
    );
  }
}
