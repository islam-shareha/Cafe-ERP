import 'package:flutter/foundation.dart';
import '../models.dart';
import '../services/api.dart';

class CafeState extends ChangeNotifier {
  static const deliveryTable = 'توصيل خارجي';
  final Api _api = Api.instance;

  List<Product> products = [];
  bool productsError = false;
  int _nextTabId = 2;
  final List<PosTabSession> posTabs = [PosTabSession(id: 1)];
  int activeTabIndex = 0;

  PosTabSession get activeTab => posTabs[activeTabIndex.clamp(0, posTabs.length - 1)];
  List<OrderItem> get cart => activeTab.cart;

  Shift? shift;
  String category = 'all';
  String query = '';
  String warehouseQuery = '';
  List<Order> orders = [];
  List<Order> deferredOrders = [];
  List<OrderDraft> drafts = [];
  List<OrderReturn> orderReturns = [];
  bool ordersLoading = false;
  List<KitchenOrder> kitchen = [];
  List<StaffMember> staffMembers = [];
  String baristaName = '';
  bool kitchenScreenEnabled = true;
  bool kitchenPrinterEnabled = false;
  String kitchenPrintMode = 'browser';
  String kitchenPrinterType = 'network';
  String kitchenPrinterTarget = '';
  String kitchenPrinterKey = '';
  bool kitchenBridgeConnected = false;
  final Map<String, String> tables = {for (var i = 1; i <= 50; i++) 'طاولة $i': 'available'};
  Map<String, dynamic> reports = {};
  Map<String, dynamic> comprehensiveReport = {};
  Map<String, dynamic> enhancedProfitLoss = {};
  Map<String, dynamic> productReport = {};
  SalesDecisionsBundle? salesDecisions;
  DashboardTodayStats? dashboardStats;

  // الخزينة والموردين والتجار والمخازن والمرتجعات
  BudgetReport? budgetReport;
  List<BudgetEntry> budgetEntries = [];
  List<CashFlowItem> cashFlowItems = [];
  List<Supplier> suppliers = [];
  List<PurchaseInvoice> purchases = [];
  List<SupplierReturn> supplierReturns = [];
  List<Warehouse> warehouses = [];
  List<WarehouseStockItem> warehouseStock = [];
  List<WarehouseStockItem> unsellableStock = [];
  List<Trader> traders = [];
  List<TraderTransaction> traderTransactions = [];
  List<ReturnedItem> unprocessedReturns = [];
  List<ReturnedItem> resaleReturns = [];

  // مخزون المواد الخام والمكونات
  List<RawMaterial> materials = [];
  String materialQuery = '';
  bool materialsLoading = false;
  List<CategoryMaterialRule> materialRules = [];
  bool materialRulesLoading = false;

  List<String> get tableOptions => [...tables.entries.where((e) => e.value != 'busy').map((e) => e.key), deliveryTable];

  // ---------------- تحميل أولي ----------------
  Future<void> bootstrap() async {
    await Future.wait([
      loadShift(),
      loadTableStatus(),
      loadProducts(),
      loadMaterials(),
      loadMaterialRules(),
      loadKitchenOrders(),
      loadWarehouses(),
      loadTaxSettings(),
      loadKitchenSettings(),
      loadStaffMembers(),
    ]);
  }

  void reset() {
    products = [];
    materials = [];
    materialRules = [];
    posTabs
      ..clear()
      ..add(PosTabSession(id: 1));
    _nextTabId = 2;
    activeTabIndex = 0;
    shift = null;
    category = 'all';
    query = '';
    warehouseQuery = '';
    materialQuery = '';
    orders = [];
    deferredOrders = [];
    drafts = [];
    orderReturns = [];
    kitchen = [];
    kitchenScreenEnabled = true;
    kitchenPrinterEnabled = false;
    kitchenPrintMode = 'browser';
    kitchenPrinterType = 'network';
    kitchenPrinterTarget = '';
    kitchenPrinterKey = '';
    kitchenBridgeConnected = false;
    reports = {};
    comprehensiveReport = {};
    enhancedProfitLoss = {};
    productReport = {};
    salesDecisions = null;
    dashboardStats = null;
    budgetReport = null;
    budgetEntries = [];
    cashFlowItems = [];
    suppliers = [];
    purchases = [];
    supplierReturns = [];
    warehouses = [];
    warehouseStock = [];
    unsellableStock = [];
    traders = [];
    traderTransactions = [];
    unprocessedReturns = [];
    resaleReturns = [];
    tables.updateAll((k, v) => 'available');
    notifyListeners();
  }

  // ---------------- المنتجات ----------------
  Future<void> loadProducts() async {
    try {
      final res = await _api.get('/api/products');
      if (res is List) {
        products = res.map((e) => Product.fromJson(e as Map<String, dynamic>)).toList();
        productsError = false;
      } else {
        products = [];
        productsError = true;
      }
    } catch (_) {
      productsError = true;
    }
    notifyListeners();
  }

  List<Product> get filtered =>
      products.where((p) => (category == 'all' || p.category == category) && p.matches(query)).toList();
  List<Product> get warehouseFiltered => products.where((p) => p.matches(warehouseQuery)).toList();

  void setCategory(String c) {
    category = c;
    notifyListeners();
  }

  void setSearch(String v) {
    query = normalizeText(v);
    notifyListeners();
  }

  void setWarehouseSearch(String v) {
    warehouseQuery = normalizeText(v);
    notifyListeners();
  }

  Future<void> updateStock(int id, int stock) async {
    await _api.post('/api/products/update', {'id': id, 'stock': stock});
    await loadProducts();
  }

  Future<void> updatePrice(int id, double price, {double? costPrice}) async {
    await _api.post('/api/products/price', {
      'id': id,
      'price': price,
      if (costPrice != null) 'cost_price': costPrice,
    });
    await loadProducts();
  }

  Future<void> updateName(int id, String name) async {
    await _api.post('/api/products/name', {'id': id, 'name': name});
    await loadProducts();
  }

