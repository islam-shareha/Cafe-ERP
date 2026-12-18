import 'config.dart';

const categoryLabels = <String, String>{
  'hot_drinks': 'مشروبات ساخنة',
  'cold_drinks': 'مشروبات باردة',
  'juices': 'عصائر فريش',
};

String catLabel(String c) => categoryLabels[c] ?? c;
String money(num v) => '${v.toStringAsFixed(2)} ج.م';
String num2(num v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
String num3(num v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
}

String shiftLabel(String? t) =>
    t == 'morning' ? 'صباحي' : (t == 'evening' ? 'مسائي' : '—');

/// توحيد النص العربي للبحث: حذف التشكيل والتطويل + توحيد الهمزات والتاء المربوطة والألف المقصورة + الأرقام الهندية
String normalizeText(String t) {
  return t
      .toLowerCase()
      .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
      .replaceAll(RegExp('[إأآا]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAllMapped(RegExp('[\u0660-\u0669]'),
          (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString())
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

double _d(dynamic v) {
  if (v == null) return 0.0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0.0;
}

int _i(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ??
      double.tryParse(v.toString())?.toInt() ??
      0;
}

class Product {
  final int id;
  String name;
  double price;
  double costPrice;
  double wholesalePrice;
  double wholesaleOfWholesalePrice;
  String? barcode;
  String manufacturer;
  String manufacturerCode;
  String categoryCode;
  int minAlert;
  int? mainWarehouseId;
  int mainWarehouseStock;
  String category;
  int stock;
  String imageUrl;

  Product({
    required this.id,
    required this.name,
    required this.price,
    this.costPrice = 0.0,
    this.wholesalePrice = 0.0,
    this.wholesaleOfWholesalePrice = 0.0,
    this.barcode,
    this.manufacturer = '',
    this.manufacturerCode = '',
    this.categoryCode = '',
    this.minAlert = 5,
    this.mainWarehouseId,
    this.mainWarehouseStock = 0,
    required this.category,
    required this.stock,
    this.imageUrl = '',
  });

  factory Product.fromJson(Map<String, dynamic> j) {
    final p = _d(j['price']);
    final ws = _d(j['wholesalePrice'] ?? j['wholesale_price']);
    final wsWs =
        _d(j['wholesaleOfWholesalePrice'] ?? j['wholesale_of_wholesale_price']);
    final stockVal = _i(j['stock']);
    return Product(
      id: _i(j['id']),
      name: (j['name'] ?? '').toString(),
      price: p,
      costPrice: _d(j['cost_price'] ?? j['costPrice']),
      wholesalePrice: ws > 0 ? ws : p * 0.85,
      wholesaleOfWholesalePrice: wsWs > 0 ? wsWs : p * 0.75,
      barcode: j['barcode']?.toString(),
      manufacturer: (j['manufacturer'] ?? '').toString(),
      manufacturerCode:
          (j['manufacturerCode'] ?? j['manufacturer_code'] ?? '').toString(),
      categoryCode: (j['categoryCode'] ?? j['category_code'] ?? '').toString(),
      minAlert: j['minAlert'] != null || j['min_alert'] != null
          ? _i(j['minAlert'] ?? j['min_alert'])
          : 5,
      mainWarehouseId:
          j['mainWarehouseId'] != null || j['main_warehouse_id'] != null
              ? _i(j['mainWarehouseId'] ?? j['main_warehouse_id'])
              : null,
      mainWarehouseStock: j['mainWarehouseStock'] != null
          ? _i(j['mainWarehouseStock'])
          : stockVal,
      category: (j['category'] ?? '').toString(),
      stock: stockVal,
      imageUrl: (j['image_url'] ?? j['imageUrl'] ?? '').toString(),
    );
  }

  double priceForTier(String tier) {
    switch (tier) {
      case 'WHOLESALE':
        return costPrice > 0
            ? costPrice
            : (wholesalePrice > 0 ? wholesalePrice : price);
      case 'WHOLESALE_OF_WHOLESALE':
        return wholesaleOfWholesalePrice > 0
            ? wholesaleOfWholesalePrice
            : (wholesalePrice > 0 ? wholesalePrice : price);
      default:
        return price;
    }
  }

  bool get isLowStock => stock <= minAlert;
  double get profit => price - costPrice;
  double get profitMargin => price > 0 ? ((profit / price) * 100) : 0.0;

  bool matches(String q) {
    if (q.isEmpty) return true;
    final hay = normalizeText(
        '$name ${catLabel(category)} ${barcode ?? ''} $manufacturer');
    return q.split(' ').every((tok) => hay.contains(tok));
  }
}

class OrderItem {
  final int id;
  final String name;
  double price;
  final double costPrice;
  final String category;
  final String imageUrl;
  int qty;
  String note;
  String priceType;
  bool useCustomPrice;
  double? customPrice;
  double itemDiscount;

  OrderItem({
    required this.id,
    required this.name,
    required this.price,
    this.costPrice = 0.0,
    required this.category,
    this.imageUrl = '',
    this.qty = 1,
    this.note = '',
    this.priceType = 'RETAIL',
    this.useCustomPrice = false,
    this.customPrice,
    this.itemDiscount = 0.0,
  });

  factory OrderItem.fromProduct(Product p, {String priceType = 'RETAIL'}) =>
      OrderItem(
        id: p.id,
        name: p.name,
        price: p.priceForTier(priceType),
        costPrice: p.costPrice,
        category: p.category,
        imageUrl: p.imageUrl,
        priceType: priceType,
      );

  factory OrderItem.fromJson(Map<String, dynamic> j) => OrderItem(
        id: _i(j['id']),
        name: (j['name'] ?? '').toString(),
        price: _d(j['price']),
        costPrice: _d(j['cost_price'] ?? j['costPrice']),
        category: (j['category'] ?? '').toString(),
        imageUrl: (j['image_url'] ?? j['imageUrl'] ?? '').toString(),
        qty: _i(j['qty']) <= 0 ? 1 : _i(j['qty']),
        note: (j['note'] ?? '').toString(),
        priceType: (j['priceType'] ?? j['price_type'] ?? 'RETAIL').toString(),
        useCustomPrice:
            j['useCustomPrice'] == true || j['use_custom_price'] == true,
        customPrice: j['customPrice'] != null ? _d(j['customPrice']) : null,
        itemDiscount: _d(j['itemDiscount'] ?? j['item_discount']),
      );

  double get effectiveUnitPrice =>
      ((useCustomPrice && customPrice != null ? customPrice! : price) -
              itemDiscount)
          .clamp(0.0, double.infinity);
  double get totalCost => costPrice * qty;
  double get totalRevenue => effectiveUnitPrice * qty;
  double get totalProfit => (effectiveUnitPrice - costPrice) * qty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'price': useCustomPrice && customPrice != null ? customPrice! : price,
        'cost_price': costPrice,
        'costPrice': costPrice,
        'category': category,
        'image_url': imageUrl,
        'qty': qty,
        'note': note,
        'priceType': priceType,
        'useCustomPrice': useCustomPrice,
        if (customPrice != null) 'customPrice': customPrice,
        'itemDiscount': itemDiscount,
      };
}

class Order {
  final String orderId;
  final String table;
  final String time;
  final String paymentType;
  final List<OrderItem> items;
  final double subtotal;
  final double discountAmount;
  final double discountValue;
  final String discountType;
  final double taxRate;
  final double tax;
  final double total;
  final double returnedAmount;
  final double paidAmount;
  final bool isPaid;
  final String? dueDate;
  final String? customerName;
  final String? customerPhone;
  final String priceType;
  final DateTime date;
  final String? shiftType;
  final String? employeeName;
  final int? shiftOrderNumber;
  final String kitchenStatus;
  final String? baristaName;

  Order({
    required this.orderId,
    required this.table,
    required this.time,
    required this.paymentType,
    required this.items,
    required this.subtotal,
    this.discountAmount = 0.0,
    this.discountValue = 0.0,
    this.discountType = 'percent',
    this.taxRate = 0.10,
    required this.tax,
    required this.total,
    this.returnedAmount = 0.0,
    double? paidAmount,
    this.isPaid = true,
    this.dueDate,
    this.customerName,
    this.customerPhone,
    this.priceType = 'RETAIL',
    required this.date,
    this.shiftType,
    this.employeeName,
    this.shiftOrderNumber,
    this.kitchenStatus = 'pending',
    this.baristaName,
  }) : paidAmount = paidAmount ?? total;

  double get netDue => (total - returnedAmount).clamp(0.0, double.infinity);
  double get remainingAmount =>
      isPaid ? 0.0 : (netDue - paidAmount).clamp(0.0, double.infinity);
  bool get isCredit =>
      paymentType == 'آجل' || paymentType.toUpperCase() == 'CREDIT';
  bool get canEditBeforeAccept => kitchenStatus == 'pending';

  factory Order.fromJson(Map<String, dynamic> j) {
    final totalVal = _d(j['total']);
    final isPaidVal = j['isPaid'] != false && j['is_paid'] != false;
    final paidVal = j['paidAmount'] != null || j['paid_amount'] != null
        ? _d(j['paidAmount'] ?? j['paid_amount'])
        : (isPaidVal ? totalVal : 0.0);
    return Order(
      orderId: (j['orderId'] ?? j['order_id'] ?? '').toString(),
      table: (j['table'] ?? j['table_name'] ?? '').toString(),
      time: (j['time'] ?? j['time_str'] ?? '').toString(),
      paymentType: (j['paymentType'] ?? j['payment_type'] ?? 'كاش').toString(),
      items: ((j['items'] ?? []) as List)
          .map((e) => OrderItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      subtotal: _d(j['subtotal']),
      discountAmount: _d(j['discountAmount'] ?? j['discount_amount']),
      discountValue: _d(j['discountValue'] ?? j['discount_value']),
      discountType:
          (j['discountType'] ?? j['discount_type'] ?? 'percent').toString(),
      taxRate: j['taxRate'] != null || j['tax_rate'] != null
          ? _d(j['taxRate'] ?? j['tax_rate'])
          : 0.10,
      tax: _d(j['tax']),
      total: totalVal,
      returnedAmount: _d(j['returnedAmount'] ?? j['returned_amount']),
      paidAmount: paidVal,
      isPaid: isPaidVal,
      dueDate: j['dueDate']?.toString() ?? j['due_date']?.toString(),
      customerName:
          j['customerName']?.toString() ?? j['customer_name']?.toString(),
      customerPhone:
          j['customerPhone']?.toString() ?? j['customer_phone']?.toString(),
      priceType: (j['priceType'] ?? j['price_type'] ?? 'RETAIL').toString(),
      date:
          DateTime.tryParse((j['dateFull'] ?? j['date_full'] ?? '').toString())
                  ?.toLocal() ??
              DateTime.now(),
      shiftType: j['shiftType'] as String? ?? j['shift_type'] as String?,
      employeeName:
          j['employeeName'] as String? ?? j['employee_name'] as String?,
      shiftOrderNumber:
          j['shiftOrderNumber'] == null && j['shift_order_number'] == null
              ? null
              : _i(j['shiftOrderNumber'] ?? j['shift_order_number']),
      kitchenStatus:
          (j['kitchenStatus'] ?? j['kitchen_status'] ?? 'pending').toString(),
      baristaName:
          j['baristaName']?.toString() ?? j['barista_name']?.toString(),
    );
  }
}

class Shift {
  final String shiftType;
  final String employeeName;
  final DateTime startTime;
  final int orderCounter;
  Shift(
      {required this.shiftType,
      required this.employeeName,
      required this.startTime,
      required this.orderCounter});

  factory Shift.fromJson(Map<String, dynamic> j) => Shift(
        shiftType: (j['shiftType'] ?? '').toString(),
        employeeName: (j['employeeName'] ?? '').toString(),
        startTime:
            DateTime.tryParse((j['startTime'] ?? '').toString())?.toLocal() ??
                DateTime.now(),
        orderCounter: _i(j['orderCounter']),
      );
}

/// نموذج الفرع / الكافيه (Tenant for Multi-Tenancy)
class Tenant {
  final int id;
  final String name;
  final String code;
  final String? phone;
  final String? address;
  final double taxRate;
  final int usersCount;
  final int productsCount;
  final int ordersCount;

  Tenant({
    required this.id,
    required this.name,
    required this.code,
    this.phone,
    this.address,
    this.taxRate = 0.10,
    this.usersCount = 0,
    this.productsCount = 0,
    this.ordersCount = 0,
  });

  factory Tenant.fromJson(Map<String, dynamic> j) => Tenant(
        id: _i(j['id']),
        name: (j['name'] ?? '').toString(),
        code: (j['code'] ?? '').toString(),
        phone: j['phone'] as String?,
        address: j['address'] as String?,
        taxRate: _d(j['tax_rate']),
        usersCount: _i(j['users_count']),
        productsCount: _i(j['products_count']),
        ordersCount: _i(j['orders_count']),
      );
}

/// صلاحيات الكاشير التفصيلية (من Ziyad)
class UserPermissions {
  final bool canViewReports;
  final bool canManageWarehouse;
  final bool canManageWarehouses;
  final bool canProcessReturns;
  final bool canGiveDiscount;
  final bool canManageBudget;
  final bool canManagePayroll;
  final bool canViewTradersAndSuppliers;
  final bool canViewPurchases;

  const UserPermissions({
    this.canViewReports = false,
    this.canManageWarehouse = false,
    this.canManageWarehouses = false,
    this.canProcessReturns = false,
    this.canGiveDiscount = true,
    this.canManageBudget = false,
    this.canManagePayroll = false,
    this.canViewTradersAndSuppliers = false,
    this.canViewPurchases = false,
  });

  factory UserPermissions.allTrue() => const UserPermissions(
        canViewReports: true,
        canManageWarehouse: true,
        canManageWarehouses: true,
        canProcessReturns: true,
        canGiveDiscount: true,
        canManageBudget: true,
        canManagePayroll: true,
        canViewTradersAndSuppliers: true,
        canViewPurchases: true,
      );

  factory UserPermissions.fromJson(dynamic raw, {String role = 'cashier'}) {
    if (role == 'admin' || role == 'super_admin')
      return UserPermissions.allTrue();
    final map = raw is Map ? raw : const {};
    return UserPermissions(
      canViewReports: map['canViewReports'] == true,
      canManageWarehouse: map['canManageWarehouse'] == true,
      canManageWarehouses: map['canManageWarehouses'] == true ||
          map['canManageWarehouse'] == true,
      canProcessReturns: map['canProcessReturns'] == true,
      canGiveDiscount: map['canGiveDiscount'] != false,
      canManageBudget: map['canManageBudget'] == true,
      canManagePayroll: map['canManagePayroll'] == true,
      canViewTradersAndSuppliers: map['canViewTradersAndSuppliers'] == true,
      canViewPurchases: map['canViewPurchases'] == true,
    );
  }

  bool allows(String key) {
    switch (key) {
      case 'canViewReports':
        return canViewReports;
      case 'canManageWarehouse':
        return canManageWarehouse;
      case 'canManageWarehouses':
        return canManageWarehouses || canManageWarehouse;
      case 'canProcessReturns':
        return canProcessReturns;
      case 'canGiveDiscount':
        return canGiveDiscount;
      case 'canManageBudget':
        return canManageBudget;
      case 'canManagePayroll':
        return canManagePayroll;
      case 'canViewTradersAndSuppliers':
        return canViewTradersAndSuppliers;
      case 'canViewPurchases':
        return canViewPurchases;
      default:
        return false;
    }
  }

  Map<String, bool> toJson() => {
        'canViewReports': canViewReports,
        'canManageWarehouse': canManageWarehouse,
        'canManageWarehouses': canManageWarehouses,
        'canProcessReturns': canProcessReturns,
        'canGiveDiscount': canGiveDiscount,
        'canManageBudget': canManageBudget,
        'canManagePayroll': canManagePayroll,
        'canViewTradersAndSuppliers': canViewTradersAndSuppliers,
        'canViewPurchases': canViewPurchases,
      };

  UserPermissions copyWith({
    bool? canViewReports,
    bool? canManageWarehouse,
    bool? canManageWarehouses,
    bool? canProcessReturns,
    bool? canGiveDiscount,
    bool? canManageBudget,
    bool? canManagePayroll,
    bool? canViewTradersAndSuppliers,
    bool? canViewPurchases,
  }) {
    return UserPermissions(
      canViewReports: canViewReports ?? this.canViewReports,
      canManageWarehouse: canManageWarehouse ?? this.canManageWarehouse,
      canManageWarehouses: canManageWarehouses ?? this.canManageWarehouses,
      canProcessReturns: canProcessReturns ?? this.canProcessReturns,
      canGiveDiscount: canGiveDiscount ?? this.canGiveDiscount,
      canManageBudget: canManageBudget ?? this.canManageBudget,
      canManagePayroll: canManagePayroll ?? this.canManagePayroll,
      canViewTradersAndSuppliers:
          canViewTradersAndSuppliers ?? this.canViewTradersAndSuppliers,
      canViewPurchases: canViewPurchases ?? this.canViewPurchases,
    );
  }
}

/// نموذج المستخدم (مع أدوار: super_admin, admin, cashier)
class AppUser {
  final int? id;
  final String username;
  final String role;
  final String? phone;
  final String? email;
  final int? tenantId;
  final String? tenantName;
  final bool isActive;
  final UserPermissions permissions;

  AppUser({
    this.id,
    required this.username,
    required this.role,
    this.phone,
    this.email,
    this.tenantId,
    this.tenantName,
    this.isActive = true,
    UserPermissions? permissions,
  }) : permissions = permissions ?? UserPermissions.fromJson(null, role: role);

  factory AppUser.fromJson(Map<String, dynamic> j) {
    final r = (j['role'] ?? 'cashier').toString();
    return AppUser(
      id: j['id'] == null ? null : _i(j['id']),
      username: (j['username'] ?? '').toString(),
      role: r,
      phone: j['phone'] as String?,
      email: j['email'] as String?,
      tenantId: j['tenant_id'] == null ? null : _i(j['tenant_id']),
      tenantName: j['tenant_name'] as String?,
      isActive: j['is_active'] != false && j['isActive'] != false,
      permissions: UserPermissions.fromJson(j['permissions'], role: r),
    );
  }

  bool get isSuperAdmin => role == 'super_admin';
  bool get isAdmin => role == 'admin' || isSuperAdmin;
  bool get isCashier => role == 'cashier' || role == 'employee';

  String get roleDisplay {
    if (isSuperAdmin) return '👑 سوبر أدمن (Super Admin)';
    if (role == 'admin') return '🛡️ أدمن فرع (Admin)';
    return '💼 كاشير (Cashier)';
  }
}

class KitchenOrder {
  final String id;
  final String table;
  final String paymentType;
  final List<OrderItem> items;
  final String time;
  final String kitchenStatus;
  final String? baristaName;
  final double total;
  final double paidAmount;
  KitchenOrder({
    required this.id,
    required this.table,
    required this.paymentType,
    required this.items,
    required this.time,
    this.kitchenStatus = 'pending',
    this.baristaName,
    this.total = 0.0,
    this.paidAmount = 0.0,
  });

  bool get isAccepted => kitchenStatus == 'accepted';
  double get changeAmount =>
      paidAmount > total && total > 0 ? paidAmount - total : 0.0;

  factory KitchenOrder.fromJson(Map<String, dynamic> j) => KitchenOrder(
        id: (j['id'] ?? '').toString(),
        table: (j['table'] ?? '').toString(),
        paymentType: (j['paymentType'] ?? 'كاش').toString(),
        items: ((j['items'] ?? []) as List)
            .map((e) => OrderItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        time: (j['time'] ?? '').toString(),
        kitchenStatus:
            (j['kitchenStatus'] ?? j['kitchen_status'] ?? 'pending').toString(),
        baristaName:
            j['baristaName']?.toString() ?? j['barista_name']?.toString(),
        total: _d(j['total']),
        paidAmount: _d(j['paidAmount'] ?? j['paid_amount']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'table': table,
        'paymentType': paymentType,
        'items': items.map((e) => e.toJson()).toList(),
        'time': time,
        'kitchenStatus': kitchenStatus,
        'baristaName': baristaName,
        'total': total,
        'paidAmount': paidAmount,
      };
}

/// نموذج المادة الخام / المكونات (Raw Material & Ingredients - بالكيلو واللتر والعبوة)
class RawMaterial {
  final int id;
  String name;
  String category;
  double quantity;
  String unit;
  double minAlert;
  double pricePerKg;

  RawMaterial({
    required this.id,
    required this.name,
    required this.category,
    required this.quantity,
    this.unit = 'كجم',
    this.minAlert = 5.0,
    this.pricePerKg = 0.0,
  });

  double get pricePerGram => pricePerKg / 1000.0;

  factory RawMaterial.fromJson(Map<String, dynamic> j) => RawMaterial(
        id: _i(j['id']),
        name: (j['name'] ?? '').toString(),
        category: (j['category'] ?? 'ingredients').toString(),
        quantity: _d(j['quantity']),
        unit: (j['unit'] ?? 'كجم').toString(),
        minAlert: _d(j['min_alert'] ?? j['minAlert'] ?? 5.0),
        pricePerKg: _d(j['price_per_kg'] ?? j['pricePerKg']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'quantity': quantity,
        'unit': unit,
        'min_alert': minAlert,
        'price_per_kg': pricePerKg,
      };

  bool get isOutOfStock => quantity <= 0;
  bool get isLowStock => quantity > 0 && quantity <= minAlert;
  bool get isGoodStock => quantity > minAlert;

  String get statusText {
    if (isOutOfStock) return 'نفذت من المخزن 🔴';
    if (isLowStock) return 'يقترب من النفاد ⚠️';
    return 'متوفر بالمخزن 🟢';
  }

  bool matches(String q) {
    if (q.isEmpty) return true;
    final hay = normalizeText('$name $category $unit');
    return q.split(' ').every((tok) => hay.contains(tok));
  }
}

/// قاعدة خصم تلقائي من المخزن حسب قسم المنتج
class CategoryMaterialRule {
  final int id;
  final String category;
  final int materialId;
  final String materialName;
  final String unit;
  final double quantityPerUnit;

  CategoryMaterialRule({
    required this.id,
    required this.category,
    required this.materialId,
    required this.materialName,
    required this.unit,
    required this.quantityPerUnit,
  });

  factory CategoryMaterialRule.fromJson(Map<String, dynamic> j) =>
      CategoryMaterialRule(
        id: _i(j['id']),
        category: (j['category'] ?? '').toString(),
        materialId: _i(j['material_id'] ?? j['materialId']),
        materialName:
            (j['material_name'] ?? j['materialName'] ?? '').toString(),
        unit: (j['unit'] ?? '').toString(),
        quantityPerUnit: _d(j['quantity_per_unit'] ?? j['quantityPerUnit']),
      );
}

/// نموذج الموظف / طاقم العمل (Staff & Employee)
class StaffMember {
  final int id;
  String name;
  String role;
  String phone;
  String nationalId;
  String fingerprintId;
  double salary;
  String salaryType; // 'monthly' | 'daily' | 'hourly'
  String shiftPreference; // 'morning' | 'evening' | 'all'
  String hireDate;
  String status; // 'active' | 'on_leave' | 'inactive'
  String notes;
  double currentMonthAdvances;
  double currentMonthBonuses;
  double currentMonthDeductions;

  StaffMember({
    required this.id,
    required this.name,
    required this.role,
    this.phone = '',
    this.nationalId = '',
    this.fingerprintId = '',
    required this.salary,
    this.salaryType = 'monthly',
    this.shiftPreference = 'morning',
    this.hireDate = '',
    this.status = 'active',
    this.notes = '',
    this.currentMonthAdvances = 0.0,
    this.currentMonthBonuses = 0.0,
    this.currentMonthDeductions = 0.0,
  });

  factory StaffMember.fromJson(Map<String, dynamic> j) => StaffMember(
        id: _i(j['id']),
        name: (j['name'] ?? '').toString(),
        role: (j['role'] ?? 'باريستا').toString(),
        phone: (j['phone'] ?? '').toString(),
        nationalId: (j['nationalId'] ?? j['national_id'] ?? '').toString(),
        fingerprintId:
            (j['fingerprintId'] ?? j['fingerprint_id'] ?? '').toString(),
        salary: _d(j['salary']),
        salaryType:
            (j['salaryType'] ?? j['salary_type'] ?? 'monthly').toString(),
        shiftPreference:
            (j['shiftPreference'] ?? j['shift_preference'] ?? 'morning')
                .toString(),
        hireDate: (j['hireDate'] ?? j['hire_date'] ?? '').toString(),
        status: (j['status'] ?? 'active').toString(),
        notes: (j['notes'] ?? '').toString(),
        currentMonthAdvances: _d(j['currentMonthAdvances']),
        currentMonthBonuses: _d(j['currentMonthBonuses']),
        currentMonthDeductions: _d(j['currentMonthDeductions']),
      );

  bool get isActive => status == 'active';
  bool get isOnLeave => status == 'on_leave';
  bool get isInactive => status == 'inactive';

  double get netPayable =>
      salary -
      currentMonthAdvances +
      currentMonthBonuses -
      currentMonthDeductions;

  String get salaryTypeDisplay {
    switch (salaryType) {
      case 'daily':
        return 'يومي';
      case 'hourly':
        return 'بالساعة';
      default:
        return 'شهري';
    }
  }

  String get shiftDisplay {
    switch (shiftPreference) {
      case 'evening':
        return 'مسائي 🌙';
      case 'all':
        return 'شيفتين / مرن 🔄';
      default:
        return 'صباحي ☀️';
    }
  }

  String get statusDisplay {
    if (isActive) return 'نشط 🟢';
    if (isOnLeave) return 'إجازة 🟡';
    return 'متوقف 🔴';
  }

  bool matches(String q) {
    if (q.isEmpty) return true;
    final hay = normalizeText('$name $role $phone $nationalId $notes');
    return q.split(' ').every((tok) => hay.contains(tok));
  }
}

class AttendanceRecord {
  final int id;
  final int? staffId;
  final String staffName;
  final String fingerprintId;
  final String workDate;
  final String? checkIn;
  final String? checkOut;
  final int workMinutes;
  final String source;
  final String deviceSn;
  final String notes;

  AttendanceRecord({
    required this.id,
    this.staffId,
    required this.staffName,
    this.fingerprintId = '',
    required this.workDate,
    this.checkIn,
    this.checkOut,
    this.workMinutes = 0,
    this.source = 'manual',
    this.deviceSn = '',
    this.notes = '',
  });

  factory AttendanceRecord.fromJson(Map<String, dynamic> j) => AttendanceRecord(
        id: _i(j['id']),
        staffId: j['staffId'] != null ? _i(j['staffId']) : null,
        staffName: (j['staffName'] ?? j['staff_name'] ?? 'موظف').toString(),
        fingerprintId:
            (j['fingerprintId'] ?? j['fingerprint_id'] ?? '').toString(),
        workDate: (j['workDate'] ?? j['work_date'] ?? '').toString(),
        checkIn: j['checkIn']?.toString() ?? j['check_in']?.toString(),
        checkOut: j['checkOut']?.toString() ?? j['check_out']?.toString(),
        workMinutes: _i(j['workMinutes'] ?? j['work_minutes']),
        source: (j['source'] ?? 'manual').toString(),
        deviceSn: (j['deviceSn'] ?? j['device_sn'] ?? '').toString(),
        notes: (j['notes'] ?? '').toString(),
      );
}

class FingerprintDeviceConfig {
  final String deviceName;
  final String brand;
  final String ipAddress;
  final int port;
  final String serialNumber;
  final String apiKey;
  final bool isActive;
  final String? lastSyncAt;
  final String webhookUrl;
  final String admsUrl;

  FingerprintDeviceConfig({
    this.deviceName = 'جهاز البصمة الرئيسي',
    this.brand = 'ZKTeco',
    this.ipAddress = '',
    this.port = 4370,
    this.serialNumber = '',
    this.apiKey = '',
    this.isActive = true,
    this.lastSyncAt,
    this.webhookUrl = '',
    this.admsUrl = '',
  });

  factory FingerprintDeviceConfig.fromJson(Map<String, dynamic> j) =>
      FingerprintDeviceConfig(
        deviceName: (j['deviceName'] ?? 'جهاز البصمة الرئيسي').toString(),
        brand: (j['brand'] ?? 'ZKTeco').toString(),
        ipAddress: (j['ipAddress'] ?? '').toString(),
        port: _i(j['port'] ?? 4370),
        serialNumber: (j['serialNumber'] ?? '').toString(),
        apiKey: (j['apiKey'] ?? '').toString(),
        isActive: j['isActive'] != false,
        lastSyncAt: j['lastSyncAt']?.toString(),
        webhookUrl: (j['webhookUrl'] ?? '').toString(),
        admsUrl: (j['admsUrl'] ?? '').toString(),
      );
}

/// نموذج المعاملة المالية للموظف (سلفة، مكافأة، خصم، راتب)
class StaffTransaction {
  final int id;
  final int staffId;
  final String type; // 'advance' | 'bonus' | 'deduction' | 'salary'
  final double amount;
  final String date;
  final String notes;

  StaffTransaction({
    required this.id,
    required this.staffId,
    required this.type,
    required this.amount,
    required this.date,
    this.notes = '',
  });

  factory StaffTransaction.fromJson(Map<String, dynamic> j) => StaffTransaction(
        id: _i(j['id']),
        staffId: _i(j['staffId'] ?? j['staff_id']),
        type: (j['type'] ?? 'advance').toString(),
        amount: _d(j['amount']),
        date: (j['date'] ?? '').toString(),
        notes: (j['notes'] ?? '').toString(),
      );

  String get typeDisplay {
    switch (type) {
      case 'advance':
        return 'سلفة نقدية 💵';
      case 'bonus':
        return 'مكافأة / حافز 🎁';
      case 'deduction':
        return 'خصم / جزاء 🔻';
      case 'salary':
        return 'صرف راتب 💳';
      default:
        return type;
    }
  }
}

/// تقييم ورأي العميل (Customer Review)
class CustomerReview {
  final int id;
  final int? productCode;
  final String productName;
  final String customerName;
  final int rating;
  final String comment;
  final DateTime createdAt;

  CustomerReview({
    required this.id,
    this.productCode,
    this.productName = '',
    required this.customerName,
    required this.rating,
    this.comment = '',
    required this.createdAt,
  });

  factory CustomerReview.fromJson(Map<String, dynamic> j) => CustomerReview(
        id: _i(j['id']),
        productCode: j['product_code'] != null ? _i(j['product_code']) : null,
        productName: (j['product_name'] ?? '').toString(),
        customerName: (j['customer_name'] ?? '').toString(),
        rating: _i(j['rating']),
        comment: (j['comment'] ?? '').toString(),
        createdAt:
            DateTime.tryParse((j['created_at'] ?? '').toString())?.toLocal() ??
                DateTime.now(),
      );

  String get starsDisplay => '★' * rating + '☆' * (5 - rating);

  bool matches(String q) {
    if (q.isEmpty) return true;
    final hay = normalizeText('$customerName $productName $comment');
    return q.split(' ').every((tok) => hay.contains(tok));
  }
}

/// قرار مقترح لزيادة المبيعات مبني على آراء العملاء والمبيعات
class SalesDecision {
  final String id;
  final String type;
  final String priority;
  final String priorityLabel;
  final String title;
  final String decision;
  final String reason;
  final String expectedImpact;
  final String? relatedProduct;
  final double? avgRating;
  final int reviewCount;
  final int salesQty;
  final double revenue;
  final double? profitMargin;

  SalesDecision({
    required this.id,
    required this.type,
    required this.priority,
    required this.priorityLabel,
    required this.title,
    required this.decision,
    required this.reason,
    required this.expectedImpact,
    this.relatedProduct,
    this.avgRating,
    this.reviewCount = 0,
    this.salesQty = 0,
    this.revenue = 0,
    this.profitMargin,
  });

  factory SalesDecision.fromJson(Map<String, dynamic> j) {
    final metrics = (j['metrics'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    return SalesDecision(
      id: (j['id'] ?? '').toString(),
      type: (j['type'] ?? '').toString(),
      priority: (j['priority'] ?? 'opportunity').toString(),
      priorityLabel: (j['priorityLabel'] ?? 'فرصة نمو').toString(),
      title: (j['title'] ?? '').toString(),
      decision: (j['decision'] ?? '').toString(),
      reason: (j['reason'] ?? '').toString(),
      expectedImpact: (j['expectedImpact'] ?? '').toString(),
      relatedProduct: j['relatedProduct']?.toString(),
      avgRating: metrics['avgRating'] != null ? _d(metrics['avgRating']) : null,
      reviewCount: _i(metrics['reviewCount']),
      salesQty: _i(metrics['salesQty']),
      revenue: _d(metrics['revenue']),
      profitMargin:
          metrics['profitMargin'] != null ? _d(metrics['profitMargin']) : null,
    );
  }
}

/// حزمة ملخص وقرارات زيادة المبيعات
class SalesDecisionsBundle {
  final int totalDecisions;
  final int highPriorityCount;
  final int opportunityCount;
  final int analyzedReviews;
  final int analyzedOrders;
  final List<SalesDecision> decisions;

  SalesDecisionsBundle({
    required this.totalDecisions,
    required this.highPriorityCount,
    required this.opportunityCount,
    required this.analyzedReviews,
    required this.analyzedOrders,
    required this.decisions,
  });

  factory SalesDecisionsBundle.fromJson(Map<String, dynamic> j) {
    final summary = (j['summary'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final rawList = (j['decisions'] as List?) ?? const [];
    return SalesDecisionsBundle(
      totalDecisions: _i(summary['totalDecisions']),
      highPriorityCount: _i(summary['highPriorityCount']),
      opportunityCount: _i(summary['opportunityCount']),
      analyzedReviews: _i(summary['analyzedReviews']),
      analyzedOrders: _i(summary['analyzedOrders']),
      decisions: rawList
          .whereType<Map>()
          .map((e) => SalesDecision.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

/// تحليلات ومؤشرات آراء العملاء للوحة التحكم (Feedback Analytics)
class FeedbackAnalytics {
  final int totalReviews;
  final double averageRating;
  final int satisfactionRate;
  final int positiveCount;
  final int neutralCount;
  final int negativeCount;
  final int positivePercent;
  final int neutralPercent;
  final int negativePercent;
  final Map<int, int> stars;
  final List<Map<String, dynamic>> topRatedProducts;
  final List<Map<String, dynamic>> lowRatedProducts;
  final SalesDecisionsBundle? salesDecisions;
  final List<CustomerReview> reviews;

  FeedbackAnalytics({
    required this.totalReviews,
    required this.averageRating,
    required this.satisfactionRate,
    required this.positiveCount,
    required this.neutralCount,
    required this.negativeCount,
    required this.positivePercent,
    required this.neutralPercent,
    required this.negativePercent,
    required this.stars,
    required this.topRatedProducts,
    required this.lowRatedProducts,
    this.salesDecisions,
    required this.reviews,
  });

  factory FeedbackAnalytics.fromJson(Map<String, dynamic> j) {
    final sentiment = (j['sentiment'] as Map<String, dynamic>?) ?? {};
    final starsRaw = (j['stars'] as Map<String, dynamic>?) ?? {};
    final rawDecisions = j['salesDecisions'];
    final starsMap = <int, int>{
      5: _i(starsRaw['5']),
      4: _i(starsRaw['4']),
      3: _i(starsRaw['3']),
      2: _i(starsRaw['2']),
      1: _i(starsRaw['1']),
    };

    return FeedbackAnalytics(
      totalReviews: _i(j['totalReviews']),
      averageRating: _d(j['averageRating']),
      satisfactionRate: _i(j['satisfactionRate']),
      positiveCount: _i(sentiment['positive']),
      neutralCount: _i(sentiment['neutral']),
      negativeCount: _i(sentiment['negative']),
      positivePercent: _i(sentiment['positivePercent']),
      neutralPercent: _i(sentiment['neutralPercent']),
      negativePercent: _i(sentiment['negativePercent']),
      stars: starsMap,
      topRatedProducts:
          ((j['topRatedProducts'] as List?) ?? []).cast<Map<String, dynamic>>(),
      lowRatedProducts:
          ((j['lowRatedProducts'] as List?) ?? []).cast<Map<String, dynamic>>(),
      salesDecisions: rawDecisions is Map
          ? SalesDecisionsBundle.fromJson(
              Map<String, dynamic>.from(rawDecisions))
          : null,
      reviews: ((j['reviews'] as List?) ?? [])
          .map((e) => CustomerReview.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// تبويب جلسة بيع متعددة داخل شاشة الكاشير (Multi-tab POS from Ziyad)
class PosTabSession {
  final int id;
  int? draftId;
  String table;
  String paymentType;
  String priceType;
  final List<OrderItem> cart;
  double discountValue;
  bool discountIsPercent;
  bool taxEnabled;
  double taxRate;
  String notes;
  String customerName;
  String customerPhone;
  DateTime? creditDueDate;
  double initialPayment;

  PosTabSession({
    required this.id,
    this.draftId,
    this.table = 'طاولة 1',
    this.paymentType = 'كاش',
    this.priceType = 'RETAIL',
    List<OrderItem>? cart,
    this.discountValue = 0.0,
    this.discountIsPercent = true,
    this.taxEnabled = true,
    this.taxRate = AppConfig.taxRate,
    this.notes = '',
    this.customerName = '',
    this.customerPhone = '',
    this.creditDueDate,
    this.initialPayment = 0.0,
  }) : cart = cart ?? [];

  double get subtotal => cart.fold(0.0, (s, i) => s + i.totalRevenue);

  double get discountAmount {
    if (discountValue <= 0 || subtotal <= 0) return 0.0;
    if (discountIsPercent)
      return subtotal * (discountValue.clamp(0.0, 100.0) / 100.0);
    return discountValue.clamp(0.0, subtotal);
  }

  double get afterDiscount =>
      (subtotal - discountAmount).clamp(0.0, double.infinity);
  double get tax => taxEnabled ? afterDiscount * taxRate : 0.0;
  double get total => afterDiscount + tax;
}

class OrderDraft {
  final int id;
  final String title;
  final String table;
  final String paymentType;
  final double discountValue;
  final bool discountIsPercent;
  final List<OrderItem> items;
  final String notes;
  final String username;
  final DateTime updatedAt;

  OrderDraft({
    required this.id,
    required this.title,
    required this.table,
    required this.paymentType,
    required this.discountValue,
    required this.discountIsPercent,
    required this.items,
    this.notes = '',
    this.username = '',
    required this.updatedAt,
  });

  factory OrderDraft.fromJson(Map<String, dynamic> j) => OrderDraft(
        id: _i(j['id']),
        title: (j['title'] ?? '').toString(),
        table: (j['table'] ?? 'طاولة 1').toString(),
        paymentType: (j['paymentType'] ?? 'كاش').toString(),
        discountValue: _d(j['discountValue']),
        discountIsPercent: j['discountIsPercent'] != false,
        items: ((j['items'] ?? []) as List)
            .map((e) => OrderItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        notes: (j['notes'] ?? '').toString(),
        username: (j['username'] ?? '').toString(),
        updatedAt:
            DateTime.tryParse((j['updatedAt'] ?? '').toString())?.toLocal() ??
                DateTime.now(),
      );
}

class OrderReturn {
  final int id;
  final String orderId;
  final int? productCode;
  final String productName;
  final int quantity;
  final double unitPrice;
  final double totalReturnAmount;
  final double profitImpact;
  final double refundAmount;
  final bool restoreStock;
  final String reason;
  final String notes;
  final String processedBy;
  final DateTime returnDate;

  OrderReturn({
    required this.id,
    required this.orderId,
    this.productCode,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.totalReturnAmount,
    required this.profitImpact,
    required this.refundAmount,
    required this.restoreStock,
    required this.reason,
    this.notes = '',
    this.processedBy = '',
    required this.returnDate,
  });

  factory OrderReturn.fromJson(Map<String, dynamic> j) => OrderReturn(
        id: _i(j['id']),
        orderId: (j['orderId'] ?? '').toString(),
        productCode: j['productCode'] == null ? null : _i(j['productCode']),
        productName: (j['productName'] ?? '').toString(),
        quantity: _i(j['quantity']),
        unitPrice: _d(j['unitPrice']),
        totalReturnAmount: _d(j['totalReturnAmount']),
        profitImpact: _d(j['profitImpact']),
        refundAmount: _d(j['refundAmount']),
        restoreStock: j['restoreStock'] == true,
        reason: (j['reason'] ?? '').toString(),
        notes: (j['notes'] ?? '').toString(),
        processedBy: (j['processedBy'] ?? '').toString(),
        returnDate:
            DateTime.tryParse((j['returnDate'] ?? '').toString())?.toLocal() ??
                DateTime.now(),
      );
}

class BudgetReport {
  final double initialCapital;
  final double currentCapital;
  final double totalCashIn;
  final double totalCashOut;
  final double cashSales;
  final double electronicSales;
  final double creditPaymentsReceived;
  final double traderPaymentsReceived;
  final double netSales;
  final double manualIncomes;
  final double manualExpenses;
  final double supplierPayments;
  final double payrollExpenses;
  final double customerRefunds;
  final double grossProfit;
  final double netProfit;
  final double payables;
  final double receivables;

  BudgetReport({
    this.initialCapital = 0,
    this.currentCapital = 0,
    this.totalCashIn = 0,
    this.totalCashOut = 0,
    this.cashSales = 0,
    this.electronicSales = 0,
    this.creditPaymentsReceived = 0,
    this.traderPaymentsReceived = 0,
    this.netSales = 0,
    this.manualIncomes = 0,
    this.manualExpenses = 0,
    this.supplierPayments = 0,
    this.payrollExpenses = 0,
    this.customerRefunds = 0,
    this.grossProfit = 0,
    this.netProfit = 0,
    this.payables = 0,
    this.receivables = 0,
  });

  factory BudgetReport.fromJson(Map<String, dynamic> j) {
    final cap = (j['capital'] as Map?) ?? const {};
    final sum = (j['summary'] as Map?) ?? const {};
    final bs = (j['balanceSheet'] as Map?) ?? const {};
    return BudgetReport(
      initialCapital: _d(cap['initial']),
      currentCapital: _d(cap['current']),
      totalCashIn: _d(cap['totalCashIn']),
      totalCashOut: _d(cap['totalCashOut']),
      cashSales: _d(sum['cashSales']),
      electronicSales: _d(sum['electronicSales']),
      creditPaymentsReceived: _d(sum['creditPaymentsReceived']),
      traderPaymentsReceived: _d(sum['traderPaymentsReceived']),
      netSales: _d(sum['netSales']),
      manualIncomes: _d(sum['manualIncomes']),
      manualExpenses: _d(sum['manualExpenses']),
      supplierPayments: _d(sum['supplierPayments']),
      payrollExpenses: _d(sum['payrollExpenses']),
      customerRefunds: _d(sum['customerRefunds']),
      grossProfit: _d(sum['grossProfit']),
      netProfit: _d(sum['netProfit']),
      payables: _d(bs['payables']),
      receivables: _d(bs['receivables']),
    );
  }
}

class BudgetEntry {
  final int id;
  final String type;
  final double amount;
  final String category;
  final String description;
  final DateTime entryDate;
  final String createdBy;

  BudgetEntry({
    required this.id,
    required this.type,
    required this.amount,
    this.category = '',
    this.description = '',
    required this.entryDate,
    this.createdBy = '',
  });

  factory BudgetEntry.fromJson(Map<String, dynamic> j) => BudgetEntry(
        id: _i(j['id']),
        type: (j['type'] ?? '').toString(),
        amount: _d(j['amount']),
        category: (j['category'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        entryDate:
            DateTime.tryParse((j['entryDate'] ?? '').toString())?.toLocal() ??
                DateTime.now(),
        createdBy: (j['createdBy'] ?? '').toString(),
      );
}

class CashFlowItem {
  final String type;
  final String category;
  final String description;
  final double amount;
  final DateTime date;

  CashFlowItem({
    required this.type,
    required this.category,
    required this.description,
    required this.amount,
    required this.date,
  });

  factory CashFlowItem.fromJson(Map<String, dynamic> j) => CashFlowItem(
        type: (j['type'] ?? 'INCOME').toString(),
        category: (j['category'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        amount: _d(j['amount']),
        date: DateTime.tryParse((j['date'] ?? '').toString())?.toLocal() ??
            DateTime.now(),
      );
}

class PayrollCycleSummary {
  final int year;
  final int month;
  final double baseSalary;
  final double totalAdvances;
  final double totalBonuses;
  final double totalDeductions;
  final double totalSalaryPayments;
  final double netSalaryDue;
  final double totalPaid;
  final double remainingSalary;
  final bool isSettled;

  PayrollCycleSummary({
    required this.year,
    required this.month,
    required this.baseSalary,
    required this.totalAdvances,
    required this.totalBonuses,
    required this.totalDeductions,
    required this.totalSalaryPayments,
    required this.netSalaryDue,
    required this.totalPaid,
    required this.remainingSalary,
    required this.isSettled,
  });

  factory PayrollCycleSummary.fromJson(Map<String, dynamic> j) =>
      PayrollCycleSummary(
        year: _i(j['year']),
        month: _i(j['month']),
        baseSalary: _d(j['baseSalary']),
        totalAdvances: _d(j['totalAdvances']),
        totalBonuses: _d(j['totalBonuses']),
        totalDeductions: _d(j['totalDeductions']),
        totalSalaryPayments: _d(j['totalSalaryPayments']),
        netSalaryDue: _d(j['netSalaryDue']),
        totalPaid: _d(j['totalPaid']),
        remainingSalary: _d(j['remainingSalary']),
        isSettled: j['isSettled'] == true,
      );
}

class Supplier {
  final int id;
  final String name;
  final String phone;
  final String address;
  final String notes;
  final int invoicesCount;
  final double totalPurchases;
  final double totalPaid;
  final double totalRemaining;

  Supplier({
    required this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.notes = '',
    this.invoicesCount = 0,
    this.totalPurchases = 0,
    this.totalPaid = 0,
    this.totalRemaining = 0,
  });

  factory Supplier.fromJson(Map<String, dynamic> j) => Supplier(
        id: _i(j['id']),
        name: (j['name'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        address: (j['address'] ?? '').toString(),
        notes: (j['notes'] ?? '').toString(),
        invoicesCount: _i(j['invoicesCount']),
        totalPurchases: _d(j['totalPurchases']),
        totalPaid: _d(j['totalPaid']),
        totalRemaining: _d(j['totalRemaining']),
      );
}

class PurchaseInvoiceItem {
  final int id;
  final int? materialId;
  final int? productCode;
  final String itemType;
  final String materialName;
  final String unit;
  final double quantity;
  final double unitCost;
  final double totalCost;

  PurchaseInvoiceItem({
    required this.id,
    this.materialId,
    this.productCode,
    this.itemType = 'material',
    required this.materialName,
    this.unit = '',
    required this.quantity,
    required this.unitCost,
    required this.totalCost,
  });

  factory PurchaseInvoiceItem.fromJson(Map<String, dynamic> j) =>
      PurchaseInvoiceItem(
        id: _i(j['id']),
        materialId: j['materialId'] == null ? null : _i(j['materialId']),
        productCode: j['productCode'] == null ? null : _i(j['productCode']),
        itemType: (j['itemType'] ?? 'material').toString(),
        materialName: (j['materialName'] ?? '').toString(),
        unit: (j['unit'] ?? '').toString(),
        quantity: _d(j['quantity']),
        unitCost: _d(j['unitCost']),
        totalCost: _d(j['totalCost']),
      );
}

class PurchaseInvoice {
  final int id;
  final int supplierId;
  final String supplierName;
  final String invoiceNumber;
  final double totalAmount;
  final double amountPaid;
  final double remainingAmount;
  final bool isPaid;
  final String dueDate;
  final String notes;
  final DateTime transactionDate;
  final List<PurchaseInvoiceItem> items;

  PurchaseInvoice({
    required this.id,
    required this.supplierId,
    this.supplierName = '',
    this.invoiceNumber = '',
    required this.totalAmount,
    required this.amountPaid,
    required this.remainingAmount,
    required this.isPaid,
    this.dueDate = '',
    this.notes = '',
    required this.transactionDate,
    this.items = const [],
  });

  factory PurchaseInvoice.fromJson(Map<String, dynamic> j) => PurchaseInvoice(
        id: _i(j['id']),
        supplierId: _i(j['supplierId']),
        supplierName: (j['supplierName'] ?? '').toString(),
        invoiceNumber: (j['invoiceNumber'] ?? '').toString(),
        totalAmount: _d(j['totalAmount']),
        amountPaid: _d(j['amountPaid']),
        remainingAmount: _d(j['remainingAmount']),
        isPaid: j['isPaid'] == true,
        dueDate: (j['dueDate'] ?? '').toString(),
        notes: (j['notes'] ?? '').toString(),
        transactionDate:
            DateTime.tryParse((j['transactionDate'] ?? '').toString())
                    ?.toLocal() ??
                DateTime.now(),
        items: ((j['items'] ?? []) as List)
            .map((e) => PurchaseInvoiceItem.fromJson(
                Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class SupplierReturn {
  final int id;
  final int supplierId;
  final int? originalInvoiceId;
  final int? productCode;
  final int? materialId;
  final String itemName;
  final double quantityReturned;
  final double pricePerUnitAtReturn;
  final double totalReturnValue;
  final String status;
  final String? resolutionType;
  final String reason;
  final DateTime returnDate;

  SupplierReturn({
    required this.id,
    required this.supplierId,
    this.originalInvoiceId,
    this.productCode,
    this.materialId,
    required this.itemName,
    required this.quantityReturned,
    required this.pricePerUnitAtReturn,
    required this.totalReturnValue,
    required this.status,
    this.resolutionType,
    this.reason = '',
    required this.returnDate,
  });

  factory SupplierReturn.fromJson(Map<String, dynamic> j) => SupplierReturn(
        id: _i(j['id']),
        supplierId: _i(j['supplierId']),
        originalInvoiceId:
            j['originalInvoiceId'] == null ? null : _i(j['originalInvoiceId']),
        productCode: j['productCode'] == null ? null : _i(j['productCode']),
        materialId: j['materialId'] == null ? null : _i(j['materialId']),
        itemName: (j['itemName'] ?? '').toString(),
        quantityReturned: _d(j['quantityReturned']),
        pricePerUnitAtReturn: _d(j['pricePerUnitAtReturn']),
        totalReturnValue: _d(j['totalReturnValue']),
        status: (j['status'] ?? 'PENDING').toString(),
        resolutionType: j['resolutionType']?.toString(),
        reason: (j['reason'] ?? '').toString(),
        returnDate:
            DateTime.tryParse((j['returnDate'] ?? '').toString())?.toLocal() ??
                DateTime.now(),
      );
}

class Warehouse {
  final int id;
  final String name;
  final String location;
  final bool isDefault;
  final int totalStock;
  final int productsCount;

  Warehouse({
    required this.id,
    required this.name,
    this.location = '',
    this.isDefault = false,
    this.totalStock = 0,
    this.productsCount = 0,
  });

  factory Warehouse.fromJson(Map<String, dynamic> j) => Warehouse(
        id: _i(j['id']),
        name: (j['name'] ?? '').toString(),
        location: (j['location'] ?? '').toString(),
        isDefault: j['isDefault'] == true || j['is_default'] == true,
        totalStock: _i(j['totalStock']),
        productsCount: _i(j['productsCount']),
      );
}

class WarehouseStockItem {
  final int warehouseId;
  final String warehouseName;
  final int productCode;
  final String productName;
  final String category;
  final double price;
  final int quantity;
  final int pendingReturns;
  final int waitingSupplierReturns;
  final int rejectedSupplierReturns;

  WarehouseStockItem({
    required this.warehouseId,
    this.warehouseName = '',
    required this.productCode,
    required this.productName,
    this.category = '',
    this.price = 0,
    this.quantity = 0,
    this.pendingReturns = 0,
    this.waitingSupplierReturns = 0,
    this.rejectedSupplierReturns = 0,
  });

  factory WarehouseStockItem.fromJson(Map<String, dynamic> j) =>
      WarehouseStockItem(
        warehouseId: _i(j['warehouseId']),
        warehouseName: (j['warehouseName'] ?? '').toString(),
        productCode: _i(j['productCode']),
        productName: (j['productName'] ?? '').toString(),
        category: (j['category'] ?? '').toString(),
        price: _d(j['price']),
        quantity: _i(j['quantity']),
        pendingReturns: _i(j['pendingReturns']),
        waitingSupplierReturns: _i(j['waitingSupplierReturns']),
        rejectedSupplierReturns: _i(j['rejectedSupplierReturns']),
      );
}

class Trader {
  final int id;
  final String name;
  final String phone;
  final String address;
  final String notes;
  final int transactionsCount;
  final double totalDue;
  final double totalPaid;
  final double totalRemaining;

  Trader({
    required this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.notes = '',
    this.transactionsCount = 0,
    this.totalDue = 0,
    this.totalPaid = 0,
    this.totalRemaining = 0,
  });

  factory Trader.fromJson(Map<String, dynamic> j) => Trader(
        id: _i(j['id']),
        name: (j['name'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        address: (j['address'] ?? '').toString(),
        notes: (j['notes'] ?? '').toString(),
        transactionsCount: _i(j['transactionsCount']),
        totalDue: _d(j['totalDue']),
        totalPaid: _d(j['totalPaid']),
        totalRemaining: _d(j['totalRemaining']),
      );
}

class TraderTransactionItem {
  final int id;
  final int productCode;
  final String productName;
  final int quantity;
  final int quantityReturned;
  final double pricePerUnit;
  final String priceType;
  final double itemDiscount;

  TraderTransactionItem({
    required this.id,
    required this.productCode,
    required this.productName,
    required this.quantity,
    this.quantityReturned = 0,
    required this.pricePerUnit,
    this.priceType = 'WHOLESALE',
    this.itemDiscount = 0,
  });

  factory TraderTransactionItem.fromJson(Map<String, dynamic> j) =>
      TraderTransactionItem(
        id: _i(j['id']),
        productCode: _i(j['productCode']),
        productName: (j['productName'] ?? '').toString(),
        quantity: _i(j['quantity']),
        quantityReturned: _i(j['quantityReturned']),
        pricePerUnit: _d(j['pricePerUnit']),
        priceType: (j['priceType'] ?? 'WHOLESALE').toString(),
        itemDiscount: _d(j['itemDiscount']),
      );
}

class TraderTransaction {
  final int id;
  final int traderId;
  final String traderName;
  final DateTime transactionDate;
  final String dueDate;
  final double amountDue;
  final double amountPaid;
  final double remainingAmount;
  final double discount;
  final bool isPaid;
  final String salespersonName;
  final List<TraderTransactionItem> items;

  TraderTransaction({
    required this.id,
    required this.traderId,
    this.traderName = '',
    required this.transactionDate,
    this.dueDate = '',
    required this.amountDue,
    required this.amountPaid,
    required this.remainingAmount,
    this.discount = 0,
    required this.isPaid,
    this.salespersonName = '',
    this.items = const [],
  });

  factory TraderTransaction.fromJson(Map<String, dynamic> j) =>
      TraderTransaction(
        id: _i(j['id']),
        traderId: _i(j['traderId']),
        traderName: (j['traderName'] ?? '').toString(),
        transactionDate:
            DateTime.tryParse((j['transactionDate'] ?? '').toString())
                    ?.toLocal() ??
                DateTime.now(),
        dueDate: (j['dueDate'] ?? '').toString(),
        amountDue: _d(j['amountDue']),
        amountPaid: _d(j['amountPaid']),
        remainingAmount: _d(j['remainingAmount']),
        discount: _d(j['discount']),
        isPaid: j['isPaid'] == true,
        salespersonName: (j['salespersonName'] ?? '').toString(),
        items: ((j['items'] ?? []) as List)
            .map((e) => TraderTransactionItem.fromJson(
                Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class ReturnedItem {
  final int id;
  final String sourceType;
  final int? productCode;
  final String productName;
  final int quantity;
  final int originalQuantity;
  final String? destination;
  final bool processed;
  final String reason;
  final DateTime createdAt;

  ReturnedItem({
    required this.id,
    required this.sourceType,
    this.productCode,
    required this.productName,
    required this.quantity,
    required this.originalQuantity,
    this.destination,
    required this.processed,
    this.reason = '',
    required this.createdAt,
  });

  factory ReturnedItem.fromJson(Map<String, dynamic> j) => ReturnedItem(
        id: _i(j['id']),
        sourceType: (j['sourceType'] ?? 'customer').toString(),
        productCode: j['productCode'] == null ? null : _i(j['productCode']),
        productName: (j['productName'] ?? '').toString(),
        quantity: _i(j['quantity']),
        originalQuantity: _i(j['originalQuantity']),
        destination: j['destination']?.toString(),
        processed: j['processed'] == true,
        reason: (j['reason'] ?? '').toString(),
        createdAt:
            DateTime.tryParse((j['createdAt'] ?? '').toString())?.toLocal() ??
                DateTime.now(),
      );
}

class DashboardTodayStats {
  final int invoicesCount;
  final double todaySales;
  final double todayProfit;
  final int returnsCount;
  final double returnsAmount;
  final int deferredOrdersCount;
  final double customerReceivables;
  final double traderReceivables;
  final double supplierPayables;
  final int lowStockMaterialsCount;
  final int lowStockProductsCount;
  final int unprocessedReturnsCount;

  DashboardTodayStats({
    this.invoicesCount = 0,
    this.todaySales = 0,
    this.todayProfit = 0,
    this.returnsCount = 0,
    this.returnsAmount = 0,
    this.deferredOrdersCount = 0,
    this.customerReceivables = 0,
    this.traderReceivables = 0,
    this.supplierPayables = 0,
    this.lowStockMaterialsCount = 0,
    this.lowStockProductsCount = 0,
    this.unprocessedReturnsCount = 0,
  });

  factory DashboardTodayStats.fromJson(Map<String, dynamic> j) =>
      DashboardTodayStats(
        invoicesCount: _i(j['invoicesCount']),
        todaySales: _d(j['todaySales']),
        todayProfit: _d(j['todayProfit']),
        returnsCount: _i(j['returnsCount']),
        returnsAmount: _d(j['returnsAmount']),
        deferredOrdersCount: _i(j['deferredOrdersCount']),
        customerReceivables: _d(j['customerReceivables']),
        traderReceivables: _d(j['traderReceivables']),
        supplierPayables: _d(j['supplierPayables']),
        lowStockMaterialsCount: _i(j['lowStockMaterialsCount']),
        lowStockProductsCount: _i(j['lowStockProductsCount']),
        unprocessedReturnsCount: _i(j['unprocessedReturnsCount']),
      );
}
