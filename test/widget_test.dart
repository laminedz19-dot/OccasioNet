import 'package:flutter_test/flutter_test.dart';
import 'package:occasionet/app/occasionet_app.dart';

void main() {
  testWidgets('shows branded splash screen then welcome choices', (tester) async {
    await tester.pumpWidget(const OccasionetApp());

    expect(find.text('برمجة راهم محمد لمين'), findsOneWidget);
    expect(find.text('2026@2027'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text('مرحباً بك في OccasioNet'), findsOneWidget);
    expect(find.text('إنشاء حساب جديد'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('تصفح دون تسجيل'), findsOneWidget);
  });

  testWidgets('welcome page exposes guest browsing and account entry', (tester) async {
    await tester.pumpWidget(const OccasionetApp());
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text('تصفح دون تسجيل'), findsOneWidget);
    expect(find.text('إنشاء حساب جديد'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
  });
}
