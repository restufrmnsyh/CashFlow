import 'package:cashflow/app/cashflow_app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('CashFlow starts without account or network configuration', (
    tester,
  ) async {
    await tester.pumpWidget(const CashFlowApp());
    expect(find.text('CashFlow'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