  Future<void> updateProduct(
    int id, {
    String? name,
    double? price,
    double? costPrice,
    double? wholesalePrice,
    double? wholesaleOfWholesalePrice,
    String? barcode,
    String? manufacturer,
    String? manufacturerCode,
    String? categoryCode,
    int? minAlert,
    int? mainWarehouseId,
    String? category,
    int? stock,
    String? imageUrl,
  }) async {
    await _api.put('/api/products/$id', {
      if (name != null) 'name': name,
      if (price != null) 'price': price,
      if (costPrice != null) 'cost_price': costPrice,
      if (wholesalePrice != null) 'wholesale_price': wholesalePrice,
      if (wholesaleOfWholesalePrice != null) 'wholesale_of_wholesale_price': wholesaleOfWholesalePrice,
      if (barcode != null) 'barcode': barcode,
      if (manufacturer != null) 'manufacturer': manufacturer,
      if (manufacturerCode != null) 'manufacturer_code': manufacturerCode,
      if (categoryCode != null) 'category_code': categoryCode,
      if (minAlert != null) 'min_alert': minAlert,
      if (mainWarehouseId != null) 'main_warehouse_id': mainWarehouseId,
      if (category != null) 'category': category,
      if (stock != null) 'stock': stock,
      if (imageUrl != null) 'image_url': imageUrl,
    });
    await loadProducts();
  }

  Future<void> addProduct(
    String name,
    String price,
    String category,
    String stock, {
    String costPrice = '0',
    String imageUrl = '',
    double? wholesalePrice,
    double? wholesaleOfWholesalePrice,
    String? barcode,
    String? manufacturer,
    String? manufacturerCode,
    String? categoryCode,
    int? minAlert,
    int? mainWarehouseId,
  }) async {
    await _api.post('/api/products/add', {
      'name': name,
      'price': price,
      'cost_price': costPrice,
      'category': category,
      'stock': stock,
      if (imageUrl.isNotEmpty) 'image_url': imageUrl,
      if (wholesalePrice != null) 'wholesale_price': wholesalePrice,
      if (wholesaleOfWholesalePrice != null) 'wholesale_of_wholesale_price': wholesaleOfWholesalePrice,
      if (barcode != null && barcode.isNotEmpty) 'barcode': barcode,
      if (manufacturer != null && manufacturer.isNotEmpty) 'manufacturer': manufacturer,
      if (manufacturerCode != null && manufacturerCode.isNotEmpty) 'manufacturer_code': manufacturerCode,
      if (categoryCode != null && categoryCode.isNotEmpty) 'category_code': categoryCode,
      if (minAlert != null) 'min_alert': minAlert,
      if (mainWarehouseId != null) 'main_warehouse_id': mainWarehouseId,
    });
    await loadProducts();
  }

  Future<Map<String, dynamic>> bulkUpdatePrices({
    required double percentage,
    String? category,
    String? manufacturer,
    bool allProducts = false,
  }) async {
    final res = await _api.post('/api/products/bulk-price', {
      'percentage': percentage,
      if (category != null && category.isNotEmpty) 'category': category,
      if (manufacturer != null && manufacturer.isNotEmpty) 'manufacturer': manufacturer,
      'allProducts': allProducts,
    });
    await loadProducts();
    return res is Map ? Map<String, dynamic>.from(res) : {};
  }

  Future<void> deleteProduct(int id) async {
    await _api.delete('/api/products/$id');
    await loadProducts();
  }

  // ---------------- مخزون المواد الخام والمكونات ----------------
  Future<void> loadMaterials() async {
    materialsLoading = true;
    notifyListeners();
    try {
      final res = await _api.get('/api/materials');
      if (res is List) {
        materials = res.map((e) => RawMaterial.fromJson(e as Map<String, dynamic>)).toList();
      } else {
        materials = [];
      }
    } catch (_) {
      materials = [];
    } finally {
      materialsLoading = false;
      notifyListeners();
    }
  }

  List<RawMaterial> get materialsFiltered =>
      materials.where((m) => m.matches(materialQuery)).toList();

  void setMaterialSearch(String v) {
    materialQuery = normalizeText(v);
    notifyListeners();
  }

  Future<void> addMaterial(String name, double quantity, String unit, double minAlert, {String category = 'ingredients', double pricePerKg = 0.0}) async {
    await _api.post('/api/materials', {
      'name': name,
      'quantity': quantity,
      'unit': unit,
      'min_alert': minAlert,
      'category': category,
      'price_per_kg': pricePerKg,
    });
    await loadMaterials();
  }

  Future<void> updateMaterial(int id, {String? name, double? quantity, String? unit, double? minAlert, double? pricePerKg}) async {
    await _api.put('/api/materials/$id', {
      if (name != null) 'name': name,
      if (quantity != null) 'quantity': quantity,
      if (unit != null) 'unit': unit,
      if (minAlert != null) 'min_alert': minAlert,
      if (pricePerKg != null) 'price_per_kg': pricePerKg,
    });
    await loadMaterials();
  }

  Future<void> adjustMaterial(int id, double delta) async {
    await _api.put('/api/materials/$id/adjust', {'delta': delta});
    await loadMaterials();
  }

  Future<void> deleteMaterial(int id) async {
    await _api.delete('/api/materials/$id');
    await Future.wait([loadMaterials(), loadMaterialRules()]);
  }

