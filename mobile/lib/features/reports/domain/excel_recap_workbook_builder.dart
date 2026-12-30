import 'dart:typed_data';

import '../../../core/constants/cashflow_constants.dart';
import 'excel_recap_aggregator.dart';
import 'xlsx_zip_writer.dart';

/// Builds a native, styled, multi-sheet OOXML `.xlsx` workbook from an
/// [ExcelRecapReport].
///
/// All monetary cells store exact integer IDR values formatted with Indonesian
/// Rupiah number format (`"Rp"#,##0;-"Rp"#,##0;"Rp"0`) so Excel and Google
/// Sheets can sum, filter, and chart them natively without floating-point drift.
final class ExcelRecapWorkbookBuilder {
  const ExcelRecapWorkbookBuilder();

  Uint8List buildXlsxBytes(ExcelRecapReport report) {
    final zip = XlsxZipWriter();
    zip.addUtf8File('[Content_Types].xml', _contentTypesXml);
    zip.addUtf8File('_rels/.rels', _rootRelsXml);
    zip.addUtf8File('xl/workbook.xml', _workbookXml);
    zip.addUtf8File('xl/_rels/workbook.xml.rels', _workbookRelsXml);
    zip.addUtf8File('xl/styles.xml', _stylesXml);
    zip.addUtf8File('xl/worksheets/sheet1.xml', _buildSummarySheet(report));
    zip.addUtf8File('xl/worksheets/sheet2.xml', _buildHistorySheet(report));
    return zip.build();
  }

