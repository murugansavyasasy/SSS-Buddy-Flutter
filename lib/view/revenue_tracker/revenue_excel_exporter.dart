import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../auth/model/RevenueTrackerModel.dart';

/// Revenue Tracker as an .xlsx laid out exactly like the web dashboard:
///
///   MONTH | BILLING: Budget incl. GST, ACTUAL incl. GST (Proforma, Active,
///   Total), Variance | COLLECTION: Budget incl. GST, Actual, Variance |
///   PENDING: To be collected
///
/// one row per month, then Total. Written as plain SpreadsheetML (rather than
/// through the `excel` package) so the header bands, rich-text headings,
/// thick section lines, frozen header/Month column and hidden gridlines come
/// out the same in Excel, Google Sheets and Numbers.
class RevenueExcelExporter {
  static String fileName(RevenueTracker data) {
    final fy = data.financialYear.label.replaceAll(RegExp(r'[^0-9A-Za-z-]+'), '_');
    return fy.isEmpty ? 'Revenue_Tracker.xlsx' : 'Revenue_Tracker_FY_$fy.xlsx';
  }

  /// Builds the file and opens the share sheet (Save to Files, WhatsApp, mail…).
  static Future<void> exportAndShare(RevenueTracker data, {Rect? shareOrigin}) async {
    final bytes = buildWorkbook(data);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${fileName(data)}');
    await file.writeAsBytes(bytes, flush: true);
    final fy = data.financialYear.label;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
        subject: fy.isEmpty ? 'Revenue Tracker' : 'Revenue Tracker - FY $fy',
        sharePositionOrigin: shareOrigin,
      ),
    );
  }

  // Colours (RGB), as on the dashboard.
  static const _ink = '111827';
  static const _muted = '6B7280';
  static const _grey = '9CA3AF';
  static const _billing = '3730A3';
  static const _billingBand = 'E0E7FF';
  static const _billingHead = 'EEF2FF';
  static const _collection = '2E6B4F';
  static const _collectionBand = 'DCFCE7';
  static const _collectionHead = 'F0FDF4';
  static const _pending = 'C2410C';
  static const _pendingBand = 'FFEDD5';
  static const _pendingHead = 'FFF7ED';
  static const _monthHead = 'F3F5F9';
  static const _budgetBg = 'FDFBEA';
  static const _ahead = '15803D';
  static const _behind = 'B91C1C';
  static const _rowLine = 'EDF0F5';
  static const _totalLine = 'CBD2DD';
  static const _actualLine = 'D9DEF5';

  /// Column of each field (A = 0).
  static const _cBudgetB = 1, _cProforma = 2, _cActive = 3, _cTotal = 4, _cVarB = 5;
  static const _cBudgetC = 6, _cActualC = 7, _cVarC = 8, _cPending = 9;

  /// Section start columns carry the thick coloured line.
  static String? _sectionLine(int c) => switch (c) {
    _cBudgetB => _billing,
    _cBudgetC => _collection,
    _cPending => _pending,
    _ => null,
  };

  static String? _headFill(int c) => c == 0
      ? _monthHead
      : c <= _cVarB
      ? _billingHead
      : c <= _cVarC
      ? _collectionHead
      : _pendingHead;

  static List<int> buildWorkbook(RevenueTracker data) {
    final st = _Styles();
    final rows = <int, List<(int, String)>>{};
    final heights = <int, double>{};
    final merges = <String>[];

    void cell(int c, int r, String xml) => (rows[r] ??= []).add((c, xml));
    String ref(int c, int r) => '${String.fromCharCode(65 + c)}${r + 1}';

    void text(int c, int r, String s, int style) =>
        cell(c, r, '<c r="${ref(c, r)}" s="$style" t="inlineStr"><is><t xml:space="preserve">${_esc(s)}</t></is></c>');
    void rich(int c, int r, List<(String, bool)> runs, int style, {double size = 10, String color = _muted}) {
      final xml = StringBuffer('<c r="${ref(c, r)}" s="$style" t="inlineStr"><is>');
      for (final (s, bold) in runs) {
        xml.write('<r><rPr>${bold ? '<b/>' : ''}<sz val="$size"/><color rgb="FF$color"/><rFont val="Arial"/></rPr>');
        xml.write('<t xml:space="preserve">${_esc(s)}</t></r>');
      }
      xml.write('</is></c>');
      cell(c, r, xml.toString());
    }

    void number(int c, int r, double v, int style) =>
        cell(c, r, '<c r="${ref(c, r)}" s="$style"><v>${_num(v)}</v></c>');
    void blank(int c, int r, int style) => cell(c, r, '<c r="${ref(c, r)}" s="$style"/>');

    // ── Title ──
    final fy = data.financialYear.label;
    text(0, 0, fy.isEmpty ? 'Revenue Tracker' : 'Revenue Tracker · FY $fy', st.xf(bold: true, size: 14));
    text(
      0,
      1,
      'Company-wide · budget vs actual, month by month · amounts in ₹ incl. GST',
      st.xf(color: _muted, size: 10),
    );
    heights[0] = 24;
    heights[2] = 8;

    // ── Header: band row, ACTUAL row, column-name row ──
    const hBand = 3, hActual = 4, hCols = 5;
    heights[hBand] = 24;
    heights[hActual] = 20;
    heights[hCols] = 30;

    // MONTH spans all three header rows.
    final monthHead = st.xf(bold: true, size: 10, color: _muted, fill: _monthHead, h: 'left', v: 'bottom', indent: 1);
    text(0, hBand, 'MONTH', monthHead);
    blank(0, hActual, monthHead);
    blank(0, hCols, monthHead);
    merges.add('A${hBand + 1}:A${hCols + 1}');

    // Section bands.
    for (final (from, to, label, color, fill) in [
      (_cBudgetB, _cVarB, 'BILLING', _billing, _billingBand),
      (_cBudgetC, _cVarC, 'COLLECTION', _collection, _collectionBand),
      (_cPending, _cPending, 'PENDING', _pending, _pendingBand),
    ]) {
      for (var c = from; c <= to; c++) {
        final s = st.xf(bold: true, size: 11, color: color, fill: fill, h: 'center', left: _sectionLine(c));
        c == from ? text(c, hBand, label, s) : blank(c, hBand, s);
      }
      if (to > from) merges.add('${ref(from, hBand)}:${ref(to, hBand)}');
    }

    // ACTUAL incl. GST over Proforma / Active / Total.
    for (var c = _cProforma; c <= _cTotal; c++) {
      final s = st.xf(
        bold: true,
        size: 10,
        color: _muted,
        fill: _billingHead,
        h: 'center',
        v: 'center',
        bottom: _actualLine,
      );
      c == _cProforma ? rich(c, hActual, [('ACTUAL ', true), ('incl. GST', false)], s) : blank(c, hActual, s);
    }
    merges.add('${ref(_cProforma, hActual)}:${ref(_cTotal, hActual)}');

    // Column names; those not under ACTUAL span both lower header rows.
    final heads = <int, List<(String, bool)>>{
      _cBudgetB: [('BUDGET', true), ('\nincl. GST', false)],
      _cProforma: [('Proforma', true)],
      _cActive: [('Active', true)],
      _cTotal: [('Total', true)],
      _cVarB: [('VARIANCE', true)],
      _cBudgetC: [('BUDGET', true), ('\nincl. GST', false)],
      _cActualC: [('ACTUAL', true)],
      _cVarC: [('VARIANCE', true)],
      _cPending: [('TO BE COLLECTED', true)],
    };
    for (final MapEntry(key: c, value: runs) in heads.entries) {
      final s = st.xf(
        bold: true,
        size: 10,
        color: _muted,
        fill: _headFill(c),
        h: 'right',
        v: 'bottom',
        wrap: true,
        left: _sectionLine(c),
        indent: 1,
      );
      final underActual = c >= _cProforma && c <= _cTotal;
      if (underActual) {
        rich(c, hCols, runs, s, size: 10.5, color: '4B5563');
      } else {
        rich(c, hActual, runs, s);
        blank(c, hCols, s);
        merges.add('${ref(c, hActual)}:${ref(c, hCols)}');
      }
    }

    // ── Months, then Total ──
    void line(int r, RevenueRow m, {bool total = false, bool future = false}) {
      heights[r] = total ? 26 : 22;
      final fg = future ? _grey : _ink;
      final fill = total ? _monthHead : null;
      final top = total ? _totalLine : null;
      final bottom = total ? null : _rowLine;

      int money({bool bold = false, String? color, String? bg, int? col}) => st.xf(
        bold: bold || total,
        color: color ?? fg,
        fill: bg ?? fill,
        numFmt: _Styles.inr,
        h: 'right',
        top: top,
        bottom: bottom,
        left: col == null ? null : _sectionLine(col),
        indent: 1,
      );

      void amount(int c, double v, {bool bold = false, String? color}) =>
          number(c, r, v, money(bold: bold, color: color, col: c));

      void budget(int c, double? v) {
        final bg = total ? null : _budgetBg;
        v == null ? text(c, r, '—', money(color: _grey, bg: bg, col: c)) : number(c, r, v, money(bg: bg, col: c));
      }

      void variance(int c, double? p) {
        final neutral = future || p == null || (p * 10).round() == 0;
        final s = st.xf(
          bold: p != null,
          color: neutral ? _grey : (p > 0 ? _ahead : _behind),
          fill: fill,
          numFmt: _Styles.pct,
          h: 'right',
          top: top,
          bottom: bottom,
          indent: 1,
        );
        p == null ? text(c, r, '—', s) : number(c, r, p / 100, s);
      }

      text(
        0,
        r,
        total ? 'Total' : m.monthLabel,
        st.xf(bold: true, size: 11, color: fg, fill: fill, h: 'left', top: top, bottom: bottom, indent: 1),
      );
      final b = m.actualBilling;
      budget(_cBudgetB, m.budgetBilling);
      amount(_cProforma, b.proforma);
      amount(_cActive, b.active);
      amount(_cTotal, b.total, bold: true);
      variance(_cVarB, m.billingVariancePct);
      budget(_cBudgetC, m.budgetCollection);
      amount(_cActualC, m.actualCollection, bold: true);
      variance(_cVarC, m.collectionVariancePct);
      amount(_cPending, m.pendingToCollect, bold: true, color: future || m.pendingToCollect <= 0 ? _grey : _pending);
    }

    var r = hCols + 1;
    for (var i = 0; i < data.rows.length; i++) {
      line(r++, data.rows[i], future: data.isFuture(i));
    }
    line(r++, data.totals, total: true);

    r++;
    text(
      0,
      r,
      'Billing, Collection and Pending are three separate measures; each variance compares only within its own '
      'section. Variance = (actual − budget) ÷ budget; it shows "—" until a budget is entered, and the year total '
      'compares only the months that have a budget. Pending covers both proformas and tax invoices.',
      st.xf(color: _muted, size: 9.5),
    );

    // ── Assemble ──
    const widths = [14.0, 17.0, 15.0, 15.0, 16.0, 12.0, 17.0, 16.0, 12.0, 18.0];
    final sheet = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">',
      )
      ..write('<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>')
      ..write('<dimension ref="A1:J${r + 1}"/>')
      ..write('<sheetViews><sheetView workbookViewId="0" showGridLines="0" zoomScale="110">')
      ..write(
        '<pane xSplit="1" ySplit="${hCols + 1}" topLeftCell="B${hCols + 2}" activePane="bottomRight" state="frozen"/>',
      )
      ..write('<selection pane="bottomRight" activeCell="B${hCols + 2}" sqref="B${hCols + 2}"/>')
      ..write('</sheetView></sheetViews>')
      ..write('<sheetFormatPr defaultRowHeight="15"/>')
      ..write('<cols>');
    for (var c = 0; c < widths.length; c++) {
      sheet.write('<col min="${c + 1}" max="${c + 1}" width="${widths[c]}" customWidth="1"/>');
    }
    sheet.write('</cols><sheetData>');
    for (final row in heights.keys) {
      rows.putIfAbsent(row, () => []); // spacer rows with only a height
    }
    for (final row in rows.keys.toList()..sort()) {
      final ht = heights[row];
      sheet.write('<row r="${row + 1}"${ht == null ? '' : ' ht="$ht" customHeight="1"'}>');
      // Cells must be in column order.
      for (final (_, xml) in rows[row]!..sort((a, b) => a.$1.compareTo(b.$1))) {
        sheet.write(xml);
      }
      sheet.write('</row>');
    }
    sheet
      ..write('</sheetData>')
      ..write('<mergeCells count="${merges.length}">')
      ..writeAll(merges.map((m) => '<mergeCell ref="$m"/>'))
      ..write('</mergeCells>')
      ..write('<pageMargins left="0.4" right="0.4" top="0.5" bottom="0.5" header="0.3" footer="0.3"/>')
      ..write('<pageSetup orientation="landscape" fitToWidth="1" fitToHeight="0"/>')
      ..write('</worksheet>');

    final files = <String, String>{
      '[Content_Types].xml':
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          '</Types>',
      '_rels/.rels':
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>',
      'xl/workbook.xml':
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="Revenue Tracker" sheetId="1" r:id="rId1"/></sheets>'
          '<definedNames><definedName name="_xlnm.Print_Titles" localSheetId="0">\'Revenue Tracker\'!\$${hBand + 1}:\$${hCols + 1}</definedName></definedNames>'
          '</workbook>',
      'xl/_rels/workbook.xml.rels':
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
          '</Relationships>',
      'xl/styles.xml': st.toXml(),
      'xl/worksheets/sheet1.xml': sheet.toString(),
    };

    final archive = Archive();
    for (final MapEntry(key: name, value: xml) in files.entries) {
      final bytes = utf8.encode(xml);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }
    return ZipEncoder().encode(archive) ?? const [];
  }

  static String _num(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  static String _esc(String s) =>
      s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
}

