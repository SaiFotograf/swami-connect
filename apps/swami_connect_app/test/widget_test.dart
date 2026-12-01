import 'package:flutter_test/flutter_test.dart';
import 'package:swami_connect_app/main.dart';

void main() {
  testWidgets('SwamiConnectApp renders smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const SwamiConnectApp());
    expect(find.byType(SwamiConnectApp), findsOneWidget);
  });
}