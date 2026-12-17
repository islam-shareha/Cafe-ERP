import 'package:flutter_test/flutter_test.dart';
import 'package:cafe_app/main.dart';
import 'package:cafe_app/state/auth_state.dart';

void main() {
  testWidgets('Smoke test CafeApp instantiates', (WidgetTester tester) async {
    final auth = AuthState();
    await tester.pumpWidget(CafeApp(auth: auth));
    expect(find.byType(CafeApp), findsOneWidget);
  });
}