/// Fonts, fills, borders and cell formats, each written once.
class _Styles {
  /// ₹ with Indian grouping: ₹95,697 · ₹13,13,006 · ₹1,08,64,548.
  static const inr = 164;

  /// +23.8% / -15.6%.
  static const pct = 165;

  final _fonts = <String>['<font><sz val="10"/><color rgb="FF111827"/><name val="Arial"/><family val="2"/></font>'];
  final _fills = <String>[
    '<fill><patternFill patternType="none"/></fill>',
    '<fill><patternFill patternType="gray125"/></fill>',
  ];
  final _borders = <String>['<border><left/><right/><top/><bottom/><diagonal/></border>'];
  final _xfs = <String>['<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'];

  int _index(List<String> list, String xml) {
    final i = list.indexOf(xml);
    if (i >= 0) return i;
    list.add(xml);
    return list.length - 1;
  }

  int xf({
    bool bold = false,
    double size = 10.5,
    String color = '111827',
    String? fill,
    int numFmt = 0,
    String h = 'general',
    String v = 'center',
    bool wrap = false,
    int indent = 0,
    String? left,
    String? top,
    String? bottom,
  }) {
    final font = _index(
      _fonts,
      '<font>${bold ? '<b/>' : ''}<sz val="$size"/><color rgb="FF$color"/><name val="Arial"/><family val="2"/></font>',
    );
    final fillId = fill == null
        ? 0
        : _index(
            _fills,
            '<fill><patternFill patternType="solid"><fgColor rgb="FF$fill"/><bgColor indexed="64"/></patternFill></fill>',
          );
    String side(String tag, String? rgb, String weight) =>
        rgb == null ? '<$tag/>' : '<$tag style="$weight"><color rgb="FF$rgb"/></$tag>';
    final border = _index(
      _borders,
      '<border>${side('left', left, 'thick')}<right/>${side('top', top, 'medium')}${side('bottom', bottom, 'thin')}<diagonal/></border>',
    );
    final align =
        '<alignment horizontal="$h" vertical="$v"${wrap ? ' wrapText="1"' : ''}${indent > 0 ? ' indent="$indent"' : ''}/>';
    return _index(
      _xfs,
      '<xf numFmtId="$numFmt" fontId="$font" fillId="$fillId" borderId="$border" xfId="0" applyNumberFormat="1" '
      'applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">$align</xf>',
    );
  }

  String toXml() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<numFmts count="2">'
      '<numFmt numFmtId="$inr" formatCode="[&gt;=10000000][\$₹-4009]##\\,##\\,##\\,##0;[&gt;=100000][\$₹-4009]##\\,##\\,##0;[\$₹-4009]##,##0"/>'
      '<numFmt numFmtId="$pct" formatCode="+0.0%;-0.0%;0.0%"/>'
      '</numFmts>'
      '<fonts count="${_fonts.length}">${_fonts.join()}</fonts>'
      '<fills count="${_fills.length}">${_fills.join()}</fills>'
      '<borders count="${_borders.length}">${_borders.join()}</borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="${_xfs.length}">${_xfs.join()}</cellXfs>'
      '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
      '</styleSheet>';
}
