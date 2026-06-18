import 'package:flutter_test/flutter_test.dart';
import 'package:tiffin_khaata/models/meal_record.dart';
import 'package:tiffin_khaata/models/person.dart';
import 'package:tiffin_khaata/services/bill_pdf.dart';
import 'package:tiffin_khaata/store/tiffin_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('buildBillPdf produces a valid, non-trivial PDF', () async {
    final start = DateTime(2026, 6, 1);
    final end = DateTime(2026, 6, 3);

    const result = BillResult(
      lines: {MealType.lunch: BillLine(3, 1, 60)},
      total: 180,
      autoUnverifiedCount: 1,
    );

    final days = [
      BillDay(DateTime(2026, 6, 1), const {MealType.lunch: null}),
      BillDay(DateTime(2026, 6, 2), {
        MealType.lunch: MealRecord(
          personId: 'p',
          date: '2026-06-02',
          meal: MealType.lunch,
          quantity: 1,
          auto: true,
          updatedAt: start,
        ),
      }),
      BillDay(DateTime(2026, 6, 3), const {MealType.lunch: null}),
    ];

    final bytes = await buildBillPdf(
      brand: 'Tiffin Khaata',
      personName: 'Asha',
      start: start,
      end: end,
      meals: const [MealType.lunch],
      result: result,
      includeUnverified: true,
      days: days,
      generatedAt: start,
    );

    // Valid PDFs begin with the "%PDF" magic header.
    expect(String.fromCharCodes(bytes.sublist(0, 4)), '%PDF');
    expect(bytes.length, greaterThan(500));
  });
}
