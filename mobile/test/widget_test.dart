import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sup_app/main.dart';

void main() {
  testWidgets('SupApp renders splash screen and transitions to AuthScreen', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SupApp());
    expect(find.text('sup'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('تطبيق sup'), findsOneWidget);
  });
}
