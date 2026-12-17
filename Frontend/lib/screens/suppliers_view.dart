import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../services/receipt_printer.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

class SuppliersView extends StatefulWidget {
  const SuppliersView({super.key});

  @override
  State<SuppliersView> createState() => _SuppliersViewState();
}

class _SuppliersViewState extends State<SuppliersView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  int? _selectedSupplierId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final cafe = context.read<CafeState>();
    await Future.wait([cafe.loadSuppliers(), cafe.loadPurchases(), cafe.loadProducts(), cafe.loadMaterials()]);
    if (cafe.suppliers.isNotEmpty) {
      _selectedSupplierId ??= cafe.suppliers.first.id;
      await cafe.loadSupplierReturns(_selectedSupplierId!);
    }
  }

  Future<void> _supplierDialog([Supplier? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final phone = TextEditingController(text: existing?.phone ?? '');
    final address = TextEditingController(text: existing?.address ?? '');
    final notes = TextEditingController(text: existing?.notes ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'إضافة مورد جديد' : 'تعديل بيانات المورد'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المورد *')),
              const SizedBox(height: 8),
              TextField(controller: phone, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
              const SizedBox(height: 8),
              TextField(controller: address, decoration: const InputDecoration(labelText: 'العنوان')),
              const SizedBox(height: 8),
              TextField(controller: notes, decoration: const InputDecoration(labelText: 'ملاحظات')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    final n = name.text.trim();
    final p = phone.text.trim();
    final a = address.text.trim();
    final nt = notes.text.trim();
    name.dispose();
    phone.dispose();
    address.dispose();
    notes.dispose();
    if (ok == true && n.isNotEmpty && mounted) {
      await guarded(context, () => context.read<CafeState>().saveSupplier(id: existing?.id, name: n, phone: p, address: a, notes: nt), success: 'تم حفظ المورد');
    }
  }

  Future<void> _newPurchaseDialog() async {
    final colors = context.colors;
    final cafe = context.read<CafeState>();
    if (cafe.suppliers.isEmpty) {
      showErrorDialog(context, 'أضف مورداً أولاً قبل إنشاء فاتورة شراء');
      return;
    }
    int supplierId = _selectedSupplierId ?? cafe.suppliers.first.id;
    String itemType = 'product';
    int? selectedProductId = cafe.products.isNotEmpty ? cafe.products.first.id : null;
    int? selectedMaterialId = cafe.materials.isNotEmpty ? cafe.materials.first.id : null;
    final qtyCtrl = TextEditingController(text: '1');
    final costCtrl = TextEditingController(text: '0');
    final paidCtrl = TextEditingController(text: '0');
    final invCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final List<Map<String, dynamic>> lineItems = [];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final total = lineItems.fold<double>(0, (s, e) => s + ((e['quantity'] as num) * (e['unitCost'] as num)));
          return AlertDialog(
            title: const Text('فاتورة شراء جديدة من مورد'),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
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
                    TextField(controller: invCtrl, decoration: const InputDecoration(labelText: 'رقم الفاتورة (اختياري)')),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'product', label: Text('منتج جاهز (مخازن)')),
                        ButtonSegment(value: 'material', label: Text('مادة خام')),
                      ],
                      selected: {itemType},
                      onSelectionChanged: (v) => setD(() => itemType = v.first),
                    ),
                    const SizedBox(height: 8),
                    if (itemType == 'product' && cafe.products.isNotEmpty)
                      DropdownButtonFormField<int>(
                        value: selectedProductId,
                        decoration: const InputDecoration(labelText: 'اختر المنتج'),
                        items: [for (final p in cafe.products) DropdownMenuItem(value: p.id, child: Text('${p.name} (التكلفة: ${p.costPrice})'))],
                        onChanged: (v) => setD(() => selectedProductId = v),
                      ),
                    if (itemType == 'material' && cafe.materials.isNotEmpty)
                      DropdownButtonFormField<int>(
                        value: selectedMaterialId,
                        decoration: const InputDecoration(labelText: 'اختر المادة الخام'),
                        items: [for (final m in cafe.materials) DropdownMenuItem(value: m.id, child: Text('${m.name} (${m.unit})'))],
                        onChanged: (v) => setD(() => selectedMaterialId = v),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية'))),
                        const SizedBox(width: 8),
                        Expanded(child: TextField(controller: costCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الوحدة'))),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () {
                            final q = double.tryParse(qtyCtrl.text.trim()) ?? 0;
                            final c = double.tryParse(costCtrl.text.trim()) ?? 0;
                            if (q <= 0 || c < 0) return;
                            if (itemType == 'product' && selectedProductId != null) {
                              final prod = cafe.products.firstWhere((e) => e.id == selectedProductId);
                              setD(() => lineItems.add({'itemType': 'product', 'productCode': prod.id, 'name': prod.name, 'quantity': q, 'unitCost': c}));
                            } else if (itemType == 'material' && selectedMaterialId != null) {
                              final mat = cafe.materials.firstWhere((e) => e.id == selectedMaterialId);
                              setD(() => lineItems.add({'itemType': 'material', 'materialId': mat.id, 'name': mat.name, 'quantity': q, 'unitCost': c}));
                            }
                          },
                          child: const Text('إضافة صنف'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (lineItems.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(border: Border.all(color: colors.outlineVariant), borderRadius: BorderRadius.circular(10)),
                        child: Column(
                          children: [
                            for (int i = 0; i < lineItems.length; i++)
                              ListTile(
                                dense: true,
                                title: Text('${lineItems[i]['name']} × ${lineItems[i]['quantity']}'),
                                subtitle: Text('تكلفة الوحدة: ${money(lineItems[i]['unitCost'])}'),
                                trailing: IconButton(
                                  icon: Icon(Icons.close, color: colors.error),
                                  onPressed: () => setD(() => lineItems.removeAt(i)),
                                ),
                              ),
                            const Divider(),
                            Text('إجمالي الفاتورة: ${money(total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(controller: paidCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المبلغ المدفوع مقدماً (ج.م)')),
                    const SizedBox(height: 8),
                    TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'ملاحظات')),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              ElevatedButton(onPressed: lineItems.isEmpty ? null : () => Navigator.pop(ctx, true), child: const Text('حفظ الفاتورة')),
            ],
          );
        },
      ),
    );
    final paid = double.tryParse(paidCtrl.text.trim()) ?? 0;
    final invNo = invCtrl.text.trim();
    final notes = notesCtrl.text.trim();
    qtyCtrl.dispose();
    costCtrl.dispose();
    paidCtrl.dispose();
    invCtrl.dispose();
    notesCtrl.dispose();
    if (ok == true && lineItems.isNotEmpty && mounted) {
      await guarded(
        context,
        () => cafe.createPurchaseInvoice(supplierId: supplierId, invoiceNumber: invNo, items: lineItems, amountPaid: paid, notes: notes),
        success: 'تم تسجيل فاتورة الشراء وتحديث المخزون',
      );
    }
  }

  Future<void> _payPurchaseDialog(PurchaseInvoice inv) async {
    final ctrl = TextEditingController(text: inv.remainingAmount.toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('سداد دفعة لفاتورة ${inv.invoiceNumber.isEmpty ? "#${inv.id}" : inv.invoiceNumber}'),
        content: TextField(controller: ctrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'المبلغ (المتبقي: ${money(inv.remainingAmount)})')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('سداد')),
        ],
      ),
    );
    final amount = double.tryParse(ctrl.text.trim()) ?? 0;
    ctrl.dispose();
    if (ok == true && amount > 0 && mounted) {
      await guarded(context, () => context.read<CafeState>().addPurchasePayment(inv.id, amount), success: 'تم تسجيل الدفعة وخصمها من الخزينة');
    }
  }

  Future<void> _newSupplierReturnDialog() async {
    final cafe = context.read<CafeState>();
    if (_selectedSupplierId == null || cafe.products.isEmpty) return;
    int productCode = cafe.products.first.id;
    final qtyCtrl = TextEditingController(text: '1');
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('مرتجع مشتريات لمورد'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  value: productCode,
                  decoration: const InputDecoration(labelText: 'المنتج'),
                  items: [for (final p in cafe.products) DropdownMenuItem(value: p.id, child: Text('${p.name} (متاح: ${p.stock})'))],
                  onChanged: (v) => setD(() => productCode = v ?? productCode),
                ),
                const SizedBox(height: 8),
                TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية المرتجعة')),
                const SizedBox(height: 8),
                TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'السبب')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تسجيل المرتجع')),
          ],
        ),
      ),
    );
    final qty = double.tryParse(qtyCtrl.text.trim()) ?? 0;
    final reason = reasonCtrl.text.trim();
    qtyCtrl.dispose();
    reasonCtrl.dispose();
    if (ok == true && qty > 0 && mounted) {
      await guarded(
        context,
        () => cafe.createSupplierReturn(supplierId: _selectedSupplierId!, productCode: productCode, quantity: qty, reason: reason),
        success: 'تم إرسال المرتجع للمورد',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final cafe = context.watch<CafeState>();
    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Text('الموردين وفواتير المشتريات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: c.onSurface)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(onPressed: () => _supplierDialog(), icon: const Icon(Icons.person_add_rounded, size: 17), label: const Text('إضافة مورد')),
                ElevatedButton.icon(onPressed: _newPurchaseDialog, icon: const Icon(Icons.receipt_long_rounded, size: 17), label: const Text('فاتورة شراء جديدة')),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        TabBar(
          controller: _tabs,
          labelColor: c.primary,
          unselectedLabelColor: c.onSurfaceVariant,
          indicatorColor: c.primary,
          tabs: [
            Tab(text: 'الموردون (${cafe.suppliers.length})'),
            Tab(text: 'فواتير المشتريات (${cafe.purchases.length})'),
            Tab(text: 'مرتجعات الموردين (${cafe.supplierReturns.length})'),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [_suppliersTab(cafe), _purchasesTab(cafe), _returnsTab(cafe)],
          ),
        ),
      ],
    );
  }

  Widget _suppliersTab(CafeState cafe) {
    final c = context.colors;
    if (cafe.suppliers.isEmpty) return Center(child: Text('لا يوجد موردون بعد', style: TextStyle(color: c.onSurfaceVariant)));
    return ListView.separated(
      itemCount: cafe.suppliers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final s = cafe.suppliers[i];
        return Panel(
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: c.surfaceContainerHigh,
                child: Icon(Icons.local_shipping_rounded, color: c.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: c.onSurface)),
                    Text('${s.phone} ${s.address.isNotEmpty ? "• ${s.address}" : ""} • ${s.invoicesCount} فاتورة', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('المشتريات: ${money(s.totalPurchases)}', style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                  Text('المتبقي علينا: ${money(s.totalRemaining)}', style: TextStyle(fontWeight: FontWeight.bold, color: s.totalRemaining > 0 ? c.error : c.success)),
                ],
              ),
              IconButton(icon: Icon(Icons.edit_outlined, color: c.onSurfaceVariant), onPressed: () => _supplierDialog(s)),
              IconButton(
                icon: Icon(Icons.delete_outline_rounded, color: c.error),
                onPressed: () async {
                  if (await confirmDialog(context, 'حذف المورد ${s.name}؟')) {
                    if (mounted) await guarded(context, () => cafe.deleteSupplier(s.id), success: 'تم حذف المورد');
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _purchasesTab(CafeState cafe) {
    final c = context.colors;
    if (cafe.purchases.isEmpty) return Center(child: Text('لا توجد فواتير شراء مسجلة', style: TextStyle(color: c.onSurfaceVariant)));
    return ListView.separated(
      itemCount: cafe.purchases.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final p = cafe.purchases[i];
        return Panel(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${p.supplierName} — ${p.invoiceNumber.isEmpty ? "فاتورة #${p.id}" : p.invoiceNumber}', style: TextStyle(fontWeight: FontWeight.bold, color: c.onSurface)),
                    Text('الأصناف: ${p.items.map((e) => "${e.materialName} (${num2(e.quantity)})").join("، ")}', style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('الإجمالي: ${money(p.totalAmount)}', style: TextStyle(fontWeight: FontWeight.bold, color: c.onSurface)),
                  Text(p.isPaid ? 'مسددة بالكامل' : 'متبقي: ${money(p.remainingAmount)}', style: TextStyle(color: p.isPaid ? c.success : c.error, fontSize: 12)),
                ],
              ),
              const SizedBox(width: 8),
              if (!p.isPaid) ElevatedButton(onPressed: () => _payPurchaseDialog(p), child: const Text('سداد')),
              IconButton(
                tooltip: 'طباعة PDF A4',
                icon: Icon(Icons.print_rounded, color: c.primary),
                onPressed: () => printA4InvoicePdf(
                  title: 'فاتورة شراء من مورد',
                  partyLabel: 'المورد',
                  partyName: p.supplierName,
                  paymentLabel: p.isPaid ? 'مسددة' : 'آجل',
                  date: p.transactionDate,
                  items: [
                    for (final it in p.items) {'name': it.materialName, 'qty': it.quantity, 'price': it.unitCost, 'total': it.totalCost},
                  ],
                  totalBeforeDiscount: p.totalAmount,
                  discount: 0,
                  netTotal: p.totalAmount,
                  paidAmount: p.amountPaid,
                  remainingAmount: p.remainingAmount,
                  showPaidRemaining: true,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _returnsTab(CafeState cafe) {
    final c = context.colors;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                value: _selectedSupplierId,
                decoration: const InputDecoration(labelText: 'اختر المورد لعرض مرتجعاته'),
                items: [for (final s in cafe.suppliers) DropdownMenuItem(value: s.id, child: Text(s.name))],
                onChanged: (v) async {
                  setState(() => _selectedSupplierId = v);
                  if (v != null) await cafe.loadSupplierReturns(v);
                },
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(onPressed: _newSupplierReturnDialog, icon: const Icon(Icons.assignment_return_rounded, size: 17), label: const Text('إرجاع لمورد')),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: cafe.supplierReturns.isEmpty
              ? Center(child: Text('لا توجد مرتجعات لهذا المورد', style: TextStyle(color: c.onSurfaceVariant)))
              : ListView.separated(
                  itemCount: cafe.supplierReturns.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final r = cafe.supplierReturns[i];
                    return Panel(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${r.itemName} × ${num2(r.quantityReturned)}', style: TextStyle(fontWeight: FontWeight.bold, color: c.onSurface)),
                                Text('الحالة: ${r.status} • القيمة: ${money(r.totalReturnValue)} ${r.reason.isNotEmpty ? "• ${r.reason}" : ""}', style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                              ],
                            ),
                          ),
                          if (r.status == 'PENDING') ...[
                            TextButton(
                              onPressed: () => guarded(
                                context,
                                () => cafe.processSupplierReturn(r.id, supplierId: r.supplierId, action: 'ACCEPT', resolutionType: 'CASH_REFUND'),
                                success: 'تم قبول المرتجع ورد المبلغ للخزينة',
                              ),
                              child: Text('استرداد نقدي', style: TextStyle(color: c.success)),
                            ),
                            TextButton(
                              onPressed: () => guarded(
                                context,
                                () => cafe.processSupplierReturn(r.id, supplierId: r.supplierId, action: 'ACCEPT', resolutionType: 'REPLACEMENT'),
                                success: 'تم قبول الاستبدال وإرجاع المخزون',
                              ),
                              child: const Text('استبدال بضاعة'),
                            ),
                            TextButton(
                              onPressed: () => guarded(
                                context,
                                () => cafe.processSupplierReturn(r.id, supplierId: r.supplierId, action: 'REJECT'),
                                success: 'تم تسجيل رفض المورد للمرتجع',
                              ),
                              child: Text('رفض', style: TextStyle(color: c.error)),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
