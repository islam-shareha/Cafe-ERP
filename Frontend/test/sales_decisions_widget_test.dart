import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cafe_app/models.dart';
import 'package:cafe_app/widgets/sales_decisions_section.dart';

SalesDecisionsBundle _sampleBundle() => SalesDecisionsBundle(
      totalDecisions: 3,
      highPriorityCount: 1,
      opportunityCount: 2,
      analyzedReviews: 12,
      analyzedOrders: 40,
      decisions: [
        SalesDecision(
          id: 'protect-8',
          type: 'protect_bestseller',
          priority: 'high',
          priorityLabel: 'أولوية عالية',
          title: 'احمِ مبيعات كافيه لاتيه',
          decision: 'راجع وصفة التحضير قبل خسارة الزبائن.',
          reason: 'مبيعاته 20 طلب لكن تقييمه نزل إلى 3.4★.',
          expectedImpact: 'حماية المبيعات المتكررة.',
          relatedProduct: 'كافيه لاتيه',
        ),
        SalesDecision(
          id: 'hidden-gem-27',
          type: 'hidden_gem',
          priority: 'opportunity',
          priorityLabel: 'فرصة نمو',
          title: 'روّج لعصير مانجو فريش',
          decision: 'أبرزه في أعلى المنيو كترشيح العملاء.',
          reason: 'تقييمه 5.0★ ومبيعاته 2 فقط.',
          expectedImpact: 'زيادة مبيعات العصائر.',
          relatedProduct: 'عصير مانجو فريش',
        ),
        SalesDecision(
          id: 'bundle-27-8',
          type: 'bundle',
          priority: 'opportunity',
          priorityLabel: 'فرصة نمو',
          title: 'عرض كومبو لاتيه + عصير مانجو',
          decision: 'قدّم المشروبين معاً بخصم 10%.',
          reason: 'يرفع متوسط قيمة الفاتورة.',
          expectedImpact: 'زيادة قيمة الطلب.',
        ),
      ],
    );

void main() {
  testWidgets('SalesDecisionsSection renders cards and filters by priority', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: SalesDecisionsSection(bundle: _sampleBundle()),
            ),
          ),
        ),
      ),
    );

    expect(find.text('قرارات مقترحة لزيادة المبيعات'), findsOneWidget);
    expect(find.text('احمِ مبيعات كافيه لاتيه'), findsOneWidget);
    expect(find.text('روّج لعصير مانجو فريش'), findsOneWidget);
    expect(find.text('راجع وصفة التحضير قبل خسارة الزبائن.'), findsOneWidget);

    await tester.tap(find.text('أولوية عالية (1)'));
    await tester.pumpAndSettle();

    expect(find.text('احمِ مبيعات كافيه لاتيه'), findsOneWidget);
    expect(find.text('روّج لعصير مانجو فريش'), findsNothing);
  });

  testWidgets('SalesDecisionsSection compact mode shows top items and triggers onOpenAll', (WidgetTester tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: SalesDecisionsSection(
                bundle: _sampleBundle(),
                compact: true,
                onOpenAll: () => tapped = true,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('احمِ مبيعات كافيه لاتيه'), findsOneWidget);
    expect(find.text('تفاصيل الآراء والقرارات'), findsOneWidget);

    await tester.tap(find.text('تفاصيل الآراء والقرارات'));
    expect(tapped, isTrue);
  });

  testWidgets('SalesDecisionsSection renders cleanly on narrow 360px mobile viewport without overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: SalesDecisionsSection(bundle: _sampleBundle()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('قرارات مقترحة لزيادة المبيعات'), findsOneWidget);
  });
}