  // ---------------- قواعد الخصم التلقائي حسب القسم ----------------
  Future<void> loadMaterialRules() async {
    materialRulesLoading = true;
    notifyListeners();
    try {
      final res = await _api.get('/api/material-rules');
      if (res is List) {
        materialRules = res.map((e) => CategoryMaterialRule.fromJson(e as Map<String, dynamic>)).toList();
      } else {
        materialRules = [];
      }
    } catch (_) {
      materialRules = [];
    } finally {
      materialRulesLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveMaterialRule(String category, int materialId, double quantityPerUnit) async {
    await _api.post('/api/material-rules', {
      'category': category,
      'material_id': materialId,
      'quantity_per_unit': quantityPerUnit,
    });
    await loadMaterialRules();
  }

  Future<void> deleteMaterialRule(int id) async {
    await _api.delete('/api/material-rules/$id');
    await loadMaterialRules();
  }

  // ---------------- تبويبات البيع والسلة ----------------
  void addPosTab() {
    posTabs.add(PosTabSession(id: _nextTabId++));
    activeTabIndex = posTabs.length - 1;
    notifyListeners();
  }

  void switchPosTab(int index) {
    if (index < 0 || index >= posTabs.length) return;
    activeTabIndex = index;
    notifyListeners();
  }

  void closePosTab(int index) {
    if (index < 0 || index >= posTabs.length) return;
    if (posTabs.length <= 1) {
      final t = posTabs.first;
      t.draftId = null;
      t.cart.clear();
      t.discountValue = 0.0;
      t.notes = '';
      t.customerName = '';
      t.customerPhone = '';
      t.creditDueDate = null;
      t.initialPayment = 0.0;
    } else {
      posTabs.removeAt(index);
      if (activeTabIndex >= posTabs.length) {
        activeTabIndex = posTabs.length - 1;
      }
    }
    notifyListeners();
  }

  String get priceType => activeTab.priceType;

  void setPriceType(String tier) {
    activeTab.priceType = tier;
    for (final item in activeTab.cart) {
      final p = products.where((e) => e.id == item.id).firstOrNull;
      if (p != null) {
        item.priceType = tier;
        item.price = p.priceForTier(tier);
      }
    }
    notifyListeners();
  }

  void updateActiveTabMeta({
    String? table,
    String? paymentType,
    String? notes,
    String? customerName,
    String? customerPhone,
    DateTime? creditDueDate,
    double? initialPayment,
  }) {
    final t = activeTab;
    if (table != null) t.table = table;
    if (paymentType != null) t.paymentType = paymentType;
    if (notes != null) t.notes = notes;
    if (customerName != null) t.customerName = customerName;
    if (customerPhone != null) t.customerPhone = customerPhone;
    if (creditDueDate != null) t.creditDueDate = creditDueDate;
    if (initialPayment != null) t.initialPayment = initialPayment;
    notifyListeners();
  }

  String? addToCart(Product p) {
    if (p.stock <= 0) return 'عذراً، هذا المنتج نفذ من المخزن!';
    final i = cart.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      if (cart[i].qty >= p.stock) return 'لا توجد كمية كافية بالمخزن!';
      cart[i].qty++;
    } else {
      cart.add(OrderItem.fromProduct(p, priceType: activeTab.priceType));
    }
    notifyListeners();
    return null;
  }

  String? addToCartByBarcode(String code) {
    final q = code.trim();
    if (q.isEmpty) return 'أدخل الباركود أولاً';
    final match = products.where((p) => p.barcode == q || p.id.toString() == q).firstOrNull;
    if (match == null) return 'لم يتم العثور على صنف بالباركود ($q)';
    return addToCart(match);
  }

  String? changeQty(OrderItem item, int delta) {
    if (delta > 0) {
      final p = products.where((e) => e.id == item.id).firstOrNull;
      if (p != null && item.qty >= p.stock) return 'الكمية تتجاوز المخزون!';
    }
    item.qty += delta;
    if (item.qty <= 0) cart.remove(item);
    notifyListeners();
    return null;
  }

  void updateCartItemCustom(
    OrderItem item, {
    bool? useCustomPrice,
    double? customPrice,
    double? itemDiscount,
    String? note,
  }) {
    if (useCustomPrice != null) item.useCustomPrice = useCustomPrice;
    if (customPrice != null) item.customPrice = customPrice;
    if (itemDiscount != null) item.itemDiscount = itemDiscount < 0 ? 0.0 : itemDiscount;
    if (note != null) item.note = note;
    notifyListeners();
  }

  double get discountValue => activeTab.discountValue;
  set discountValue(double v) => activeTab.discountValue = v;
  bool get discountIsPercent => activeTab.discountIsPercent;
  set discountIsPercent(bool v) => activeTab.discountIsPercent = v;
  bool get taxEnabled => activeTab.taxEnabled;
  set taxEnabled(bool v) => activeTab.taxEnabled = v;
  double get taxRate => activeTab.taxRate;
  set taxRate(double v) => activeTab.taxRate = v;

  double get subtotal => activeTab.subtotal;
  double get discountAmount => activeTab.discountAmount;
  double get afterDiscount => activeTab.afterDiscount;
  double get tax => activeTab.tax;
  double get total => activeTab.total;

  void setDiscount(double value, {bool? isPercent}) {
    activeTab.discountValue = value < 0 ? 0.0 : value;
    if (isPercent != null) activeTab.discountIsPercent = isPercent;
    notifyListeners();
  }

  Future<void> loadTaxSettings() async {
    try {
      final res = await _api.get('/api/tenant/tax-settings');
      if (res is Map) {
        final enabled = res['taxEnabled'] != false;
        final rate = ((res['taxRate'] as num?)?.toDouble() ?? 0.10).clamp(0.0, 1.0);
        for (final t in posTabs) {
          t.taxEnabled = enabled;
          t.taxRate = rate;
        }
        notifyListeners();
      }
    } catch (_) {}
  }

  void setTax({bool? enabled, double? rate}) {
    if (enabled != null) activeTab.taxEnabled = enabled;
    if (rate != null) activeTab.taxRate = rate.clamp(0.0, 1.0);
    notifyListeners();
    _api.put('/api/tenant/tax-settings', {
      if (enabled != null) 'taxEnabled': enabled,
      if (rate != null) 'taxRate': activeTab.taxRate,
    }).catchError((_) => null);
  }

  double _r2(double v) => double.parse(v.toStringAsFixed(2));

  // ---------------- الشيفت ----------------
  Future<void> loadTableStatus() async {
    try {
      final tenantQuery = _api.activeTenantId == null ? '' : '?tenant_id=${_api.activeTenantId}';
      final res = await _api.get('/api/public/tables/status$tenantQuery');
      if (res is Map && res['success'] == true && res['busyTables'] is List) {
        tables.updateAll((_, __) => 'available');
        for (final rawTable in res['busyTables'] as List) {
          final tableName = rawTable.toString().trim();
          if (tables.containsKey(tableName)) tables[tableName] = 'busy';
        }
        notifyListeners();
      }
    } catch (_) {
      // Keep the last known table status if the service is temporarily unavailable.
    }
  }

  Future<void> loadShift() async {
    try {
      final res = await _api.get('/api/shift/current');
      if (res is Map && res['shift'] != null) {
        shift = Shift.fromJson(res['shift'] as Map<String, dynamic>);
      } else {
        shift = null;
      }
    } catch (_) {
      shift = null;
    }
    notifyListeners();
  }

  Future<void> startShift(String type) async {
    await _api.post('/api/shift/start', {'shiftType': type});
    await loadShift();
  }

  // ---------------- إتمام الطلب ----------------
  Future<Order> checkout({
    required String table,
    required String paymentType,
    String? customerName,
    String? customerPhone,
    String? dueDate,
    double? initialPayment,
  }) async {
    final t = activeTab;
    final body = <String, dynamic>{
      'table': table,
      'paymentType': paymentType,
      'priceType': t.priceType,
      'items': t.cart.map((e) => e.toJson()).toList(),
      'subtotal': _r2(t.subtotal),
      'discountAmount': _r2(t.discountAmount),
      'discountValue': _r2(t.discountValue),
      'discountIsPercent': t.discountIsPercent,
      'discountType': t.discountIsPercent ? 'percent' : 'fixed',
      'taxEnabled': t.taxEnabled,
      'taxRate': t.taxRate,
      'tax': _r2(t.tax),
      'total': _r2(t.total),
      if ((customerName ?? t.customerName).trim().isNotEmpty) 'customerName': (customerName ?? t.customerName).trim(),
      if ((customerPhone ?? t.customerPhone).trim().isNotEmpty) 'customerPhone': (customerPhone ?? t.customerPhone).trim(),
      if (dueDate != null && dueDate.isNotEmpty)
        'dueDate': dueDate
      else if (t.creditDueDate != null)
        'dueDate': t.creditDueDate!.toIso8601String().split('T').first,
      if (initialPayment != null || t.initialPayment > 0) 'initialPayment': initialPayment ?? t.initialPayment,
    };

    final d = t.draftId != null
        ? await _api.post('/api/drafts/${t.draftId}/checkout', body)
        : await _api.post('/api/checkout', body);
    final order = Order.fromJson(d['order'] as Map<String, dynamic>);

    // Use the existing status map immediately after a successful checkout.
    final returnedTable = order.table.trim();
    final occupiedTable = tables.keys.where((key) =>
        key == table ||
        key == returnedTable ||
        returnedTable.startsWith('$key ') ||
        table.startsWith('$key ')).firstOrNull;
    if (occupiedTable != null) {
      tables[occupiedTable] = 'busy';
      notifyListeners();
    }
    closePosTab(activeTabIndex);
    await Future.wait([loadProducts(), loadMaterials(), loadShift(), loadKitchenOrders(), loadDrafts(), loadTableStatus()]);
    return order;
  }

  // ---------------- المسودات المعلّقة ----------------
  Future<void> loadDrafts() async {
    try {
      final res = await _api.get('/api/drafts');
      if (res is List) {
        drafts = res.map((e) => OrderDraft.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<OrderDraft> saveCurrentAsDraft({required String title, required String table, required String paymentType}) async {
    final t = activeTab;
    final payload = {
      'title': title,
      'table': table,
      'paymentType': paymentType,
      'discountValue': t.discountValue,
      'discountIsPercent': t.discountIsPercent,
      'items': t.cart.map((e) => e.toJson()).toList(),
      'notes': t.notes,
    };
    final res = t.draftId != null
        ? await _api.put('/api/drafts/${t.draftId}', payload)
        : await _api.post('/api/drafts', payload);
    final saved = OrderDraft.fromJson(Map<String, dynamic>.from((res['draft'] ?? res) as Map));
    closePosTab(activeTabIndex);
    await loadDrafts();
    return saved;
  }

  void loadDraftIntoTab(OrderDraft d) {
    final session = PosTabSession(
      id: _nextTabId++,
      draftId: d.id,
      table: d.table,
      paymentType: d.paymentType,
      cart: d.items.map((e) => OrderItem.fromJson(e.toJson())).toList(),
      discountValue: d.discountValue,
      discountIsPercent: d.discountIsPercent,
      notes: d.notes,
    );
    if (activeTab.cart.isEmpty && activeTab.draftId == null) {
      posTabs[activeTabIndex] = session;
    } else {
      posTabs.add(session);
      activeTabIndex = posTabs.length - 1;
    }
    notifyListeners();
  }

  Future<void> deleteDraft(int id) async {
    await _api.delete('/api/drafts/$id');
    await loadDrafts();
  }

  // ---------------- سجل الفواتير والآجل والمرتجعات ----------------
  Future<void> loadOrders({String? startDate, String? endDate}) async {
    ordersLoading = true;
    notifyListeners();
    try {
      final params = <String, String>{};
      if (startDate != null && startDate.isNotEmpty) params['startDate'] = startDate;
      if (endDate != null && endDate.isNotEmpty) params['endDate'] = endDate;
      final q = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
      final res = await _api.get('/api/orders$q');
      if (res is List) {
        orders = res.map((e) => Order.fromJson(e as Map<String, dynamic>)).toList();
      } else {
        orders = [];
      }
    } catch (_) {
      orders = [];
    } finally {
      ordersLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadDeferredOrders() async {
    try {
      final res = await _api.get('/api/orders/deferred');
      if (res is List) {
        deferredOrders = res.map((e) => Order.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      } else {
        deferredOrders = [];
      }
    } catch (_) {
      deferredOrders = [];
    }
    notifyListeners();
  }

  Future<Map<String, dynamic>> getOrderDetails(String orderId) async {
    final res = await _api.get('/api/orders/$orderId/details');
    return res is Map ? Map<String, dynamic>.from(res) : {};
  }

  Future<void> addOrderPayment(String orderId, {required double amountPaid, String notes = ''}) async {
    await _api.post('/api/orders/$orderId/payments', {'amountPaid': amountPaid, 'notes': notes});
    await Future.wait([loadDeferredOrders(), loadOrders()]);
  }

  Future<void> loadReturns() async {
    try {
      final res = await _api.get('/api/returns');
      if (res is List) {
        orderReturns = res.map((e) => OrderReturn.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> createReturn({
    required String orderId,
    required List<Map<String, dynamic>> items,
    required bool restoreStock,
    required String reason,
    String notes = '',
  }) async {
    await _api.post('/api/returns', {
      'orderId': orderId,
      'items': items,
      'restoreStock': restoreStock,
      'reason': reason,
      'notes': notes,
    });
    await Future.wait([loadOrders(), loadDeferredOrders(), loadReturns(), loadProducts(), loadReturnedItems()]);
  }

  Future<void> deleteReturn(int id) async {
    await _api.delete('/api/returns/$id');
    await Future.wait([loadReturns(), loadOrders(), loadProducts()]);
  }

  Future<void> loadReturnedItems() async {
    try {
      final results = await Future.wait([
        _api.get('/api/returned-items/unprocessed'),
        _api.get('/api/returned-items/resale'),
      ]);
      unprocessedReturns = results[0] is List
          ? (results[0] as List).map((e) => ReturnedItem.fromJson(Map<String, dynamic>.from(e as Map))).toList()
          : [];
      resaleReturns = results[1] is List
          ? (results[1] as List).map((e) => ReturnedItem.fromJson(Map<String, dynamic>.from(e as Map))).toList()
          : [];
    } catch (_) {}
    notifyListeners();
  }

  Future<void> resellReturnedItem(int id, int quantity) async {
    await _api.post('/api/returned-items/$id/resell', {'quantity': quantity});
    await Future.wait([loadReturnedItems(), loadProducts(), loadWarehouseStock()]);
  }

  Future<void> returnItemToSupplier(int id, {required int supplierId, required int quantity, String reason = ''}) async {
    await _api.post('/api/returned-items/$id/return-to-supplier', {
      'supplierId': supplierId,
      'quantity': quantity,
      'reason': reason,
    });
    await Future.wait([loadReturnedItems(), loadWarehouses()]);
  }

  Future<void> deleteOrder(String orderId) async {
    await _api.delete('/api/orders/$orderId');
    await Future.wait([loadOrders(), loadProducts(), loadMaterials(), loadKitchenOrders(), loadTableStatus()]);
  }

  Future<Order> updateOrder(
    String orderId, {
    required String table,
    required String paymentType,
    required List<OrderItem> items,
  }) async {
    final res = await _api.put('/api/orders/$orderId', {
      'table': table,
      'paymentType': paymentType,
      'items': items.map((e) => e.toJson()).toList(),
    });
    final updated = Order.fromJson(Map<String, dynamic>.from((res['order'] ?? res) as Map));
    await Future.wait([loadOrders(), loadProducts(), loadMaterials(), loadKitchenOrders()]);
    return updated;
  }

  // ---------------- الطاولات ----------------
  Future<void> freeTable(String t) async {
    await _api.post('/api/tables/free', {'table': t});
    tables[t] = 'available';
    notifyListeners();
    await loadTableStatus();
  }

  // ---------------- المطبخ (مرتبط مباشرة بقاعدة البيانات لطلبات الكاشير والمنيو) ----------------
  Future<void> loadStaffMembers() async {
    try {
      final res = await _api.get('/api/staff');
      if (res is List) {
        staffMembers = res.map((e) => StaffMember.fromJson(e as Map<String, dynamic>)).toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  void _applyKitchenSettingsMap(Map res) {
    kitchenScreenEnabled = res['kitchenScreenEnabled'] != false;
    kitchenPrinterEnabled = res['kitchenPrinterEnabled'] == true;
    kitchenPrintMode = (res['kitchenPrintMode'] ?? 'browser').toString();
    kitchenPrinterType = (res['kitchenPrinterType'] ?? 'network').toString();
    kitchenPrinterTarget = (res['kitchenPrinterTarget'] ?? '').toString();
    kitchenPrinterKey = (res['kitchenPrinterKey'] ?? '').toString();
    kitchenBridgeConnected = res['bridgeConnected'] == true;
  }

  Future<void> loadKitchenSettings() async {
    try {
      final res = await _api.get('/api/tenant/kitchen-settings');
      if (res is Map) {
        _applyKitchenSettingsMap(res);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setKitchenSettings({
    bool? screenEnabled,
    bool? printerEnabled,
    String? printMode,
    String? printerType,
    String? printerTarget,
  }) async {
    final prevScreen = kitchenScreenEnabled;
    final prevPrinter = kitchenPrinterEnabled;
    final prevMode = kitchenPrintMode;
    final prevType = kitchenPrinterType;
    final prevTarget = kitchenPrinterTarget;
    if (screenEnabled != null) kitchenScreenEnabled = screenEnabled;
    if (printerEnabled != null) kitchenPrinterEnabled = printerEnabled;
    if (printMode != null) kitchenPrintMode = printMode;
    if (printerType != null) kitchenPrinterType = printerType;
    if (printerTarget != null) kitchenPrinterTarget = printerTarget;
    notifyListeners();
    try {
      final res = await _api.put('/api/tenant/kitchen-settings', {
        if (screenEnabled != null) 'kitchenScreenEnabled': screenEnabled,
        if (printerEnabled != null) 'kitchenPrinterEnabled': printerEnabled,
        if (printMode != null) 'kitchenPrintMode': printMode,
        if (printerType != null) 'kitchenPrinterType': printerType,
        if (printerTarget != null) 'kitchenPrinterTarget': printerTarget,
      });
      if (res is Map) {
        _applyKitchenSettingsMap(res);
        notifyListeners();
      }
      if (kitchenScreenEnabled) {
        await loadKitchenOrders();
      }
    } catch (e) {
      kitchenScreenEnabled = prevScreen;
      kitchenPrinterEnabled = prevPrinter;
      kitchenPrintMode = prevMode;
      kitchenPrinterType = prevType;
      kitchenPrinterTarget = prevTarget;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> rotateKitchenPrinterKey() async {
    final res = await _api.post('/api/tenant/kitchen-printer/rotate-key', {});
    if (res is Map && res['kitchenPrinterKey'] != null) {
      kitchenPrinterKey = res['kitchenPrinterKey'].toString();
      kitchenBridgeConnected = false;
      notifyListeners();
    }
  }

  Future<String> sendKitchenTestPrint() async {
    final res = await _api.post('/api/tenant/kitchen-printer/test', {});
    if (res is Map) {
      kitchenBridgeConnected = res['bridgeConnected'] == true;
      notifyListeners();
      return (res['message'] ?? 'تم إرسال تذكرة الاختبار بنجاح').toString();
    }
    return 'تم إرسال تذكرة الاختبار بنجاح';
  }

  Future<String> enqueueDirectKitchenPrint(String orderId) async {
    final res = await _api.post('/api/kitchen/orders/$orderId/print', {});
    if (res is Map) {
      kitchenBridgeConnected = res['bridgeConnected'] == true;
      notifyListeners();
      return (res['message'] ?? 'تم إرسال التذكرة لطابعة المطبخ مباشرة').toString();
    }
    return 'تم إرسال التذكرة لطابعة المطبخ مباشرة';
  }

  Future<Uint8List> downloadKitchenPrintAgentBat() =>
      _api.getBytes('/api/tenant/kitchen-printer/download-agent');

  Future<void> loadKitchenOrders() async {
    try {
      final res = await _api.get('/api/kitchen/orders');
      if (res is List) {
        kitchen = res.map((e) => KitchenOrder.fromJson(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {
      // نبقي القائمة الحالية في حال انقطاع مؤقت
    }
    notifyListeners();
  }

  void setBaristaName(String name) {
    baristaName = name.trim();
    notifyListeners();
  }

  Future<void> assignBaristaToOrder(KitchenOrder o, String name) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    baristaName = cleanName;
    await _api.post('/api/kitchen/orders/${o.id}/barista', {'baristaName': cleanName});
    await loadKitchenOrders();
  }

  Future<void> acceptKitchenOrder(KitchenOrder o, String name) async {
    final cleanName = name.trim();
    if (cleanName.isNotEmpty) baristaName = cleanName;
    await _api.post('/api/kitchen/orders/${o.id}/accept', {'baristaName': cleanName});
    await loadKitchenOrders();
  }

  Future<void> finishKitchenOrder(KitchenOrder o, {String? name}) async {
    final cleanName = (name ?? baristaName).trim();
    await _api.post('/api/kitchen/orders/${o.id}/ready', {
      if (cleanName.isNotEmpty) 'baristaName': cleanName,
    });
    kitchen.removeWhere((e) => e.id == o.id);
    notifyListeners();
    await loadKitchenOrders();
  }

  /// إزالة طلب من المطبخ = حذف الفاتورة من الداتابيز وإرجاع المخزون (أدمن فقط)
  Future<void> cancelKitchenOrder(KitchenOrder o) async {
    try {
      await _api.delete('/api/orders/${o.id}');
    } on ApiException {
      // نكمل الإزالة المحلية حتى لو لم يوجد الطلب
    }
    kitchen.removeWhere((e) => e.id == o.id);
    notifyListeners();
    await Future.wait([loadProducts(), loadMaterials(), loadKitchenOrders(), loadTableStatus()]);
  }

  // ---------------- التقارير ولوحة التحكم ----------------
  Future<void> loadDashboardStats() async {
    try {
      final res = await _api.get('/api/dashboard/today-stats');
      if (res is Map) {
        dashboardStats = DashboardTodayStats.fromJson(Map<String, dynamic>.from(res));
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> loadReports({String? startDate, String? endDate}) async {
    try {
      final params = <String, String>{};
      if (startDate != null && startDate.isNotEmpty) params['startDate'] = startDate;
      if (endDate != null && endDate.isNotEmpty) params['endDate'] = endDate;
      final q = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
      final results = await Future.wait([
        _api.get('/api/reports$q'),
        _api.get('/api/reviews/sales-decisions').catchError((_) => null),
        _api.get('/api/budget/report$q').catchError((_) => null),
      ]);
      final res = results[0];
      reports = res is Map ? Map<String, dynamic>.from(res) : {};
      final decRes = results[1];
      salesDecisions = decRes is Map ? SalesDecisionsBundle.fromJson(Map<String, dynamic>.from(decRes)) : null;
      final budRes = results[2];
      if (budRes is Map) budgetReport = BudgetReport.fromJson(Map<String, dynamic>.from(budRes));
    } catch (_) {
      reports = {};
      salesDecisions = null;
    }
    notifyListeners();
  }

  Future<void> loadComprehensiveReport({String? startDate, String? endDate, String? manufacturer, String? category}) async {
    final params = <String, String>{};
    if (startDate != null && startDate.isNotEmpty) params['startDate'] = startDate;
    if (endDate != null && endDate.isNotEmpty) params['endDate'] = endDate;
    if (manufacturer != null && manufacturer.isNotEmpty) params['manufacturer'] = manufacturer;
    if (category != null && category.isNotEmpty) params['category'] = category;
    final q = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    final res = await _api.get('/api/reports/comprehensive$q');
    comprehensiveReport = res is Map ? Map<String, dynamic>.from(res) : {};
    notifyListeners();
  }

  Future<void> loadEnhancedProfitLoss({String? startDate, String? endDate}) async {
    final params = <String, String>{};
    if (startDate != null && startDate.isNotEmpty) params['startDate'] = startDate;
    if (endDate != null && endDate.isNotEmpty) params['endDate'] = endDate;
    final q = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    final res = await _api.get('/api/reports/enhanced-profit-loss$q');
    enhancedProfitLoss = res is Map ? Map<String, dynamic>.from(res) : {};
    notifyListeners();
  }

  Future<void> loadProductReport(String search) async {
    final q = Uri(queryParameters: {'search': search}).query;
    final res = await _api.get('/api/reports/product?$q');
    productReport = res is Map ? Map<String, dynamic>.from(res) : {};
    notifyListeners();
  }

  Future<Uint8List> downloadExcel(String path) => _api.getBytes(path);

  Future<void> loadSalesDecisions() async {
    try {
      final res = await _api.get('/api/reviews/sales-decisions');
      if (res is Map) {
        salesDecisions = SalesDecisionsBundle.fromJson(Map<String, dynamic>.from(res));
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> resetReports() async {
    await _api.delete('/api/reports/reset');
    await loadReports();
  }

  // ---------------- الخزينة والتدفقات ----------------
  Future<void> loadBudget({String? startDate, String? endDate}) async {
    final params = <String, String>{};
    if (startDate != null && startDate.isNotEmpty) params['startDate'] = startDate;
    if (endDate != null && endDate.isNotEmpty) params['endDate'] = endDate;
    final q = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    final results = await Future.wait([
      _api.get('/api/budget/report$q'),
      _api.get('/api/budget/entries$q'),
      _api.get('/api/budget/cash-flow$q'),
    ]);
    if (results[0] is Map) budgetReport = BudgetReport.fromJson(Map<String, dynamic>.from(results[0] as Map));
    budgetEntries = results[1] is List
        ? (results[1] as List).map((e) => BudgetEntry.fromJson(Map<String, dynamic>.from(e as Map))).toList()
        : [];
    cashFlowItems = results[2] is List
        ? (results[2] as List).map((e) => CashFlowItem.fromJson(Map<String, dynamic>.from(e as Map))).toList()
        : [];
    notifyListeners();
  }

  Future<void> setInitialCapital(double amount) async {
    await _api.post('/api/budget/initial', {'amount': amount});
    await loadBudget();
  }

  Future<void> addBudgetEntry({required String type, required double amount, String category = 'عام', String description = ''}) async {
    await _api.post('/api/budget/entries', {
      'type': type,
      'amount': amount,
      'category': category,
      'description': description,
    });
    await loadBudget();
  }

  Future<void> deleteBudgetEntry(int id) async {
    await _api.delete('/api/budget/entries/$id');
    await loadBudget();
  }

  // ---------------- الموردين والمشتريات والمرتجعات ----------------
  Future<void> loadSuppliers() async {
    try {
      final res = await _api.get('/api/suppliers');
      suppliers = res is List ? res.map((e) => Supplier.fromJson(Map<String, dynamic>.from(e as Map))).toList() : [];
    } catch (_) {
      suppliers = [];
    }
    notifyListeners();
  }

  Future<void> saveSupplier({int? id, required String name, String phone = '', String address = '', String notes = ''}) async {
    final body = {'name': name, 'phone': phone, 'address': address, 'notes': notes};
    if (id != null) {
      await _api.put('/api/suppliers/$id', body);
    } else {
      await _api.post('/api/suppliers', body);
    }
    await loadSuppliers();
  }

  Future<void> deleteSupplier(int id) async {
    await _api.delete('/api/suppliers/$id');
    await loadSuppliers();
  }

  Future<void> loadPurchases({int? supplierId}) async {
    final q = supplierId != null ? '?supplierId=$supplierId' : '';
    final res = await _api.get('/api/purchases$q');
    purchases = res is List ? res.map((e) => PurchaseInvoice.fromJson(Map<String, dynamic>.from(e as Map))).toList() : [];
    notifyListeners();
  }

  Future<void> createPurchaseInvoice({
    required int supplierId,
    String invoiceNumber = '',
    required List<Map<String, dynamic>> items,
    required double amountPaid,
    String dueDate = '',
    String notes = '',
  }) async {
    await _api.post('/api/purchases', {
      'supplierId': supplierId,
      'invoiceNumber': invoiceNumber,
      'items': items,
      'amountPaid': amountPaid,
      'dueDate': dueDate,
      'notes': notes,
    });
    await Future.wait([loadPurchases(), loadSuppliers(), loadMaterials(), loadProducts(), loadWarehouseStock()]);
  }

  Future<void> addPurchasePayment(int invoiceId, double amount, {String notes = ''}) async {
    await _api.post('/api/purchases/$invoiceId/payments', {'amount': amount, 'notes': notes});
    await Future.wait([loadPurchases(), loadSuppliers()]);
  }

  Future<void> deletePurchaseInvoice(int id) async {
    await _api.delete('/api/purchases/$id');
    await Future.wait([loadPurchases(), loadSuppliers(), loadMaterials(), loadProducts()]);
  }

  Future<void> loadSupplierReturns(int supplierId) async {
    final res = await _api.get('/api/suppliers/$supplierId/returns');
    supplierReturns = res is List
        ? res.map((e) => SupplierReturn.fromJson(Map<String, dynamic>.from(e as Map))).toList()
        : [];
    notifyListeners();
  }

  Future<void> createSupplierReturn({
    required int supplierId,
    int? productCode,
    int? materialId,
    required double quantity,
    String reason = '',
    int? originalInvoiceId,
  }) async {
    await _api.post('/api/suppliers/$supplierId/returns', {
      if (productCode != null) 'productCode': productCode,
      if (materialId != null) 'materialId': materialId,
      'quantity': quantity,
      'reason': reason,
      if (originalInvoiceId != null) 'originalInvoiceId': originalInvoiceId,
    });
    await Future.wait([loadSupplierReturns(supplierId), loadSuppliers(), loadMaterials(), loadProducts()]);
  }

  Future<void> processSupplierReturn(
    int returnId, {
    required int supplierId,
    required String action,
    String? resolutionType,
    int? invoiceId,
    double? quantity,
  }) async {
    await _api.post('/api/suppliers/returns/$returnId/process', {
      'action': action,
      if (resolutionType != null) 'resolutionType': resolutionType,
      if (invoiceId != null) 'invoiceId': invoiceId,
      if (quantity != null) 'quantity': quantity,
    });
    await Future.wait([loadSupplierReturns(supplierId), loadSuppliers(), loadProducts(), loadWarehouseStock()]);
  }

  // ---------------- المخازن المتعددة ----------------
  Future<void> loadWarehouses() async {
    try {
      final res = await _api.get('/api/warehouses');
      warehouses = res is List ? res.map((e) => Warehouse.fromJson(Map<String, dynamic>.from(e as Map))).toList() : [];
    } catch (_) {
      warehouses = [];
    }
    notifyListeners();
  }

  Future<void> createWarehouse({required String name, String location = '', bool isDefault = false}) async {
    await _api.post('/api/warehouses', {'name': name, 'location': location, 'isDefault': isDefault});
    await loadWarehouses();
  }

  Future<void> updateWarehouse(int id, {required String name, String location = '', bool? isDefault}) async {
    await _api.put('/api/warehouses/$id', {
      'name': name,
      'location': location,
      if (isDefault != null) 'isDefault': isDefault,
    });
    await loadWarehouses();
  }

  Future<void> deleteWarehouse(int id) async {
    await _api.delete('/api/warehouses/$id');
    await Future.wait([loadWarehouses(), loadWarehouseStock()]);
  }

  Future<void> loadWarehouseStock({int? warehouseId}) async {
    final path = warehouseId != null ? '/api/warehouses/$warehouseId/stock' : '/api/warehouses/stock/all';
    final res = await _api.get(path);
    warehouseStock = res is List
        ? res.map((e) => WarehouseStockItem.fromJson(Map<String, dynamic>.from(e as Map))).toList()
        : [];
    notifyListeners();
  }

  Future<void> loadWarehouseUnsellable(int warehouseId) async {
    final res = await _api.get('/api/warehouses/$warehouseId/unsellable');
    unsellableStock = res is List
        ? res.map((e) => WarehouseStockItem.fromJson(Map<String, dynamic>.from(e as Map))).toList()
        : [];
    notifyListeners();
  }

  Future<void> addStockToWarehouse(int warehouseId, {required int productCode, required int quantity}) async {
    await _api.post('/api/warehouses/$warehouseId/add-stock', {'productCode': productCode, 'quantity': quantity});
    await Future.wait([loadWarehouses(), loadWarehouseStock(warehouseId: warehouseId), loadProducts()]);
  }

  Future<void> transferWarehouseStock({
    required int fromWarehouseId,
    required int toWarehouseId,
    required int productCode,
    required int quantity,
  }) async {
    await _api.post('/api/warehouses/transfer-stock', {
      'fromWarehouseId': fromWarehouseId,
      'toWarehouseId': toWarehouseId,
      'productCode': productCode,
      'quantity': quantity,
    });
    await Future.wait([loadWarehouses(), loadWarehouseStock(), loadProducts()]);
  }

  // ---------------- التجار (الجملة / جملة الجملة) ----------------
  Future<void> loadTraders() async {
    try {
      final res = await _api.get('/api/traders');
      traders = res is List ? res.map((e) => Trader.fromJson(Map<String, dynamic>.from(e as Map))).toList() : [];
    } catch (_) {
      traders = [];
    }
    notifyListeners();
  }

  Future<void> saveTrader({int? id, required String name, String phone = '', String address = '', String notes = ''}) async {
    final body = {'name': name, 'phone': phone, 'address': address, 'notes': notes};
    if (id != null) {
      await _api.put('/api/traders/$id', body);
    } else {
      await _api.post('/api/traders', body);
    }
    await loadTraders();
  }

  Future<void> deleteTrader(int id) async {
    await _api.delete('/api/traders/$id');
    await loadTraders();
  }

  Future<void> loadTraderTransactions({int? traderId}) async {
    final path = traderId != null ? '/api/traders/$traderId' : '/api/traders/transactions/all';
    final res = await _api.get(path);
    if (traderId != null && res is Map) {
      traderTransactions = ((res['transactions'] ?? []) as List)
          .map((e) => TraderTransaction.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } else if (res is List) {
      traderTransactions = res.map((e) => TraderTransaction.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } else {
      traderTransactions = [];
    }
    notifyListeners();
  }

  Future<void> createTraderTransaction({
    required int traderId,
    required List<Map<String, dynamic>> items,
    double discount = 0,
    double amountPaid = 0,
    String dueDate = '',
    String salespersonName = '',
  }) async {
    await _api.post('/api/traders/$traderId/transactions', {
      'items': items,
      'discount': discount,
      'amountPaid': amountPaid,
      'dueDate': dueDate,
      'salespersonName': salespersonName,
    });
    await Future.wait([loadTraders(), loadTraderTransactions(), loadProducts(), loadWarehouseStock()]);
  }

  Future<void> addTraderPayment(int transactionId, {required double amountPaid, String paymentMethod = 'نقدي', String notes = ''}) async {
    await _api.post('/api/traders/transactions/$transactionId/payments', {
      'amountPaid': amountPaid,
      'paymentMethod': paymentMethod,
      'notes': notes,
    });
    await Future.wait([loadTraders(), loadTraderTransactions()]);
  }

  Future<void> createTraderReturn(
    int traderId, {
    int? transactionId,
    required int productCode,
    required int quantity,
    double? customUnitPrice,
    String reason = '',
  }) async {
    await _api.post('/api/traders/$traderId/returns', {
      if (transactionId != null) 'transactionId': transactionId,
      'productCode': productCode,
      'quantity': quantity,
      if (customUnitPrice != null) 'customUnitPrice': customUnitPrice,
      'reason': reason,
    });
    await Future.wait([loadTraders(), loadTraderTransactions(), loadProducts(), loadReturnedItems()]);
  }
}
