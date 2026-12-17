import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:cafe_app/models.dart';
import 'package:cafe_app/screens/kitchen_view.dart';
import 'package:cafe_app/state/app_prefs_state.dart';
import 'package:cafe_app/state/auth_state.dart';
import 'package:cafe_app/state/cafe_state.dart';
import 'package:cafe_app/theme.dart';

void main() {
  testWidgets('KitchenView shows accept/edit for pending orders and hides edit after accept', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final auth = AuthState()
      ..username = 'admin1'
      ..role = 'admin';
    final prefs = AppPrefsState();
    final cafe = CafeState()
      ..staffMembers = [
        StaffMember(
          id: 1,
          name: 'كريم الباريستا',
          role: 'باريستا محترف',
          phone: '01000000001',
          nationalId: '',
          salary: 4000,
          salaryType: 'monthly',
          shiftPreference: 'morning',
          status: 'active',
          notes: '',
        ),
      ]
      ..kitchen = [
        KitchenOrder(
          id: '101',
          table: 'طاولة 3',
          paymentType: 'كاش',
          items: [OrderItem(id: 1, name: 'إسبريسو', price: 40, category: 'hot_drinks', qty: 1)],
          time: '10:00 ص',
          kitchenStatus: 'pending',
        ),
        KitchenOrder(
          id: '102',
          table: 'طاولة 5',
          paymentType: 'فيزا',
          items: [OrderItem(id: 2, name: 'كابتشينو', price: 55, category: 'hot_drinks', qty: 2)],
          time: '10:05 ص',
          kitchenStatus: 'accepted',
          baristaName: 'كريم الباريستا',
        ),
      ];

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthState>.value(value: auth),
          ChangeNotifierProvider<CafeState>.value(value: cafe),
          ChangeNotifierProvider<AppPrefsState>.value(value: prefs),
        ],
        child: MaterialApp(
          theme: buildDarkTheme(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: KitchenView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('استلام الطلب'), findsOneWidget);
    expect(find.text('تعديل الطلب'), findsOneWidget);
    expect(find.text('تم تجهيز الطلب'), findsOneWidget);
    expect(find.text('الباريستا: كريم الباريستا'), findsOneWidget);
    expect(find.text('الباريستا: لم يُحدد بعد'), findsOneWidget);
    expect(find.text('تم الاستلام — التعديل غير متاح بعد الاستلام'), findsOneWidget);
    expect(find.text('وضع تشغيل المطبخ (شاشة / ماكينة طباعة)'), findsOneWidget);
    expect(find.text('شاشة فقط'), findsOneWidget);
    expect(find.text('ماكينة طباعة فقط'), findsOneWidget);
    expect(find.text('شاشة + طباعة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('KitchenView reflects kitchenPrinterEnabled and disabled kitchenScreenEnabled state', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final auth = AuthState()
      ..username = 'admin1'
      ..role = 'admin';
    final prefs = AppPrefsState();
    final cafe = CafeState()
      ..kitchenScreenEnabled = true
      ..kitchenPrinterEnabled = true
      ..kitchen = [
        KitchenOrder(
          id: '105',
          table: 'طاولة 1',
          paymentType: 'كاش',
          items: [OrderItem(id: 1, name: 'لاتيه', price: 60, category: 'hot_drinks', qty: 1)],
          time: '11:00 ص',
          kitchenStatus: 'pending',
        ),
      ];

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthState>.value(value: auth),
          ChangeNotifierProvider<CafeState>.value(value: cafe),
          ChangeNotifierProvider<AppPrefsState>.value(value: prefs),
        ],
        child: MaterialApp(
          theme: buildDarkTheme(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: KitchenView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('طباعة تذكرة المطبخ'), findsOneWidget);
    expect(tester.takeException(), isNull);

    cafe.kitchenScreenEnabled = false;
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    cafe.notifyListeners();
    await tester.pumpAndSettle();

    expect(find.text('شاشة المطبخ متوقفة حالياً'), findsOneWidget);
    expect(find.text('تفعيل شاشة المطبخ الآن'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
