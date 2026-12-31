import 'package:flutter_test/flutter_test.dart';
import 'package:occasionet/app/occasionet_app.dart';

void main() {
  testWidgets('shows the OccasioNet marketplace shell', (tester) async {
    await tester.pumpWidget(const OccasionetApp());
    expect(find.text('OccasioNet'), findsOneWidget);
    expect(find.text('تصفح حسب الفئة'), findsOneWidget);
    expect(find.text('الإعلانات الحديثة'), findsOneWidget);
  });

  testWidgets('account registration requires a phone number', (tester) async {
    await tester.pumpWidget(const OccasionetApp());

    await tester.tap(find.byTooltip('تسجيل الدخول أو إنشاء حساب'));
    await tester.pumpAndSettle();

    expect(find.text('رقم الهاتف *'), findsOneWidget);
    await tester.tap(find.text('إنشاء حساب'));
    await tester.pump();

    expect(find.text('رقم الهاتف إجباري.'), findsOneWidget);
  });
  testWidgets('favorites destination requires an account', (tester) async {
    await tester.pumpWidget(const OccasionetApp());

    await tester.tap(find.text('المفضلة'));
    await tester.pumpAndSettle();

    expect(find.text('حساب OccasioNet'), findsOneWidget);
    expect(find.text('أنشئ حسابك'), findsOneWidget);
  });

  testWidgets('messages destination requires an account', (tester) async {
    await tester.pumpWidget(const OccasionetApp());

    await tester.tap(find.text('الرسائل'));
    await tester.pumpAndSettle();

    expect(find.text('حساب OccasioNet'), findsOneWidget);
    expect(find.text('أنشئ حسابك'), findsOneWidget);
  });
}
