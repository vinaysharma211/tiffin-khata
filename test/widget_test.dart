import 'package:flutter_test/flutter_test.dart';

import 'package:tiffin_khaata/main.dart';

void main() {
  testWidgets('App renders the home screen', (WidgetTester tester) async {
    await tester.pumpWidget(const TiffinApp());
    expect(find.text('Tiffin Khaata'), findsOneWidget);
  });
}
