import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:occasionet/app/occasionet_app.dart';

void main() {
  testWidgets('shows the OccasioNet marketplace shell', (tester) async {
    await tester.pumpWidget(const OccasionetApp());
    expect(find.text('OccasioNet'), findsOneWidget);
    expect(find.text('تصفح حسب الفئة'), findsOneWidget);
    expect(find.text('الإعلانات الحديثة'), findsOneWidget);
  });
}