  String _buildSummarySheet(ExcelRecapReport report) {
    final rows = StringBuffer();
    var r = 1;

    void addRow(List<_Cell> cells, {double? height}) {
      final ht = height != null ? ' ht="$height" customHeight="1"' : '';
      rows.write('<row r="$r"$ht>');
      for (var c = 0; c < cells.length; c++) {
        rows.write(cells[c].toXml(_colLetter(c), r));
      }
      rows.write('</row>');
      r += 1;
    }

    addRow([_Cell.str('Rekap Keuangan CashFlow', style: 1)], height: 24);
    addRow([
      _Cell.str('Periode', style: 8),
      _Cell.str(report.scope.displayLabel),
    ]);
    addRow([
      _Cell.str('Diekspor pada', style: 8),
      _Cell.str(report.exportedAtLabel),
    ]);
    addRow([_Cell.str('Mata uang', style: 8), _Cell.str('IDR (Rupiah bulat)')]);
    addRow([]);

    // Section 1: Arus Kas
    addRow([
      _Cell.str('RINGKASAN ARUS KAS', style: 2),
      _Cell.str('', style: 2),
    ], height: 20);
    addRow([
      _Cell.str('Indikator', style: 3),
      _Cell.str('Nominal (IDR)', style: 3),
    ], height: 20);
    addRow([
      _Cell.str('Total Pemasukan'),
      _Cell.num(report.totalIncome, style: 6),
    ]);
    addRow([
      _Cell.str('Total Pengeluaran (termasuk biaya admin transfer)'),
      _Cell.num(report.totalExpense, style: 7),
    ]);
    addRow([
      _Cell.str('Selisih Bersih (Pemasukan - Pengeluaran)', style: 5),
      _Cell.num(report.netCashFlow, style: 5),
    ]);
    addRow([
      _Cell.str('Total Pokok Transfer (netral, bukan pemasukan/pengeluaran)'),
      _Cell.num(report.totalTransferPrincipal, style: 4),
    ]);
    addRow([
      _Cell.str('Total Biaya Admin Transfer (dihitung sekali di pengeluaran)'),
      _Cell.num(report.totalTransferFee, style: 4),
    ]);
    addRow([
      _Cell.str('Jumlah Transaksi'),
      _Cell.num(report.transactionCount, style: 9),
    ]);
    addRow([
      _Cell.str('Jumlah Transfer'),
      _Cell.num(report.transferCount, style: 9),
    ]);
    addRow([]);

    // Section 2: Saldo Dompet
    addRow([
      _Cell.str('SALDO DOMPET SAAT INI', style: 2),
      _Cell.str('', style: 2),
      _Cell.str('', style: 2),
      _Cell.str('', style: 2),
    ], height: 20);
    addRow([
      _Cell.str('Nama Dompet', style: 3),
      _Cell.str('Jenis', style: 3),
      _Cell.str('Status', style: 3),
      _Cell.str('Saldo Saat Ini (IDR)', style: 3),
    ], height: 20);
    for (final w in report.wallets) {
      addRow([
        _Cell.str(w.wallet.name),
        _Cell.str(_walletTypeLabel(w.wallet.type)),
        _Cell.str(w.wallet.isArchived ? 'Diarsipkan' : 'Aktif'),
        _Cell.num(w.balance, style: 4),
      ]);
    }
    addRow([
      _Cell.str('Total Saldo Semua Dompet', style: 5),
      _Cell.str('', style: 5),
      _Cell.str('', style: 5),
      _Cell.num(report.totalWalletBalance, style: 5),
    ]);
    addRow([]);

    // Section 3: Ringkasan per Kategori
    addRow([
      _Cell.str('RINGKASAN PER KATEGORI', style: 2),
      _Cell.str('', style: 2),
      _Cell.str('', style: 2),
      _Cell.str('', style: 2),
    ], height: 20);
    addRow([
      _Cell.str('Jenis', style: 3),
      _Cell.str('Kategori', style: 3),
      _Cell.str('Jumlah', style: 3),
      _Cell.str('Total Nominal (IDR)', style: 3),
    ], height: 20);
    if (report.categoryBreakdown.isEmpty) {
      addRow([_Cell.str('Belum ada transaksi pada periode ini.', style: 8)]);
    } else {
      for (final item in report.categoryBreakdown) {
        addRow([
          _Cell.str(item.kindLabel),
          _Cell.str(item.categoryName),
          _Cell.num(item.count, style: 9),
          _Cell.num(
            item.totalAmount,
            style: item.kindLabel == 'Pemasukan' ? 6 : 7,
          ),
        ]);
      }
    }

    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <cols>
    <col min="1" max="1" width="46" customWidth="1"/>
    <col min="2" max="2" width="26" customWidth="1"/>
    <col min="3" max="3" width="16" customWidth="1"/>
    <col min="4" max="4" width="22" customWidth="1"/>
  </cols>
  <sheetData>$rows</sheetData>
</worksheet>''';
  }

  String _buildHistorySheet(ExcelRecapReport report) {
    final rows = StringBuffer();
    var r = 1;

    void addRow(List<_Cell> cells, {double? height}) {
      final ht = height != null ? ' ht="$height" customHeight="1"' : '';
      rows.write('<row r="$r"$ht>');
      for (var c = 0; c < cells.length; c++) {
        rows.write(cells[c].toXml(_colLetter(c), r));
      }
      rows.write('</row>');
      r += 1;
    }

    addRow([
      _Cell.str('Tanggal (WIB)', style: 3),
      _Cell.str('Waktu (WIB)', style: 3),
      _Cell.str('Jenis', style: 3),
      _Cell.str('Kategori', style: 3),
      _Cell.str('Dompet', style: 3),
      _Cell.str('Dompet Tujuan', style: 3),
      _Cell.str('Nominal (IDR)', style: 3),
      _Cell.str('Biaya Admin (IDR)', style: 3),
      _Cell.str('Catatan', style: 3),
    ], height: 22);

    if (report.historyRows.isEmpty) {
      addRow([
        _Cell.str(
          'Belum ada transaksi atau transfer pada periode ini.',
          style: 8,
        ),
      ]);
    } else {
      for (final row in report.historyRows) {
        final amountStyle = switch (row.kindLabel) {
          'Pemasukan' => 6,
          'Pengeluaran' => 7,
          _ => 4,
        };
        addRow([
          _Cell.str(row.dateLabel),
          _Cell.str(row.timeLabel),
          _Cell.str(row.kindLabel),
          _Cell.str(row.categoryName),
          _Cell.str(row.walletName),
          _Cell.str(row.destinationWalletName),
          _Cell.num(row.amount, style: amountStyle),
          _Cell.num(row.fee, style: 4),
          _Cell.str(row.note),
        ]);
      }
    }

    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetViews>
    <sheetView workbookViewId="0">
      <pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>
    </sheetView>
  </sheetViews>
  <cols>
    <col min="1" max="1" width="15" customWidth="1"/>
    <col min="2" max="2" width="13" customWidth="1"/>
    <col min="3" max="3" width="14" customWidth="1"/>
    <col min="4" max="4" width="24" customWidth="1"/>
    <col min="5" max="5" width="20" customWidth="1"/>
    <col min="6" max="6" width="20" customWidth="1"/>
    <col min="7" max="7" width="18" customWidth="1"/>
    <col min="8" max="8" width="18" customWidth="1"/>
    <col min="9" max="9" width="38" customWidth="1"/>
  </cols>
  <sheetData>$rows</sheetData>
</worksheet>''';
  }

