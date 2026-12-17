import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/app_prefs_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

/// نافذة تعديل الطلب (متاحة فقط قبل ضغط الباريستا على استلام الطلب)
Future<bool> showEditOrderDialog(
  BuildContext context, {
  required String orderId,
  required String initialTable,
  required String initialPaymentType,
  required List<OrderItem> initialItems,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _EditOrderDialog(
      orderId: orderId,
      initialTable: initialTable,
      initialPaymentType: initialPaymentType,
      initialItems: initialItems,
    ),
  );
  return saved == true;
}

class _EditOrderDialog extends StatefulWidget {
  final String orderId;
  final String initialTable;
  final String initialPaymentType;
  final List<OrderItem> initialItems;

  const _EditOrderDialog({
    required this.orderId,
    required this.initialTable,
    required this.initialPaymentType,
    required this.initialItems,
  });

  @override
  State<_EditOrderDialog> createState() => _EditOrderDialogState();
}

class _EditOrderDialogState extends State<_EditOrderDialog> {
  late final TextEditingController _tableCtrl;
  late String _paymentType;
  late List<OrderItem> _items;
  int? _selectedProductId;
  bool _saving = false;

  static const _defaultPayments = [
    'كاش',
    'فيزا',
    'آجل',
    'كاش عند الاستلام',
    'فيزا / بطاقة بنكية',
    'إنستاباي / محفظة إلكترونية',
  ];

