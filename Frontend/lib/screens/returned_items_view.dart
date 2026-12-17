import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

class ReturnedItemsView extends StatefulWidget {
  const ReturnedItemsView({super.key});

  @override
  State<ReturnedItemsView> createState() => _ReturnedItemsViewState();
}

class _ReturnedItemsViewState extends State<ReturnedItemsView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final cafe = context.read<CafeState>();
      Future.wait([cafe.loadReturnedItems(), cafe.loadSuppliers()]);
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _resellDialog(ReturnedItem item) async {
    final ctrl = TextEditingController(text: '${item.quantity}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('إعادة للمخزون الصالح للبيع: ${item.productName}'),
        content: TextField(controller: ctrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'الكمية (بحد أقصى ${item.quantity})')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد الإرجاع')),
        ],
      ),
    );
    final q = int.tryParse(ctrl.text.trim()) ?? 0;
    ctrl.dispose();
    if (ok == true && q > 0 && mounted) {
      await guarded(context, () => context.read<CafeState>().resellReturnedItem(item.id, q), success: 'تمت إعادة الصنف إلى رصيد البيع');
    }
  }

  Future<void> _returnToSupplierDialog(ReturnedItem item) async {
    final cafe = context.read<CafeState>();
    if (cafe.suppliers.isEmpty) {
      showErrorDialog(context, 'أضف مورداً أولاً من صفحة الموردين');
      return;
    }
    int supplierId = cafe.suppliers.first.id;
    final qtyCtrl = TextEditingController(text: '${item.quantity}');
    final reasonCtrl = TextEditingController(text: item.reason);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('تحويل إلى مرتجع مورد: ${item.productName}'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  value: supplierId,
                  decoration: const InputDecoration(labelText: 'المورد'),
                  items: [for (final s in cafe.suppliers) DropdownMenuItem(value: s.id, child: Text(s.name))],
                  onChanged: (v) => setD(() => supplierId = v ?? supplierId),
                ),
                const SizedBox(height: 8),
                TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'الكمية (بحد أقصى ${item.quantity})')),
                const SizedBox(height: 8),
                TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'سبب الإرجاع للمورد')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إرسال للمورد')),
          ],
        ),
      ),
    );
    final q = int.tryParse(qtyCtrl.text.trim()) ?? 0;
    final r = reasonCtrl.text.trim();
    qtyCtrl.dispose();
    reasonCtrl.dispose();
    if (ok == true && q > 0 && mounted) {
      await guarded(
        context,
        () => cafe.returnItemToSupplier(item.id, supplierId: supplierId, quantity: q, reason: r),
        success: 'تم تحويل الصنف لمرتجعات المورد',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final cafe = context.watch<CafeState>();
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text('فرز المرتجعات (إعادة بيع / إرجاع للمورد)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: c.onSurface)),
            ),
            ElevatedButton.icon(onPressed: () => cafe.loadReturnedItems(), icon: const Icon(Icons.refresh_rounded, size: 18), label: const Text('تحديث')),
          ],
        ),
        const SizedBox(height: 10),
        TabBar(
          controller: _tabs,
          labelColor: c.primary,
          unselectedLabelColor: c.onSurfaceVariant,
          indicatorColor: c.primary,
          tabs: [
            Tab(text: 'بانتظار الفرز (${cafe.unprocessedReturns.length})'),
            Tab(text: 'تمت إعادتها للبيع (${cafe.resaleReturns.length})'),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [_unprocessedList(cafe.unprocessedReturns), _resaleList(cafe.resaleReturns)],
          ),
        ),
      ],
    );
  }

  Widget _unprocessedList(List<ReturnedItem> list) {
    final c = context.colors;
    if (list.isEmpty) return Center(child: Text('لا توجد مرتجعات بانتظار الفرز حالياً', style: TextStyle(color: c.onSurfaceVariant)));
    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final it = list[i];
        return Panel(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    backgroundColor: c.surfaceContainerHigh,
                    child: Icon(Icons.assignment_return_rounded, color: c.error),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${it.productName} × ${it.quantity}', style: TextStyle(fontWeight: FontWeight.bold, color: c.onSurface)),
                      Text(
                        'المصدر: ${it.sourceType} • ${it.reason.isEmpty ? "بدون سبب" : it.reason} • ${it.createdAt.toString().substring(0, 16)}',
                        style: TextStyle(fontSize: 12, color: c.onSurfaceVariant),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _resellDialog(it),
                    icon: Icon(Icons.check_circle_outline, color: c.success, size: 17),
                    label: const Text('صالح للبيع'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _returnToSupplierDialog(it),
                    icon: const Icon(Icons.local_shipping_outlined, size: 17),
                    label: const Text('إرجاع لمورد'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _resaleList(List<ReturnedItem> list) {
    final c = context.colors;
    if (list.isEmpty) return Center(child: Text('لا توجد عناصر معادة للبيع بعد', style: TextStyle(color: c.onSurfaceVariant)));
    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final it = list[i];
        return Panel(
          child: Row(
            children: [
              Icon(Icons.check_circle_rounded, color: c.success),
              const SizedBox(width: 10),
              Expanded(child: Text('${it.productName} — الكمية الأصلية: ${it.originalQuantity}', style: TextStyle(color: c.onSurface))),
              Text(it.createdAt.toString().substring(0, 16), style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
            ],
          ),
        );
      },
    );
  }
}
