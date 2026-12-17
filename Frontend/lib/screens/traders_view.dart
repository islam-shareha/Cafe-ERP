import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../services/file_download.dart';
import '../services/receipt_printer.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

class TradersView extends StatefulWidget {
  const TradersView({super.key});

  @override
  State<TradersView> createState() => _TradersViewState();
}

class _TradersViewState extends State<TradersView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  int? _filterTraderId;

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
    await Future.wait([cafe.loadTraders(), cafe.loadTraderTransactions(traderId: _filterTraderId), cafe.loadProducts()]);
  }

  Future<void> _traderDialog([Trader? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final phone = TextEditingController(text: existing?.phone ?? '');
    final address = TextEditingController(text: existing?.address ?? '');
    final notes = TextEditingController(text: existing?.notes ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'إضافة تاجر جديد' : 'تعديل بيانات التاجر'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم التاجر *')),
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
      await guarded(context, () => context.read<CafeState>().saveTrader(id: existing?.id, name: n, phone: p, address: a, notes: nt), success: 'تم حفظ بيانات التاجر');
    }
  }

  Future<void> _newTransactionDialog() async {
    final colors = context.colors;
    final cafe = context.read<CafeState>();
    if (cafe.traders.isEmpty || cafe.products.isEmpty) {
      showErrorDialog(context, 'تأكد من وجود تجار ومنتجات أولاً');
      return;
    }
    int traderId = _filterTraderId ?? cafe.traders.first.id;
    int productCode = cafe.products.first.id;
    String priceType = 'WHOLESALE';
    final qtyCtrl = TextEditingController(text: '1');
    final customPriceCtrl = TextEditingController();
    final itemDiscountCtrl = TextEditingController(text: '0');
    final discountCtrl = TextEditingController(text: '0');
    final paidCtrl = TextEditingController(text: '0');
    final dueCtrl = TextEditingController();
    final salesCtrl = TextEditingController();
    final List<Map<String, dynamic>> items = [];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final gross = items.fold<double>(0, (s, e) => s + ((e['unitPrice'] as double) - (e['itemDiscount'] as double)) * (e['quantity'] as int));
          return AlertDialog(
            title: const Text('فاتورة بيع جديدة لتاجر'),
            content: SizedBox(
              width: 580,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<int>(
                      value: traderId,
                      decoration: const InputDecoration(labelText: 'التاجر'),
                      items: [for (final t in cafe.traders) DropdownMenuItem(value: t.id, child: Text(t.name))],
                      onChanged: (v) => setD(() => traderId = v ?? traderId),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<int>(
                            value: productCode,
                            decoration: const InputDecoration(labelText: 'الصنف'),
                            items: [for (final p in cafe.products) DropdownMenuItem(value: p.id, child: Text('${p.name} (مخزون: ${p.stock})'))],
                            onChanged: (v) => setD(() => productCode = v ?? productCode),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: priceType,
                            decoration: const InputDecoration(labelText: 'شريحة السعر'),
                            items: const [
                              DropdownMenuItem(value: 'WHOLESALE', child: Text('جملة')),
                              DropdownMenuItem(value: 'WHOLESALE_OF_WHOLESALE', child: Text('جملة الجملة')),
                              DropdownMenuItem(value: 'RETAIL', child: Text('قطاعي')),
                            ],
                            onChanged: (v) => setD(() => priceType = v ?? 'WHOLESALE'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية'))),
                        const SizedBox(width: 6),
                        Expanded(child: TextField(controller: customPriceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر مخصص (اختياري)'))),
                        const SizedBox(width: 6),
                        Expanded(child: TextField(controller: itemDiscountCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'خصم القطعة'))),
                        const SizedBox(width: 6),
                        ElevatedButton(
                          onPressed: () {
                            final q = int.tryParse(qtyCtrl.text.trim()) ?? 0;
                            if (q <= 0) return;
                            final prod = cafe.products.firstWhere((e) => e.id == productCode);
                            final customP = double.tryParse(customPriceCtrl.text.trim());
                            final itemDisc = double.tryParse(itemDiscountCtrl.text.trim()) ?? 0;
                            final unitPrice = customP ?? prod.priceForTier(priceType);
                            setD(() => items.add({
                                  'productCode': prod.id,
                                  'name': prod.name,
                                  'quantity': q,
                                  'priceType': priceType,
                                  if (customP != null) 'customPrice': customP,
                                  'itemDiscount': itemDisc,
                                  'unitPrice': unitPrice,
                                }));
                          },
                          child: const Text('إضافة'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (items.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(border: Border.all(color: colors.outlineVariant), borderRadius: BorderRadius.circular(10)),
                        child: Column(
                          children: [
                            for (int i = 0; i < items.length; i++)
                              ListTile(
                                dense: true,
                                title: Text('${items[i]['name']} × ${items[i]['quantity']}'),
                                subtitle: Text('سعر: ${money(items[i]['unitPrice'])} | خصم/قطعة: ${money(items[i]['itemDiscount'])}'),
                                trailing: IconButton(icon: Icon(Icons.close, color: colors.error), onPressed: () => setD(() => items.removeAt(i))),
                              ),
                            const Divider(),
                            Text('الإجمالي قبل خصم الفاتورة: ${money(gross)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: discountCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'خصم الفاتورة (ج.م)'))),
                        const SizedBox(width: 8),
                        Expanded(child: TextField(controller: paidCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المدفوع الآن (ج.م)'))),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: dueCtrl, decoration: const InputDecoration(labelText: 'تاريخ الاستحقاق (YYYY-MM-DD)'))),
                        const SizedBox(width: 8),
                        Expanded(child: TextField(controller: salesCtrl, decoration: const InputDecoration(labelText: 'المندوب / البائع'))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              ElevatedButton(onPressed: items.isEmpty ? null : () => Navigator.pop(ctx, true), child: const Text('إصدار الفاتورة')),
            ],
          );
        },
      ),
    );
    final discount = double.tryParse(discountCtrl.text.trim()) ?? 0;
    final paid = double.tryParse(paidCtrl.text.trim()) ?? 0;
    final due = dueCtrl.text.trim();
    final sales = salesCtrl.text.trim();
    qtyCtrl.dispose();
    customPriceCtrl.dispose();
    itemDiscountCtrl.dispose();
    discountCtrl.dispose();
    paidCtrl.dispose();
    dueCtrl.dispose();
    salesCtrl.dispose();
    if (ok == true && items.isNotEmpty && mounted) {
      await guarded(
        context,
        () => cafe.createTraderTransaction(traderId: traderId, items: items, discount: discount, amountPaid: paid, dueDate: due, salespersonName: sales),
        success: 'تم إصدار معاملة التاجر بنجاح',
      );
    }
  }

  Future<void> _payTransaction(TraderTransaction tx) async {
    final ctrl = TextEditingController(text: tx.remainingAmount.toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تحصيل دفعة من ${tx.traderName}'),
        content: TextField(controller: ctrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'المبلغ (المتبقي: ${money(tx.remainingAmount)})')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تحصيل')),
        ],
      ),
    );
    final amount = double.tryParse(ctrl.text.trim()) ?? 0;
    ctrl.dispose();
    if (ok == true && amount > 0 && mounted) {
      await guarded(context, () => context.read<CafeState>().addTraderPayment(tx.id, amountPaid: amount), success: 'تم تحصيل الدفعة وتوريدها للخزينة');
    }
  }

  Future<void> _exportExcel() async {
    await guarded(context, () async {
      final bytes = await context.read<CafeState>().downloadExcel('/api/traders/transactions/export/excel');
      await saveDownloadedBytes(bytes, filename: 'trader-transactions.xlsx');
    }, success: 'تم تصدير معاملات التجار بصيغة Excel');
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
            Text('إدارة التجار ومبيعات الجملة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: c.onSurface)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(onPressed: _exportExcel, icon: const Icon(Icons.table_view_rounded, size: 17), label: const Text('تصدير Excel')),
                OutlinedButton.icon(onPressed: () => _traderDialog(), icon: const Icon(Icons.person_add_rounded, size: 17), label: const Text('إضافة تاجر')),
                ElevatedButton.icon(onPressed: _newTransactionDialog, icon: const Icon(Icons.add_shopping_cart_rounded, size: 17), label: const Text('فاتورة تاجر جديدة')),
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
            Tab(text: 'قائمة التجار (${cafe.traders.length})'),
            Tab(text: 'سجل المعاملات والديون (${cafe.traderTransactions.length})'),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [_tradersList(cafe), _transactionsList(cafe)],
          ),
        ),
      ],
    );
  }

  Widget _tradersList(CafeState cafe) {
    final c = context.colors;
    if (cafe.traders.isEmpty) return Center(child: Text('لا يوجد تجار مسجلون بعد', style: TextStyle(color: c.onSurfaceVariant)));
    return ListView.separated(
      itemCount: cafe.traders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final t = cafe.traders[i];
        return Panel(
          child: Row(
            children: [
              CircleAvatar(backgroundColor: c.surfaceContainerHigh, child: Icon(Icons.storefront_rounded, color: c.primary)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: c.onSurface)),
                    Text('${t.phone} ${t.address.isNotEmpty ? "• ${t.address}" : ""} • ${t.transactionsCount} معاملة', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('إجمالي التعاملات: ${money(t.totalDue)}', style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                  Text('المتبقي لنا: ${money(t.totalRemaining)}', style: TextStyle(fontWeight: FontWeight.bold, color: t.totalRemaining > 0 ? c.error : c.success)),
                ],
              ),
              IconButton(icon: Icon(Icons.edit_outlined, color: c.onSurfaceVariant), onPressed: () => _traderDialog(t)),
              IconButton(
                icon: Icon(Icons.delete_outline_rounded, color: c.error),
                onPressed: () async {
                  if (await confirmDialog(context, 'حذف التاجر ${t.name}؟')) {
                    if (mounted) await guarded(context, () => cafe.deleteTrader(t.id), success: 'تم حذف التاجر');
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _transactionsList(CafeState cafe) {
    final c = context.colors;
    if (cafe.traderTransactions.isEmpty) return Center(child: Text('لا توجد معاملات تجار بعد', style: TextStyle(color: c.onSurfaceVariant)));
    return ListView.separated(
      itemCount: cafe.traderTransactions.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final tx = cafe.traderTransactions[i];
        return Panel(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${tx.traderName} — معاملة #${tx.id}', style: TextStyle(fontWeight: FontWeight.bold, color: c.onSurface)),
                    Text('الأصناف: ${tx.items.map((e) => "${e.productName} (${e.quantity})").join("، ")}', style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('الصافي: ${money(tx.amountDue)} | مدفوع: ${money(tx.amountPaid)}', style: TextStyle(fontWeight: FontWeight.bold, color: c.onSurface)),
                  Text(tx.isPaid ? 'مسددة بالكامل' : 'المتبقي: ${money(tx.remainingAmount)}', style: TextStyle(color: tx.isPaid ? c.success : c.error, fontSize: 12)),
                ],
              ),
              const SizedBox(width: 8),
              if (!tx.isPaid) ElevatedButton(onPressed: () => _payTransaction(tx), child: const Text('تحصيل')),
              IconButton(
                tooltip: 'طباعة فاتورة A4 PDF',
                icon: Icon(Icons.print_rounded, color: c.primary),
                onPressed: () => printA4InvoicePdf(
                  title: 'فاتورة مبيعات تاجر #${tx.id}',
                  partyLabel: 'التاجر',
                  partyName: tx.traderName,
                  paymentLabel: tx.isPaid ? 'مدفوعة' : 'آجل / أقساط',
                  date: tx.transactionDate,
                  items: [
                    for (final it in tx.items)
                      {
                        'name': it.productName,
                        'qty': it.quantity,
                        'price': it.pricePerUnit - it.itemDiscount,
                        'total': (it.pricePerUnit - it.itemDiscount) * it.quantity,
                      },
                  ],
                  totalBeforeDiscount: tx.amountDue + tx.discount,
                  discount: tx.discount,
                  netTotal: tx.amountDue,
                  paidAmount: tx.amountPaid,
                  remainingAmount: tx.remainingAmount,
                  showPaidRemaining: true,
                  salesperson: tx.salespersonName,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
