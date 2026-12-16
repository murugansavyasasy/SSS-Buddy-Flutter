import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../auth/model/TeamKmModel.dart';

/// Status Report → team export as a PDF: the same table as the Excel
/// (TripExcelExporter.buildTeamKmWorkbook), on landscape A4.
class TeamKmPdfExporter {
  static const _brand = PdfColor.fromInt(0xFF1F4E78);
  static const _totalBg = PdfColor.fromInt(0xFFDDEBF7);
  static const _rule = PdfColor.fromInt(0xFFD0D7E2);
  static const _error = PdfColor.fromInt(0xFFC62828);

  /// [buildTeamKmPdf] with the app's DM Sans (it has the ₹ sign; the
  /// PDF's built-in fonts don't).
  static Future<Uint8List> buildWithAppFonts({required DateTime month, required List<TeamKmRow> rows}) async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/Fonts/DMSans/DMSans-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/Fonts/DMSans/DMSans-Bold.ttf'));
    return buildTeamKmPdf(month: month, rows: rows, regular: regular, bold: bold);
  }

  static Future<Uint8List> buildTeamKmPdf({
    required DateTime month,
    required List<TeamKmRow> rows,
    required pw.Font regular,
    required pw.Font bold,
  }) {
    final monthFmt = DateFormat('MMMM yyyy');
    final prev = TeamKmRow.previousMonth(month);
    final prevLabel = DateFormat('MMM yyyy').format(prev);
    final num2 = NumberFormat('#,##0.00', 'en_IN');
    String km(double v) => num2.format(v);
    String rupees(double v) => '₹${num2.format(v)}';
    final rate = TeamKmRow.ratePerKm;
    final t = TeamKmTotals.of(rows);

    final base = pw.TextStyle(font: regular, fontBold: bold, fontSize: 9);
    final b = base.copyWith(fontWeight: pw.FontWeight.bold);
    const right = pw.Alignment.centerRight;
    const pad = pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4);

    pw.Widget cell(String text, {pw.TextStyle? style, pw.Alignment align = pw.Alignment.centerLeft}) =>
        pw.Container(padding: pad, alignment: align, child: pw.Text(text, style: style ?? base));

    final headers = [
      'S.No',
      'Member',
      'Total Km',
      'Total Amount',
      'Previous Month Km\n($prevLabel)',
      'Previous Month Amount\n($prevLabel)',
    ];
    const numeric = {0, 2, 3, 4, 5};

    final doc = pw.Document(title: 'Team Kilometres ${monthFmt.format(month)}');
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(28),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        header: (ctx) => ctx.pageNumber == 1
            ? pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Team Kilometres', style: b.copyWith(fontSize: 18, color: _brand)),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '${monthFmt.format(month)}  ·  Previous month: ${monthFmt.format(prev)}  ·  '
                    'Rate: ₹${rate % 1 == 0 ? rate.toInt() : rate} per km  ·  Members: ${rows.length}',
                    style: base.copyWith(fontSize: 10, color: PdfColors.grey700),
                  ),
                  pw.Text('Approx. road km, as shown in Status Report.',
                      style: base.copyWith(fontSize: 8.5, color: PdfColors.grey600)),
                  pw.SizedBox(height: 12),
                ],
              )
            : pw.SizedBox(),
        footer: (ctx) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 8),
          child: pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: base.copyWith(fontSize: 8, color: PdfColors.grey600)),
        ),
        build: (ctx) => [
          pw.Table(
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: _rule, width: 0.5),
              bottom: pw.BorderSide(color: _rule, width: 0.5),
            ),
            columnWidths: const {
              0: pw.FixedColumnWidth(32),
              1: pw.FlexColumnWidth(3),
              2: pw.FlexColumnWidth(1.2),
              3: pw.FlexColumnWidth(1.4),
              4: pw.FlexColumnWidth(1.5),
              5: pw.FlexColumnWidth(1.7),
            },
            children: [
              pw.TableRow(
                repeat: true,
                decoration: const pw.BoxDecoration(color: _brand),
                children: [
                  for (var c = 0; c < headers.length; c++)
                    cell(headers[c],
                        style: b.copyWith(color: PdfColors.white, fontSize: 8.5),
                        align: numeric.contains(c) ? right : pw.Alignment.centerLeft),
                ],
              ),
              for (var i = 0; i < rows.length; i++)
                rows[i].error != null
                    ? pw.TableRow(children: [
                        cell('${i + 1}', align: right),
                        cell(rows[i].name),
                        cell("Couldn't load", style: base.copyWith(color: _error), align: right),
                        for (var c = 0; c < 3; c++) cell(''),
                      ])
                    : pw.TableRow(
                        decoration: i.isOdd ? const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF7F9FC)) : null,
                        children: [
                          cell('${i + 1}', align: right),
                          cell(rows[i].name),
                          cell(km(rows[i].km), align: right),
                          cell(rupees(rows[i].amount), align: right),
                          cell(km(rows[i].prevKm), align: right),
                          cell(rupees(rows[i].prevAmount), align: right),
                        ],
                      ),
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: _totalBg),
                children: [
                  cell(''),
                  cell('Total', style: b),
                  cell(km(t.km), style: b, align: right),
                  cell(rupees(t.amount), style: b, align: right),
                  cell(km(t.prevKm), style: b, align: right),
                  cell(rupees(t.prevAmount), style: b, align: right),
                ],
              ),
            ],
          ),
        ],
      ),
    );
    return doc.save();
  }
}
