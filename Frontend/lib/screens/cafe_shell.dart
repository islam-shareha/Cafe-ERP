import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../services/api.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/kitchen_settings_card.dart';
import '../widgets/uiverse_alert_card.dart';
import 'dashboard_view.dart';
import 'finance_view.dart';
import 'history_view.dart';
import 'kitchen_view.dart';
import 'pos_view.dart';
import 'products_view.dart';
import 'reports_view.dart';
import 'reservations_view.dart';
import 'returned_items_view.dart';
import 'suppliers_view.dart';
import 'tables_view.dart';
import 'traders_view.dart';
import 'warehouse_view.dart';
import 'warehouses_view.dart';

class CafeShell extends StatefulWidget {
  const CafeShell({super.key});
  @override
  State<CafeShell> createState() => _CafeShellState();
}

class _NavItem {
  final int index;
  final String ar;
  final String en;
  final IconData icon;
  final bool primary;
  const _NavItem(this.index, this.ar, this.en, this.icon, {this.primary = false});
}

class _CafeShellState extends State<CafeShell> {
  int _index = 0;
  int _pendingReservations = 0;
  bool _dismissedAlert = false;
  Timer? _resPollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CafeState>().bootstrap();
      _checkPendingReservations();
      _resPollTimer = Timer.periodic(
        const Duration(seconds: 8),
        (_) => _checkPendingReservations(),
      );
    });
  }

  @override
  void dispose() {
    _resPollTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkPendingReservations() async {
    try {
      final data = await Api.instance.get('/api/admin/reservations?status=pending');
      final list = (data is Map && data['reservations'] is List) ? data['reservations'] as List : [];
      if (!mounted) return;
      final newCount = list.length;
      setState(() {
        if (newCount > _pendingReservations) _dismissedAlert = false;
        _pendingReservations = newCount;
      });
    } catch (_) {}
  }

  void _navigateKey(String key) {
    const map = <String, int>{
      'pos': 0,
      'warehouse': 1,
      'products': 2,
      'history': 3,
      'tables': 4,
      'kitchen': 5,
      'reports': 6,
      'reservations': 7,
      'dashboard': 8,
      'warehouses': 9,
      'returned_items': 10,
      'finance': 11,
      'suppliers': 12,
      'traders': 13,
    };
    final idx = map[key];
    if (idx != null) setState(() => _index = idx);
  }

  Widget _view() {
    switch (_index) {
      case 1:
        return const WarehouseView();
      case 2:
        return const ProductsView();
      case 3:
        return const HistoryView();
      case 4:
        return const TablesView();
      case 5:
        return const KitchenView();
      case 6:
        return const ReportsView();
      case 7:
        return ReservationsView(onChanged: _checkPendingReservations);
      case 8:
        return DashboardView(onNavigate: _navigateKey);
      case 9:
        return const WarehousesView();
      case 10:
        return const ReturnedItemsView();
      case 11:
        return const FinanceView();
      case 12:
        return const SuppliersView();
      case 13:
        return const TradersView();
      default:
        return const PosView();
    }
  }

  Future<void> _logout() async {
    context.read<CafeState>().reset();
    await context.read<AuthState>().logout();
  }

  List<_NavItem> _navItems(AuthState auth, CafeState cafe) {
    return <_NavItem>[
      const _NavItem(8, 'لوحة التحكم', 'Dashboard', Icons.dashboard_rounded, primary: true),
      const _NavItem(0, 'الكاشير POS', 'Cashier POS', Icons.point_of_sale_rounded, primary: true),
      const _NavItem(1, 'المواد الخام', 'Raw Materials', Icons.inventory_2_rounded, primary: true),
      if (auth.hasPermission('canManageWarehouses'))
        const _NavItem(9, 'المخازن', 'Warehouses', Icons.store_rounded, primary: true),
      const _NavItem(3, 'الفواتير', 'Invoices', Icons.receipt_long_rounded, primary: true),
      if (auth.hasPermission('canManageBudget'))
        const _NavItem(11, 'الخزينة', 'Treasury', Icons.account_balance_rounded, primary: true),
      const _NavItem(2, 'المنتجات', 'Products', Icons.local_cafe_rounded),
      const _NavItem(4, 'الطاولات', 'Tables', Icons.table_restaurant_rounded),
      if (auth.isAdmin || cafe.kitchenScreenEnabled)
        const _NavItem(5, 'بار التحضير', 'Kitchen Bar', Icons.coffee_maker_rounded),
      const _NavItem(7, 'الحجوزات', 'Reservations', Icons.event_available_rounded),
      if (auth.hasPermission('canProcessReturns'))
        const _NavItem(10, 'المرتجعات', 'Returns', Icons.undo_rounded),
      if (auth.hasPermission('canViewTradersAndSuppliers') || auth.hasPermission('canViewPurchases'))
        const _NavItem(12, 'الموردين', 'Suppliers', Icons.local_shipping_rounded),
      if (auth.hasPermission('canViewTradersAndSuppliers'))
        const _NavItem(13, 'التجار', 'Traders', Icons.storefront_rounded),
      if (auth.hasPermission('canViewReports'))
        const _NavItem(6, 'التقارير', 'Reports', Icons.analytics_rounded, primary: true),
    ];
  }

  String _initials(String? username) {
    final u = (username ?? 'U').trim();
    if (u.isEmpty) return 'U';
    return u.length >= 2 ? u.substring(0, 2).toUpperCase() : u.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final auth = context.watch<AuthState>();
    final cafe = context.watch<CafeState>();
    final wide = MediaQuery.sizeOf(context).width >= 980;
    final items = _navItems(auth, cafe);
    final primaryItems = items.where((e) => e.primary).toList();
    final secondaryItems = items.where((e) => !e.primary).toList();
    final currentItem = items.firstWhere((e) => e.index == _index, orElse: () => items.first);
    final shift = cafe.shift;

    Widget navPill(_NavItem it, {bool selected = false}) {
      return Material(
        color: selected ? c.primary : Colors.transparent,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => setState(() => _index = it.index),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              context.tr(it.ar, it.en),
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected ? c.onPrimary : c.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    Widget moreMenu() {
      final hasMoreSelected = secondaryItems.any((e) => e.index == _index);
      return PopupMenuButton<String>(
        tooltip: context.tr('المزيد من الأقسام', 'More modules'),
        onSelected: (val) {
          if (val.startsWith('idx:')) {
            final idx = int.tryParse(val.substring(4));
            if (idx != null) setState(() => _index = idx);
          } else if (val == 'super_admin') {
            context.push('/super-admin');
          } else if (val == 'tenants') {
            context.push('/tenants');
          } else if (val == 'staff') {
            context.push('/staff');
          } else if (val == 'feedback') {
            context.push('/feedback');
          } else if (val == 'users') {
            context.push('/users');
          } else if (val == 'kitchen_settings') {
            showKitchenSettingsDialog(context);
          }
        },
        itemBuilder: (ctx) => [
          for (final it in secondaryItems)
            PopupMenuItem<String>(
              value: 'idx:${it.index}',
              child: Row(
                children: [
                  Icon(it.icon, size: 18, color: _index == it.index ? c.primary : c.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Text(
                    context.tr(it.ar, it.en),
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: _index == it.index ? FontWeight.w700 : FontWeight.w600,
                      color: _index == it.index ? c.primary : c.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          if (auth.isAdmin || auth.isSuperAdmin || auth.hasPermission('canManagePayroll'))
            const PopupMenuDivider(),
          if (auth.isAdmin)
            PopupMenuItem<String>(
              value: 'feedback',
              child: Row(children: [
                Icon(Icons.rate_review_outlined, size: 18, color: c.secondary),
                const SizedBox(width: 8),
                Text(context.tr('آراء العملاء و QR المنيو', 'Customer Reviews & QR')),
              ]),
            ),
          if (auth.isAdmin || auth.hasPermission('canManagePayroll'))
            PopupMenuItem<String>(
              value: 'staff',
              child: Row(children: [
                Icon(Icons.badge_outlined, size: 18, color: c.onSurfaceVariant),
                const SizedBox(width: 8),
                Text(context.tr('شؤون الموظفين والرواتب', 'Staff & Payroll')),
              ]),
            ),
          if (auth.isAdmin) ...[
            PopupMenuItem<String>(
              value: 'kitchen_settings',
              child: Row(children: [
                Icon(Icons.kitchen_rounded, size: 18, color: c.primary),
                const SizedBox(width: 8),
                Text(context.tr('إعدادات المطبخ (شاشة / طباعة)', 'Kitchen Mode (Screen / Printer)')),
              ]),
            ),
            PopupMenuItem<String>(
              value: 'users',
              child: Row(children: [
                Icon(Icons.people_outline_rounded, size: 18, color: c.onSurfaceVariant),
                const SizedBox(width: 8),
                Text(context.tr('إدارة المستخدمين والكاشير', 'Users & Cashiers')),
              ]),
            ),
          ],
          if (auth.isSuperAdmin) ...[
            PopupMenuItem<String>(
              value: 'tenants',
              child: Row(children: [
                Icon(Icons.hub_outlined, size: 18, color: c.primary),
                const SizedBox(width: 8),
                Text(context.tr('إدارة الفروع (Multi-Tenant)', 'Branches (Multi-Tenant)')),
              ]),
            ),
            PopupMenuItem<String>(
              value: 'super_admin',
              child: Row(children: [
                Icon(Icons.shield_outlined, size: 18, color: c.primary),
                const SizedBox(width: 8),
                Text(context.tr('لوحة السوبر أدمن', 'Super Admin Console')),
              ]),
            ),
          ],
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: hasMoreSelected ? c.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                hasMoreSelected
                    ? context.tr(currentItem.ar, currentItem.en)
                    : context.tr('المزيد', 'More'),
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: hasMoreSelected ? c.onPrimary : c.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: hasMoreSelected ? c.onPrimary : c.onSurfaceVariant,
              ),
            ],
          ),
        ),
      );
    }

    Widget shiftStatusPill() {
      final active = shift != null;
      final label = active
          ? '${shift.shiftType == 'morning' ? context.tr('صباحي', 'Morning') : context.tr('مسائي', 'Evening')} • ${shift.orderCounter} ${context.tr('فواتير', 'Inv')}'
          : context.tr('لا يوجد شيفت', 'No Shift');
      return Tooltip(
        message: active
            ? '${context.tr('الموظف', 'Staff')}: ${shift.employeeName}'
            : context.tr('اضغط لبدء شيفت جديد', 'Click to start a shift'),
        child: InkWell(
          onTap: () => showShiftDialog(context),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: c.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: active ? c.outlineVariant : c.error.withValues(alpha: 0.6)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: active ? c.success : c.error,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: active ? c.onSurface : c.error,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget newShiftButton() => Material(
          color: c.secondary,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => showShiftDialog(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_circle_outline_rounded, size: 16, color: c.onSecondary),
                  const SizedBox(width: 6),
                  Text(
                    context.tr('شيفت جديد', 'New Shift'),
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: c.onSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    Widget userAvatarMenu() {
      return PopupMenuButton<String>(
        tooltip: '${auth.username ?? ''} (${auth.role})',
        onSelected: (val) {
          if (val == 'add_cashier') showAddCashierDialog(context);
          if (val == 'edit_menu') openMenuManagerDialog(context);
          if (val == 'contact_phone') showContactPhoneDialog(context);
          if (val == 'logout') _logout();
        },
        itemBuilder: (ctx) => [
          PopupMenuItem<String>(
            enabled: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(auth.username ?? '', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, color: c.onSurface)),
                Text(
                  auth.isSuperAdmin
                      ? context.tr('سوبر أدمن', 'Super Admin')
                      : (auth.isAdmin ? context.tr('أدمن فرع', 'Branch Admin') : context.tr('كاشير', 'Cashier')),
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: c.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(),
          if (auth.isAdmin) ...[
            PopupMenuItem<String>(
              value: 'add_cashier',
              child: Row(children: [
                Icon(Icons.person_add_alt_1_rounded, size: 18, color: c.primary),
                const SizedBox(width: 8),
                Text(context.tr('إضافة كاشير', 'Add Cashier')),
              ]),
            ),
            PopupMenuItem<String>(
              value: 'edit_menu',
              child: Row(children: [
                Icon(Icons.edit_note_rounded, size: 18, color: c.secondary),
                const SizedBox(width: 8),
                Text(context.tr('تعديل المنيو', 'Edit Menu')),
              ]),
            ),
            PopupMenuItem<String>(
              value: 'contact_phone',
              child: Row(children: [
                Icon(Icons.phone_in_talk_rounded, size: 18, color: c.success),
                const SizedBox(width: 8),
                Text(context.tr('رقم اتصل بنا', 'Contact Phone')),
              ]),
            ),
            const PopupMenuDivider(),
          ],
          PopupMenuItem<String>(
            value: 'logout',
            child: Row(children: [
              Icon(Icons.logout_rounded, size: 18, color: c.error),
              const SizedBox(width: 8),
              Text(context.tr('تسجيل الخروج', 'Sign Out'), style: TextStyle(color: c.error)),
            ]),
          ),
        ],
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: c.primaryContainer,
            shape: BoxShape.circle,
            border: Border.all(color: c.outlineVariant),
          ),
          alignment: Alignment.center,
          child: Text(
            _initials(auth.username),
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: c.onPrimaryContainer,
            ),
          ),
        ),
      );
    }

    Widget branchSelector() {
      if (auth.isSuperAdmin && auth.tenants.isNotEmpty) {
        return DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            isDense: true,
            value: auth.tenantId,
            dropdownColor: c.surfaceContainer,
            icon: Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: c.onSurfaceVariant),
            style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w600, color: c.onSurfaceVariant),
            items: auth.tenants
                .map((t) => DropdownMenuItem(value: t.id, child: Text(t.name)))
                .toList(),
            onChanged: (v) async {
              if (v != null && v != auth.tenantId) {
                final target = auth.tenants.firstWhere((e) => e.id == v);
                await auth.switchTenant(target);
                if (context.mounted) await context.read<CafeState>().bootstrap();
              }
            },
          ),
        );
      }
      return Text(
        auth.tenantName ?? context.tr('الفرع الرئيسي', 'Main Branch'),
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: c.onSurfaceVariant,
        ),
      );
    }

    Widget topCommandShell(BuildContext scaffoldContext) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: c.surfaceContainerLow,
          border: Border(bottom: BorderSide(color: c.outlineVariant)),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                if (!wide)
                  IconButton(
                    icon: Icon(Icons.menu_rounded, color: c.onSurface),
                    onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
                    tooltip: context.tr('القائمة', 'Menu'),
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: c.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.coffee_rounded, size: 20, color: c.onPrimary),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'ASCS Cafe',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: c.primary,
                          ),
                        ),
                        branchSelector(),
                      ],
                    ),
                  ],
                ),
                if (wide)
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: c.surfaceContainer,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.outlineVariant),
                    ),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final it in primaryItems) navPill(it, selected: _index == it.index),
                        moreMenu(),
                      ],
                    ),
                  ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                shiftStatusPill(),
                const AppPrefsControls(),
                newShiftButton(),
                userAvatarMenu(),
              ],
            ),
          ],
        ),
      );
    }

    Widget mobileDrawer(BuildContext ctx) {
      return Drawer(
        backgroundColor: c.surfaceContainerLow,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(10)),
                      child: Icon(Icons.coffee_rounded, color: c.onPrimary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ASCS Cafe', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, color: c.primary, fontSize: 16)),
                          Text(auth.username ?? '', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: c.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(8),
                  children: [
                    for (final it in items)
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        selected: _index == it.index,
                        selectedTileColor: c.primary,
                        leading: Icon(it.icon, color: _index == it.index ? c.onPrimary : c.onSurfaceVariant),
                        title: Text(
                          context.tr(it.ar, it.en),
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w600,
                            color: _index == it.index ? c.onPrimary : c.onSurface,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          setState(() => _index = it.index);
                        },
                      ),
                    if (auth.isAdmin) ...[
                      const Divider(),
                      ListTile(
                        leading: Icon(Icons.rate_review_outlined, color: c.secondary),
                        title: Text(context.tr('آراء العملاء و QR', 'Reviews & QR')),
                        onTap: () {
                          Navigator.pop(ctx);
                          context.push('/feedback');
                        },
                      ),
                      ListTile(
                        leading: Icon(Icons.kitchen_rounded, color: c.primary),
                        title: Text(context.tr('إعدادات المطبخ (شاشة / طباعة)', 'Kitchen Mode (Screen / Printer)')),
                        onTap: () {
                          Navigator.pop(ctx);
                          showKitchenSettingsDialog(context);
                        },
                      ),
                      ListTile(
                        leading: Icon(Icons.people_outline_rounded, color: c.onSurfaceVariant),
                        title: Text(context.tr('المستخدمين والكاشير', 'Users & Cashiers')),
                        onTap: () {
                          Navigator.pop(ctx);
                          context.push('/users');
                        },
                      ),
                    ],
                    if (auth.isAdmin || auth.hasPermission('canManagePayroll'))
                      ListTile(
                        leading: Icon(Icons.badge_outlined, color: c.onSurfaceVariant),
                        title: Text(context.tr('شؤون الموظفين', 'Staff & Payroll')),
                        onTap: () {
                          Navigator.pop(ctx);
                          context.push('/staff');
                        },
                      ),
                    if (auth.isSuperAdmin) ...[
                      ListTile(
                        leading: Icon(Icons.hub_outlined, color: c.primary),
                        title: Text(context.tr('إدارة الفروع', 'Branches')),
                        onTap: () {
                          Navigator.pop(ctx);
                          context.push('/tenants');
                        },
                      ),
                      ListTile(
                        leading: Icon(Icons.shield_outlined, color: c.primary),
                        title: Text(context.tr('لوحة السوبر أدمن', 'Super Admin')),
                        onTap: () {
                          Navigator.pop(ctx);
                          context.push('/super-admin');
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.logout_rounded, color: c.error),
                title: Text(context.tr('تسجيل الخروج', 'Sign Out'), style: TextStyle(color: c.error, fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(ctx);
                  _logout();
                },
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.surface,
      drawer: wide ? null : Builder(builder: mobileDrawer),
      body: SafeArea(
        child: Builder(
          builder: (scaffoldContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topCommandShell(scaffoldContext),
              if (_pendingReservations > 0 && !_dismissedAlert && _index != 7)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: UiverseAlertCard(
                    type: UiverseAlertType.info,
                    message: context.tr(
                      'يوجد $_pendingReservations طلب حجز طاولة جديد في انتظار تأكيدك! اضغط هنا للعرض.',
                      'There are $_pendingReservations pending table reservations awaiting confirmation! Tap to view.',
                    ),
                    onTap: () => setState(() => _index = 7),
                    onClose: () => setState(() => _dismissedAlert = true),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: KeyedSubtree(key: ValueKey(_index), child: _view()),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// نافذة إضافة كاشير جديد سريعة للأدمن
Future<void> showAddCashierDialog(BuildContext context) async {
  final c = context.colors;
  final userCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final auth = context.read<AuthState>();

  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          Icon(Icons.person_add_alt_1_rounded, color: c.primary),
          const SizedBox(width: 8),
          Text(context.tr('إضافة كاشير جديد للفرع', 'Add Branch Cashier')),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: c.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(Icons.storefront_rounded, size: 18, color: c.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${context.tr('سيتم تسجيل وتفعيل الكاشير في:', 'Cashier will be activated in:')} ${auth.tenantName ?? context.tr('الفرع الحالي', 'Current Branch')}',
                      style: TextStyle(color: c.onSurface, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            TextField(
              controller: userCtrl,
              decoration: InputDecoration(
                labelText: context.tr('اسم مستخدم الكاشير', 'Cashier Username'),
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: context.tr('كلمة المرور', 'Password'),
                prefixIcon: const Icon(Icons.lock_outline_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: context.tr('رقم الموبايل (اختياري)', 'Phone (optional)'),
                prefixIcon: const Icon(Icons.phone_iphone_rounded),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('إلغاء', 'Cancel'))),
        ElevatedButton(
          onPressed: () async {
            final u = userCtrl.text.trim();
            final p = passCtrl.text;
            if (u.isEmpty || p.isEmpty) {
              return snack(context, context.tr('اسم المستخدم وكلمة المرور مطلوبان للكاشير', 'Username and password are required'), error: true);
            }
            Navigator.pop(ctx);
            await guarded(
              context,
              () => Api.instance.post('/api/cashier/add', {
                'username': u,
                'password': p,
                'phone': phoneCtrl.text.trim(),
              }),
              success: context.tr('تم إضافة وتفعيل الكاشير "$u" بنجاح!', 'Cashier "$u" added and activated!'),
            );
          },
          child: Text(context.tr('حفظ وتفعيل الكاشير', 'Save & Activate')),
        ),
      ],
    ),
  );
}

Future<void> showContactPhoneDialog(BuildContext context) async {
  final c = context.colors;
  final phoneCtrl = TextEditingController();
  try {
    final data = await Api.instance.get('/api/admin/contact');
    if (data is Map && data['phone'] != null) {
      phoneCtrl.text = data['phone'].toString();
    }
  } catch (_) {}

  if (!context.mounted) return;

  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          Icon(Icons.phone_in_talk_rounded, color: c.primary),
          const SizedBox(width: 8),
          Text(context.tr('تعديل رقم "اتصل بنا"', 'Update Contact Phone')),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr(
              'الرقم ده هيظهر للعملاء مباشرة عند الضغط على "اتصل بنا" في QR المنيو.',
              'This number appears to customers when clicking Contact Us in the QR menu.',
            ),
            style: TextStyle(fontSize: 12.5, color: c.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: phoneCtrl,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.right,
            decoration: InputDecoration(
              labelText: context.tr('رقم الموبايل (مثال: 01012345678)', 'Phone Number (e.g. 01012345678)'),
              prefixIcon: const Icon(Icons.phone_iphone_rounded),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('إلغاء', 'Cancel'))),
        ElevatedButton(
          onPressed: () async {
            final phone = phoneCtrl.text.trim();
            if (phone.isEmpty) {
              return snack(context, context.tr('يرجى إدخال رقم الموبايل', 'Please enter a phone number'), error: true);
            }
            Navigator.pop(ctx);
            await guarded(
              context,
              () => Api.instance.put('/api/admin/contact', {'phone': phone}),
              success: context.tr('تم تحديث رقم "اتصل بنا" بنجاح', 'Contact phone updated'),
            );
          },
          child: Text(context.tr('حفظ الرقم', 'Save Phone')),
        ),
      ],
    ),
  );
}
