import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/app.dart';

void main() {
  testWidgets('shows Firebase setup guidance without credentials', (
    tester,
  ) async {
    await tester.pumpWidget(const SafereenApp());

    expect(find.text('Safereen Zone'), findsOneWidget);
    expect(find.text('Conecte seu Firebase'), findsOneWidget);
  });
}