  static String _walletTypeLabel(String type) => switch (type) {
    WalletTypeValues.cash => 'Tunai',
    WalletTypeValues.bank => 'Bank',
    WalletTypeValues.ewallet => 'E-Wallet',
    _ => type,
  };

  static String _colLetter(int index) {
    var n = index + 1;
    final sb = StringBuffer();
    while (n > 0) {
      final rem = (n - 1) % 26;
      sb.writeCharCode(65 + rem);
      n = (n - 1) ~/ 26;
    }
    return sb.toString().split('').reversed.join();
  }

  static const _contentTypesXml =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
</Types>''';

  static const _rootRelsXml =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''';

  static const _workbookXml =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="Ringkasan" sheetId="1" r:id="rId1"/>
    <sheet name="Riwayat Transaksi" sheetId="2" r:id="rId2"/>
  </sheets>
</workbook>''';

  static const _workbookRelsXml =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>
  <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>''';

  static const _stylesXml =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <numFmts count="2">
    <numFmt numFmtId="164" formatCode="&quot;Rp&quot;#,##0;-&quot;Rp&quot;#,##0;&quot;Rp&quot;0"/>
    <numFmt numFmtId="165" formatCode="#,##0"/>
  </numFmts>
  <fonts count="6">
    <font><sz val="10"/><color rgb="FF16192B"/><name val="Calibri"/></font>
    <font><b/><sz val="14"/><color rgb="FF16192B"/><name val="Calibri"/></font>
    <font><b/><sz val="10"/><color rgb="FF3734A8"/><name val="Calibri"/></font>
    <font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
    <font><sz val="10"/><color rgb="FF106D53"/><name val="Calibri"/></font>
    <font><sz val="10"/><color rgb="FFA93749"/><name val="Calibri"/></font>
  </fonts>
  <fills count="4">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FFEEF0FF"/></patternFill></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FF3734A8"/></patternFill></fill>
  </fills>
  <borders count="2">
    <border><left/><right/><top/><bottom/><diagonal/></border>
    <border><left/><right/><top/><bottom style="thin"><color rgb="FFE8EAF1"/></bottom><diagonal/></border>
  </borders>
  <cellStyleXfs count="1">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
  </cellStyleXfs>
  <cellXfs count="10">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0"/>
    <xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0"/>
    <xf numFmtId="0" fontId="3" fillId="3" borderId="1" xfId="0"/>
    <xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1"/>
    <xf numFmtId="164" fontId="2" fillId="2" borderId="1" xfId="0" applyNumberFormat="1"/>
    <xf numFmtId="164" fontId="4" fillId="0" borderId="1" xfId="0" applyNumberFormat="1"/>
    <xf numFmtId="164" fontId="5" fillId="0" borderId="1" xfId="0" applyNumberFormat="1"/>
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="165" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1"/>
  </cellXfs>
</styleSheet>''';
}

final class _Cell {
  const _Cell._({this.text, this.number, required this.style});

  factory _Cell.str(String value, {int style = 0}) =>
      _Cell._(text: value, style: style);

  factory _Cell.num(int value, {int style = 0}) =>
      _Cell._(number: value, style: style);

  final String? text;
  final int? number;
  final int style;

  String toXml(String col, int row) {
    final ref = '$col$row';
    if (number != null) {
      return '<c r="$ref" s="$style"><v>$number</v></c>';
    }
    final sanitized = _escapeXml(_stripControlChars(text ?? ''));
    return '<c r="$ref" s="$style" t="inlineStr"><is><t xml:space="preserve">$sanitized</t></is></c>';
  }

  static String _stripControlChars(String input) =>
      input.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

  static String _escapeXml(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
