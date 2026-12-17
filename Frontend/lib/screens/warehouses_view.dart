import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

class WarehousesView extends StatefulWidget {
  const WarehousesView({super.key});

  @override
  State<WarehousesView> createState() => _WarehousesViewState();
}

class _WarehousesViewState extends State<WarehousesView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  int? _selectedWarehouseId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cafe = context.read<CafeState>();
    await Future.wait([cafe.loadWarehouses(), cafe.loadWarehouseStock(warehouseId: _selectedWarehouseId), cafe.loadProducts()]);
    if (cafe.warehouses.isNotEmpty) {
      await cafe.loadWarehouseUnsellable(_selectedWarehouseId ?? cafe.warehouses.first.id);
    }
  }

  Future<void> _warehouseDialog([Warehouse? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final loc = TextEditingController(text: existing?.location ?? '');
    bool isDefault = existing?.isDefault ?? false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existing == null ? 'إنشاء مخزن جديد' : 'تعديل المخزن'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المخزن *')),
                const SizedBox(height: 8),
                TextField(controller: loc, decoration: const InputDecoration(labelText: 'الموقع / العنوان')),
                SwitchListTile(
                  value: isDefault,
                  onChanged: (v) => setD(() => isDefault = v),
                  title: const Text('تعيين كمخزن رئيسي افتراضي'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    final n = name.text.trim();
    final l = loc.text.trim();
    name.dispose();
    loc.dispose();
    if (ok == true && n.isNotEmpty && mounted) {
      await guarded(
        context,
        () => existing == null
            ? context.read<CafeState>().createWarehouse(name: n, location: l, isDefault: isDefault)
            : context.read<CafeState>().updateWarehouse(existing.id, name: n, location: l, isDefault: isDefault),
        success: 'تم حفظ المخزن',
      );
    }
  }

  Future<void> _transferDialog() async {
    final cafe = context.read<CafeState>();
    if (cafe.warehouses.length < 2 || cafe.products.isEmpty) {
      showErrorDialog(context, 'تحتاج إلى مخزنين على الأقل ومنتجات لإجراء التحويل');
      return;
    }
    int fromId = cafe.warehouses.first.id;
    int toId = cafe.warehouses[1].id;
    int productCode = cafe.products.first.id;
    final qtyCtrl = TextEditingController(text: '1');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('تحويل كمية بين المخازن'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  value: fromId,
                  decoration: const InputDecoration(labelText: 'من مخزن'),
                  items: [for (final w in cafe.warehouses) DropdownMenuItem(value: w.id, child: Text(w.name))],
                  onChanged: (v) => setD(() => fromId = v ?? fromId),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: toId,
                  decoration: const InputDecoration(labelText: 'إلى مخزن'),
                  items: [for (final w in cafe.warehouses) DropdownMenuItem(value: w.id, child: Text(w.name))],
                  onChanged: (v) => setD(() => toId = v ?? toId),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: productCode,
                  decoration: const InputDecoration(labelText: 'الصنف'),
                  items: [for (final p in cafe.products) DropdownMenuItem(value: p.id, child: Text(p.name))],
                  onChanged: (v) => setD(() => productCode = v ?? productCode),
                ),
                const SizedBox(height: 8),
                TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية المحولة')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تنفيذ التحويل')),
          ],
        ),
      ),
    );
    final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
    qtyCtrl.dispose();
    if (ok == true && qty > 0 && mounted) {
      await guarded(
        context,
        () => cafe.transferWarehouseStock(fromWarehouseId: fromId, toWarehouseId: toId, productCode: productCode, quantity: qty),
        success: 'تم تحويل الكمية بين المخازن بنجاح',
      );
    }
  }

  Future<void> _addStockDialog() async {
    final cafe = context.read<CafeState>();
    if (cafe.warehouses.isEmpty || cafe.products.isEmpty) return;
    int warehouseId = _selectedWarehouseId ?? cafe.warehouses.first.id;
    int productCode = cafe.products.first.id;
    final qtyCtrl = TextEditingController(text: '10');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('توريد كمية لمخزن محدد'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  value: warehouseId,
                  decoration: const InputDecoration(labelText: 'المخزن'),
                  items: [for (final w in cafe.warehouses) DropdownMenuItem(value: w.id, child: Text(w.name))],
                  onChanged: (v) => setD(() => warehouseId = v ?? warehouseId),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: productCode,
                  decoration: const InputDecoration(labelText: 'الصنف'),
                  items: [for (final p in cafe.products) DropdownMenuItem(value: p.id, child: Text(p.name))],
                  onChanged: (v) => setD(() => productCode = v ?? productCode),
                ),
                const SizedBox(height: 8),
                TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية المضافة')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة للمخزن')),
          ],
        ),
      ),
    );
    final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
    qtyCtrl.dispose();
    if (ok == true && qty > 0 && mounted) {
      await guarded(context, () => cafe.addStockToWarehouse(warehouseId, productCode: productCode, quantity: qty), success: 'تمت إضافة الكمية للمخزن');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final cafe = context.watch<CafeState>();
    final cardBg = isDark ? c.surfaceContainer : c.surfaceContainerLowest;

    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Text('إدارة المخازن المتعددة والتحويلات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: c.onSurface)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(onPressed: _addStockDialog, icon: const Icon(Icons.add_box_outlined, size: 17), label: const Text('توريد لمخزن')),
                OutlinedButton.icon(onPressed: _transferDialog, icon: const Icon(Icons.swap_horiz_rounded, size: 17), label: const Text('تحويل بين مخزنين')),
                ElevatedButton.icon(onPressed: () => _warehouseDialog(), icon: const Icon(Icons.add_business_rounded, size: 17), label: const Text('مخزن جديد')),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cafe.warehouses.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              if (i == 0) {
                final sel = _selectedWarehouseId == null;
                return InkWell(
                  onTap: () {
                    setState(() => _selectedWarehouseId = null);
                    cafe.loadWarehouseStock();
                  },
                  child: Container(
                    width: 175,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: sel ? c.primary : cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: sel ? c.primary : c.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('كل المخازن', style: TextStyle(fontWeight: FontWeight.bold, color: sel ? c.onPrimary : c.onSurface)),
                        const SizedBox(height: 4),
                        Text('${cafe.warehouses.length} مخزن نشط', style: TextStyle(fontSize: 12, color: sel ? c.onPrimary.withValues(alpha: 0.8) : c.onSurfaceVariant)),
                      ],
                    ),
                  ),
                );
              }
              final w = cafe.warehouses[i - 1];
              final sel = _selectedWarehouseId == w.id;
              return InkWell(
                onTap: () {
                  setState(() => _selectedWarehouseId = w.id);
                  cafe.loadWarehouseStock(warehouseId: w.id);
                  cafe.loadWarehouseUnsellable(w.id);
                },
                child: Container(
                  width: 225,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: sel ? c.primary : cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: sel ? c.primary : c.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${w.name}${w.isDefault ? " ★" : ""}', style: TextStyle(fontWeight: FontWeight.bold, color: sel ? c.onPrimary : c.onSurface), overflow: TextOverflow.ellipsis),
                            Text('الرصيد: ${w.totalStock} قطعة • ${w.productsCount} صنف', style: TextStyle(fontSize: 12, color: sel ? c.onPrimary.withValues(alpha: 0.8) : c.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.edit_outlined, size: 18, color: sel ? c.onPrimary : c.onSurfaceVariant),
                        onPressed: () => _warehouseDialog(w),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        TabBar(
          controller: _tabs,
          labelColor: c.primary,
          unselectedLabelColor: c.onSurfaceVariant,
          indicatorColor: c.primary,
          tabs: [
            Tab(text: 'الأرصدة المتاحة (${cafe.warehouseStock.length})'),
            Tab(text: 'مرتجعات غير صالحة للبيع (${cafe.unsellableStock.length})'),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [_stockList(cafe.warehouseStock, false), _stockList(cafe.unsellableStock, true)],
          ),
        ),
      ],
    );
  }

  Widget _stockList(List<WarehouseStockItem> list, bool unsellable) {
    final c = context.colors;
    if (list.isEmpty) {
      return Center(child: Text(unsellable ? 'لا توجد مرتجعات غير صالحة للبيع في هذا المخزن' : 'لا توجد أرصدة مسجلة', style: TextStyle(color: c.onSurfaceVariant)));
    }
    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final s = list[i];
        return Panel(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${s.productName} (#${s.productCode})', style: TextStyle(fontWeight: FontWeight.bold, color: c.onSurface)),
                    Text('${s.warehouseName} • ${catLabel(s.category)}', style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                  ],
                ),
              ),
              if (!unsellable)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(999)),
                  child: Text('الكمية: ${s.quantity}', style: TextStyle(fontWeight: FontWeight.bold, color: c.primary)),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('بانتظار الفرز: ${s.pendingReturns}', style: TextStyle(fontSize: 12, color: c.error)),
                    Text('بانتظار المورد: ${s.waitingSupplierReturns} | مرفوضة: ${s.rejectedSupplierReturns}', style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}
