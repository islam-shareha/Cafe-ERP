import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

class DashboardView extends StatefulWidget {
  final ValueChanged<String>? onNavigate;
  const DashboardView({super.key, this.onNavigate});

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      await context.read<CafeState>().loadDashboardStats();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final cafe = context.watch<CafeState>();
    final auth = context.watch<AuthState>();
    final s = cafe.dashboardStats ?? DashboardTodayStats();

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('لوحة التحكم اليومية', 'Daily Dashboard'),
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 24, fontWeight: FontWeight.w700, color: c.onSurface),
                  ),
                  Text(
                    context.tr('ملخص المبيعات والذمم وتنبيهات المخزون والمرتجعات لليوم', 'Today\'s sales, receivables, inventory alerts, and returns'),
                    style: TextStyle(fontFamily: 'Tajawal', color: c.onSurfaceVariant, fontSize: 13),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _loading ? null : _refresh,
                icon: _loading
                    ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: c.onPrimary))
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text(context.tr('تحديث', 'Refresh')),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _kpiCard(context, context.tr('مبيعات اليوم', 'Today Sales'), money(s.todaySales), Icons.point_of_sale_rounded, c.success, subtitle: '${s.invoicesCount} ${context.tr('فاتورة', 'invoices')}'),
              if (auth.hasPermission('canViewReports'))
                _kpiCard(context, context.tr('أرباح اليوم', 'Today Profit'), money(s.todayProfit), Icons.trending_up_rounded, c.primary, subtitle: context.tr('صافي الربح التقديري', 'Estimated net profit')),
              _kpiCard(context, context.tr('مرتجعات اليوم', 'Today Returns'), money(s.returnsAmount), Icons.assignment_return_rounded, c.error, subtitle: '${s.returnsCount} ${context.tr('عملية مرتجع', 'returns')}'),
              _kpiCard(context, context.tr('ديون العملاء (الآجل)', 'Customer Receivables'), money(s.customerReceivables), Icons.receipt_long_rounded, c.warning, subtitle: '${s.deferredOrdersCount} ${context.tr('فاتورة غير مسددة', 'unpaid')}'),
              if (auth.hasPermission('canViewTradersAndSuppliers')) ...[
                _kpiCard(context, context.tr('مستحقات التجار لنا', 'Trader Receivables'), money(s.traderReceivables), Icons.storefront_rounded, c.info),
                _kpiCard(context, context.tr('مستحقات الموردين علينا', 'Supplier Payables'), money(s.supplierPayables), Icons.local_shipping_rounded, c.secondary),
              ],
            ],
          ),
          const SizedBox(height: 18),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('التنبيهات السريعة', 'Quick Alerts'), style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w700, color: c.onSurface)),
                const SizedBox(height: 10),
                _alertTile(
                  context,
                  icon: Icons.warning_amber_rounded,
                  color: s.lowStockProductsCount > 0 ? c.error : c.success,
                  title: context.tr('أصناف منخفضة المخزون', 'Low stock products'),
                  value: '${s.lowStockProductsCount} ${context.tr('صنف', 'items')}',
                  onTap: widget.onNavigate == null ? null : () => widget.onNavigate!('products'),
                ),
                Divider(height: 16, color: c.outlineVariant),
                _alertTile(
                  context,
                  icon: Icons.inventory_2_outlined,
                  color: s.lowStockMaterialsCount > 0 ? c.warning : c.success,
                  title: context.tr('مواد خام وصلت لحد التنبيه', 'Low stock raw materials'),
                  value: '${s.lowStockMaterialsCount} ${context.tr('مادة', 'materials')}',
                  onTap: widget.onNavigate == null ? null : () => widget.onNavigate!('warehouse'),
                ),
                Divider(height: 16, color: c.outlineVariant),
                _alertTile(
                  context,
                  icon: Icons.replay_circle_filled_outlined,
                  color: s.unprocessedReturnsCount > 0 ? c.error : c.success,
                  title: context.tr('مرتجعات بانتظار الفرز', 'Pending return items'),
                  value: '${s.unprocessedReturnsCount} ${context.tr('عنصر', 'items')}',
                  onTap: widget.onNavigate == null ? null : () => widget.onNavigate!('returned_items'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (widget.onNavigate != null)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('اختصارات سريعة', 'Quick Shortcuts'), style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w700, color: c.onSurface)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _quickBtn(context.tr('نقطة البيع (POS)', 'Cashier POS'), Icons.point_of_sale_rounded, () => widget.onNavigate!('pos')),
                      _quickBtn(context.tr('الفواتير والآجل', 'Invoices'), Icons.receipt_long_rounded, () => widget.onNavigate!('history')),
                      if (auth.hasPermission('canManageWarehouses'))
                        _quickBtn(context.tr('المخازن والتحويلات', 'Warehouses'), Icons.warehouse_rounded, () => widget.onNavigate!('warehouses')),
                      if (auth.hasPermission('canProcessReturns'))
                        _quickBtn(context.tr('فرز المرتجعات', 'Returns'), Icons.assignment_return_rounded, () => widget.onNavigate!('returned_items')),
                      if (auth.hasPermission('canManageBudget'))
                        _quickBtn(context.tr('الخزينة والمصروفات', 'Treasury'), Icons.account_balance_wallet_rounded, () => widget.onNavigate!('finance')),
                      if (auth.hasPermission('canViewTradersAndSuppliers') || auth.hasPermission('canViewPurchases'))
                        _quickBtn(context.tr('الموردين والمشتريات', 'Suppliers'), Icons.local_shipping_rounded, () => widget.onNavigate!('suppliers')),
                      if (auth.hasPermission('canViewTradersAndSuppliers'))
                        _quickBtn(context.tr('التجار والبيع بالجملة', 'Traders'), Icons.storefront_rounded, () => widget.onNavigate!('traders')),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _kpiCard(BuildContext context, String title, String value, IconData icon, Color color, {String? subtitle}) {
    final c = context.colors;
    return SizedBox(
      width: 245,
      child: Panel(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: c.onSurfaceVariant, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(value, style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w700, color: color)),
                  if (subtitle != null) Text(subtitle, style: TextStyle(fontSize: 11, color: c.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _alertTile(BuildContext context, {required IconData icon, required Color color, required String title, required String value, VoidCallback? onTap}) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: c.onSurface))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999)),
              child: Text(value, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 6),
              Icon(Icons.chevron_left_rounded, color: c.onSurfaceVariant),
            ],
          ],
        ),
      ),
    );
  }

  Widget _quickBtn(String label, IconData icon, VoidCallback onTap) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 17),
      label: Text(label),
    );
  }
}
