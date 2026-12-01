import 'package:flutter_test/flutter_test.dart';
import 'package:swami_admin_app/main.dart';

void main() {
  testWidgets('SwamiAdminApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const SwamiAdminApp());
    expect(find.byType(SwamiAdminApp), findsOneWidget);
  });
}