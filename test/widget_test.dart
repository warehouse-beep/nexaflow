import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:warehouse_ops/main.dart';

void main() {
  testWidgets('WarehouseOpsApp renders startup error view when unconfigured',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: WarehouseOpsApp(startupError: 'خطأ تجريبي'),
      ),
    );

    expect(find.text('خطأ تجريبي'), findsOneWidget);
  });
}
