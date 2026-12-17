import 'package:flutter_test/flutter_test.dart';
import 'package:cafe_app/models.dart';
import 'package:cafe_app/state/auth_state.dart';
import 'package:cafe_app/state/cafe_state.dart';

void main() {
  group('Ziyad Option 3 Models & Math', () {
    test('Product price tiers & low stock check', () {
      final p = Product.fromJson({
        'id': 10,
        'name': 'إسبريسو',
        'price': 50,
        'cost_price': 20,
        'wholesale_price': 40,
        'wholesale_of_wholesale_price': 32,
        'barcode': '6221234567890',
        'min_alert': 10,
        'stock': 8,
        'category': 'hot_drinks',
      });

      expect(p.priceForTier('RETAIL'), 50);
      expect(p.priceForTier('WHOLESALE'), 40);
      expect(p.priceForTier('WHOLESALE_OF_WHOLESALE'), 32);
      expect(p.isLowStock, isTrue);
      expect(p.barcode, '6221234567890');
    });

    test('OrderItem custom price and item discount math', () {
      final item = OrderItem(
        id: 1,
        name: 'لاتيه',
        price: 60,
        costPrice: 25,
        category: 'hot_drinks',
        qty: 3,
        useCustomPrice: true,
        customPrice: 55,
        itemDiscount: 5,
      );

      expect(item.effectiveUnitPrice, 50);
      expect(item.totalRevenue, 150);
      expect(item.totalProfit, 75);
    });

    test('Order credit remaining & return math', () {
      final order = Order.fromJson({
        'orderId': 'ORD-100',
        'table': 'طاولة 2',
        'paymentType': 'آجل',
        'total': 500,
        'returnedAmount': 100,
        'paidAmount': 150,
        'isPaid': false,
        'customerName': 'أحمد',
        'items': [],
      });

      expect(order.isCredit, isTrue);
      expect(order.netDue, 400);
      expect(order.remainingAmount, 250);
    });

    test('UserPermissions parses and checks Option 3 keys', () {
      final cashier = UserPermissions.fromJson({
        'canViewReports': false,
        'canManageWarehouses': true,
        'canViewTradersAndSuppliers': true,
        'canGiveDiscount': false,
      }, role: 'cashier');

      expect(cashier.allows('canManageWarehouses'), isTrue);
      expect(cashier.allows('canViewTradersAndSuppliers'), isTrue);
      expect(cashier.allows('canGiveDiscount'), isFalse);
      expect(cashier.allows('canViewReports'), isFalse);

      final admin = UserPermissions.fromJson({}, role: 'admin');
      expect(admin.allows('canViewTradersAndSuppliers'), isTrue);
      expect(admin.allows('canViewPurchases'), isTrue);
    });

    test('PosTabSession calculates percent & fixed discount totals accurately', () {
      final tab = PosTabSession(
        id: 1,
        taxEnabled: true,
        taxRate: 0.10,
        discountValue: 10,
        discountIsPercent: true,
        cart: [
          OrderItem(id: 1, name: 'شاي', price: 100, costPrice: 30, category: 'hot_drinks', qty: 2),
        ],
      );

      expect(tab.subtotal, 200);
      expect(tab.discountAmount, 20);
      expect(tab.afterDiscount, 180);
      expect(tab.tax, 18);
      expect(tab.total, 198);
    });
  });

  group('CafeState Multi-Tab POS & AuthState Permissions', () {
    test('Multi-tab add, switch, price tier update, barcode & close', () {
      final cafe = CafeState();
      cafe.products = [
        Product(
          id: 5,
          name: 'موكا',
          price: 80,
          costPrice: 30,
          wholesalePrice: 65,
          wholesaleOfWholesalePrice: 55,
          barcode: '6220001112223',
          category: 'hot_drinks',
          stock: 20,
        ),
      ];

      expect(cafe.addToCartByBarcode('6220001112223'), isNull);
      expect(cafe.cart.length, 1);
      expect(cafe.cart.first.price, 80);

      cafe.setPriceType('WHOLESALE');
      expect(cafe.cart.first.price, 65);

      cafe.addPosTab();
      expect(cafe.posTabs.length, 2);
      expect(cafe.activeTabIndex, 1);
      expect(cafe.cart, isEmpty);

      cafe.switchPosTab(0);
      expect(cafe.cart.length, 1);
      cafe.closePosTab(0);
      expect(cafe.posTabs.length, 1);
      expect(cafe.cart, isEmpty);
    });

    test('AuthState hasPermission allows admin and obeys cashier flags', () {
      final auth = AuthState()
        ..username = 'cashier1'
        ..role = 'cashier'
        ..permissions = UserPermissions.fromJson({'canViewPurchases': true}, role: 'cashier');

      expect(auth.hasPermission('canViewPurchases'), isTrue);
      expect(auth.hasPermission('canManageBudget'), isFalse);

      auth.role = 'admin';
      expect(auth.hasPermission('canManageBudget'), isTrue);
    });
  });
}
