import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/main.dart';

void main() {
  testWidgets('App initializes test', (WidgetTester tester) async {
    await tester.pumpWidget(const LinkSaverApp());
    expect(find.byType(LinkSaverApp), findsOneWidget);
  });
}