  @override
  void initState() {
    super.initState();
    _tableCtrl = TextEditingController(text: widget.initialTable);
    _paymentType = widget.initialPaymentType.trim().isEmpty ? 'كاش' : widget.initialPaymentType.trim();
    _items = widget.initialItems
        .map((e) => OrderItem(
              id: e.id,
              name: e.name,
              price: e.price,
              costPrice: e.costPrice,
              category: e.category,
              qty: e.qty,
              note: e.note,
              useCustomPrice: e.useCustomPrice,
              customPrice: e.customPrice,
              itemDiscount: e.itemDiscount,
            ))
        .toList();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = context.read<CafeState>();
      if (s.products.isEmpty) s.loadProducts();
    });
  }

  @override
  void dispose() {
    _tableCtrl.dispose();
    super.dispose();
  }

  void _addProduct(Product p) {
    setState(() {
      final idx = _items.indexWhere((it) => it.id == p.id && it.note.isEmpty && !it.useCustomPrice);
      if (idx >= 0) {
        _items[idx].qty += 1;
      } else {
        _items.add(OrderItem(
          id: p.id,
          name: p.name,
          price: p.price,
          costPrice: p.costPrice,
          category: p.category,
          qty: 1,
        ));
      }
    });
  }

  Future<void> _editItemNote(OrderItem it) async {
    final ctrl = TextEditingController(text: it.note);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('ملاحظة الصنف: ${it.name}', 'Item Note: ${it.name}')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: context.tr('مثال: سكر خفيف، بدون ثلج...', 'e.g., less sugar, no ice...'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('إلغاء', 'Cancel'))),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(context.tr('حفظ', 'Save'))),
        ],
      ),
    );
    ctrl.dispose();
    if (res != null && mounted) {
      setState(() => it.note = res.trim());
    }
  }

  Future<void> _submit() async {
    if (_tableCtrl.text.trim().isEmpty) {
      snack(context, context.tr('يرجى تحديد الطاولة أو نوع الطلب', 'Please enter table or order type'), error: true);
      return;
    }
    if (_items.isEmpty) {
      snack(context, context.tr('يجب أن يحتوي الطلب على صنف واحد على الأقل', 'Order must contain at least one item'), error: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await guarded(
      context,
      () => context.read<CafeState>().updateOrder(
            widget.orderId,
            table: _tableCtrl.text.trim(),
            paymentType: _paymentType,
            items: _items,
          ),
      success: context.tr('تم تعديل الطلب #${widget.orderId} بنجاح', 'Order #${widget.orderId} updated'),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.watch<CafeState>();
    final paymentOptions = <String>{..._defaultPayments, _paymentType}.toList();
    final products = s.products.where((p) => p.id != 9999).toList();
    if (_selectedProductId == null && products.isNotEmpty) {
      _selectedProductId = products.first.id;
    }
    final subtotal = _items.fold<double>(0.0, (sum, it) => sum + it.totalRevenue);

    return AlertDialog(
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.edit_note_rounded, color: c.primary, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('تعديل الطلب #${widget.orderId}', 'Edit Order #${widget.orderId}'),
                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16, color: c.onSurface),
                ),
                Text(
                  context.tr('متاح قبل استلام الباريستا للطلب', 'Available before barista accepts'),
                  style: TextStyle(fontSize: 11.5, color: c.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _tableCtrl,
                      decoration: InputDecoration(
                        labelText: context.tr('الطاولة / العميل', 'Table / Customer'),
                        prefixIcon: Icon(Icons.table_restaurant_rounded, color: c.primary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _paymentType,
                      isExpanded: true,
                      items: paymentOptions.map((p) => DropdownMenuItem(value: p, child: Text(p, overflow: TextOverflow.ellipsis))).toList(),
                      onChanged: (v) => setState(() => _paymentType = v ?? _paymentType),
                      decoration: InputDecoration(
                        labelText: context.tr('طريقة الدفع', 'Payment Method'),
                        prefixIcon: Icon(Icons.payments_outlined, color: c.primary),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (products.isNotEmpty) ...[
                Text(context.tr('إضافة صنف للطلب', 'Add Item to Order'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: c.onSurface)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: products.any((p) => p.id == _selectedProductId) ? _selectedProductId : products.first.id,
                        isExpanded: true,
                        items: products
                            .map((p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text('${p.name} (${money(p.price)})', overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _selectedProductId = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 14)),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(context.tr('إضافة', 'Add')),
                      onPressed: () {
                        final found = products.firstWhere(
                          (p) => p.id == _selectedProductId,
                          orElse: () => products.first,
                        );
                        _addProduct(found);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(context.tr('الأصناف (${_items.length})', 'Items (${_items.length})'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                  Text('${context.tr('المجموع الفرعي:', 'Subtotal:')} ${money(subtotal)}', style: TextStyle(fontFamily: 'Source Code Pro', fontWeight: FontWeight.bold, fontSize: 13, color: c.primary)),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                constraints: const BoxConstraints(maxHeight: 260),
                decoration: BoxDecoration(
                  color: c.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.outlineVariant),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: c.outlineVariant),
                  itemBuilder: (_, i) {
                    final it = _items[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(it.name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                                if (it.note.isNotEmpty)
                                  Text('${context.tr('ملاحظة:', 'Note:')} ${it.note}', style: TextStyle(fontSize: 11, color: c.warning, fontWeight: FontWeight.w600)),
                                Text(money(it.totalRevenue), style: TextStyle(fontSize: 11.5, color: c.onSurfaceVariant)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: context.tr('تعديل الملاحظة', 'Edit Note'),
                            icon: Icon(Icons.comment_outlined, size: 18, color: c.primary),
                            onPressed: () => _editItemNote(it),
                          ),
                          IconButton(
                            icon: Icon(Icons.remove_circle_outline_rounded, size: 20, color: c.onSurfaceVariant),
                            onPressed: it.qty > 1
                                ? () => setState(() => it.qty -= 1)
                                : (_items.length > 1 ? () => setState(() => _items.removeAt(i)) : null),
                          ),
                          Text('${it.qty}', style: TextStyle(fontFamily: 'Source Code Pro', fontWeight: FontWeight.bold, fontSize: 14, color: c.onSurface)),
                          IconButton(
                            icon: Icon(Icons.add_circle_outline_rounded, size: 20, color: c.primary),
                            onPressed: () => setState(() => it.qty += 1),
                          ),
                          if (_items.length > 1)
                            IconButton(
                              tooltip: context.tr('حذف الصنف', 'Remove Item'),
                              icon: Icon(Icons.delete_outline_rounded, size: 18, color: c.error),
                              onPressed: () => setState(() => _items.removeAt(i)),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(context.tr('إلغاء', 'Cancel')),
        ),
        ElevatedButton.icon(
          icon: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_rounded, size: 18),
          label: Text(context.tr('حفظ التعديلات', 'Save Changes')),
          onPressed: _saving ? null : _submit,
        ),
      ],
    );
  }
}
