import 'package:flutter_test/flutter_test.dart';
import 'package:societyconnect/main.dart';

void main() {
  testWidgets('shows the login screen', (tester) async {
    await tester.pumpWidget(const SocietyApp());
    expect(find.text('Log in'), findsOneWidget);
  });
}
