import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/meal_record.dart';
import '../models/person.dart';
import '../store/tiffin_store.dart';

const _monthAbbr = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

/// One day of the billed period with this person's record per subscribed meal.
class BillDay {
  final DateTime date;
  final Map<MealType, MealRecord?> records;
  const BillDay(this.date, this.records);
}

/// Build a shareable invoice PDF for one customer over a date range.
///
/// Pure (no platform channels), so it runs in tests and can be handed to
/// `Printing.sharePdf`. The rupee sign isn't in the built-in PDF fonts, so
/// amounts are prefixed with `Rs ` to stay reliable without bundling a font.
Future<Uint8List> buildBillPdf({
  required String brand,
  required String personName,
  required DateTime start,
  required DateTime end,
  required List<MealType> meals,
  required BillResult result,
  required bool includeUnverified,
  required List<BillDay> days,
  required DateTime generatedAt,
}) async {
  final doc = pw.Document();
  final theme = pw.ThemeData.base();

  final dayCount = end.difference(start).inDays + 1;
  final total = result.lines.values
      .fold<double>(0, (s, l) => s + l.subtotalFor(includeUnverified));

  doc.addPage(
    pw.MultiPage(
      theme: theme,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (context) => [
        _header(brand, personName, start, end, dayCount, generatedAt),
        pw.SizedBox(height: 24),
        _breakdown(meals, result, includeUnverified),
        pw.SizedBox(height: 12),
        _totalRow(total),
        if (result.autoUnverifiedCount > 0) ...[
          pw.SizedBox(height: 10),
          _unverifiedNote(result.autoUnverifiedCount, includeUnverified),
        ],
        pw.SizedBox(height: 28),
        pw.Text('DAILY DELIVERIES',
            style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.grey700,
                letterSpacing: 1)),
        pw.SizedBox(height: 8),
        _dailyTable(meals, days),
        pw.SizedBox(height: 8),
        pw.Text(
          'Numbers are tiffins delivered. "*" marks auto-filled tiffins not yet '
          'verified by the vendor. "-" means none.',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ],
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Page ${context.pageNumber} of ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ),
    ),
  );

  return doc.save();
}

pw.Widget _header(String brand, String personName, DateTime start,
    DateTime end, int dayCount, DateTime generatedAt) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(brand,
              style: pw.TextStyle(
                  fontSize: 22, fontWeight: pw.FontWeight.bold)),
          pw.Text('INVOICE',
              style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey600)),
        ],
      ),
      pw.Divider(color: PdfColors.grey400),
      pw.SizedBox(height: 8),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('BILLED TO',
                  style: const pw.TextStyle(
                      fontSize: 9, color: PdfColors.grey600)),
              pw.SizedBox(height: 2),
              pw.Text(personName,
                  style: pw.TextStyle(
                      fontSize: 14, fontWeight: pw.FontWeight.bold)),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                '${_fmtDate(start)}  -  ${_fmtDate(end)}',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
              pw.Text('$dayCount day${dayCount == 1 ? '' : 's'}',
                  style: const pw.TextStyle(
                      fontSize: 10, color: PdfColors.grey600)),
              pw.SizedBox(height: 2),
              pw.Text('Generated ${_fmtDate(generatedAt)}',
                  style: const pw.TextStyle(
                      fontSize: 9, color: PdfColors.grey600)),
            ],
          ),
        ],
      ),
    ],
  );
}

pw.Widget _breakdown(
    List<MealType> meals, BillResult result, bool includeUnverified) {
  final rows = <List<String>>[];
  for (final meal in meals) {
    final line = result.lines[meal];
    if (line == null) continue;
    final qty = line.billable(includeUnverified);
    if (qty == 0 && line.count == 0) continue;
    rows.add([
      meal.label,
      '$qty',
      'Rs ${_money(line.unitPrice)}',
      'Rs ${_money(line.subtotalFor(includeUnverified))}',
    ]);
  }

  return pw.TableHelper.fromTextArray(
    headers: const ['Meal', 'Qty', 'Rate', 'Amount'],
    data: rows,
    headerStyle: pw.TextStyle(
        fontWeight: pw.FontWeight.bold, fontSize: 10, color: PdfColors.white),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey700),
    cellStyle: const pw.TextStyle(fontSize: 10),
    cellAlignments: {
      0: pw.Alignment.centerLeft,
      1: pw.Alignment.centerRight,
      2: pw.Alignment.centerRight,
      3: pw.Alignment.centerRight,
    },
    columnWidths: {
      0: const pw.FlexColumnWidth(3),
      1: const pw.FlexColumnWidth(1),
      2: const pw.FlexColumnWidth(2),
      3: const pw.FlexColumnWidth(2),
    },
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
  );
}

pw.Widget _totalRow(double total) {
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: pw.BoxDecoration(
      color: PdfColors.blueGrey50,
      borderRadius: pw.BorderRadius.circular(6),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text('AMOUNT DUE',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
        pw.Text('Rs ${_money(total)}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 16)),
      ],
    ),
  );
}

pw.Widget _unverifiedNote(int count, bool includeUnverified) {
  final msg = includeUnverified
      ? '$count auto-filled tiffin${count == 1 ? '' : 's'} (cutoff missed) are '
          'included in this total.'
      : '$count auto-filled tiffin${count == 1 ? '' : 's'} (cutoff missed) are '
          'excluded from this total.';
  return pw.Text(msg,
      style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700));
}

pw.Widget _dailyTable(List<MealType> meals, List<BillDay> days) {
  final headers = ['Date', ...meals.map((m) => m.label)];
  final data = <List<String>>[];
  for (final d in days) {
    final row = <String>[_fmtDate(d.date)];
    for (final meal in meals) {
      final r = d.records[meal];
      if (r == null || r.quantity == 0) {
        row.add('-');
      } else {
        row.add('${r.quantity}${r.auto ? '*' : ''}');
      }
    }
    data.add(row);
  }

  return pw.TableHelper.fromTextArray(
    headers: headers,
    data: data,
    headerStyle: pw.TextStyle(
        fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey700),
    cellStyle: const pw.TextStyle(fontSize: 9),
    cellAlignments: {
      0: pw.Alignment.centerLeft,
      for (var i = 1; i <= meals.length; i++) i: pw.Alignment.center,
    },
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
  );
}

String _fmtDate(DateTime d) => '${d.day} ${_monthAbbr[d.month - 1]} ${d.year}';

String _money(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
