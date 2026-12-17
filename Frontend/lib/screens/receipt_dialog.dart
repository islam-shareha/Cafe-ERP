import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config.dart';
import '../models.dart';
import '../services/api.dart';
import '../services/receipt_printer.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

/// بيرجع true لو الفاتورة اتحفظت
Future<bool?> showReceiptDialog(
  BuildContext context, {
  required String table,
  required String payment,
  String? customerName,
  String? customerPhone,
  String? dueDate,
  double? initialPayment,
}) =>
    showDialog<bool>(
      context: context,
      builder: (_) => _ReceiptDialog(
        table: table,
        payment: payment,
        customerName: customerName,
        customerPhone: customerPhone,
        dueDate: dueDate,
        initialPayment: initialPayment,
      ),
    );

class _ReceiptDialog extends StatefulWidget {
  final String table;
  final String payment;
  final String? customerName;
  final String? customerPhone;
  final String? dueDate;
  final double? initialPayment;
  const _ReceiptDialog({
    required this.table,
    required this.payment,
    this.customerName,
    this.customerPhone,
    this.dueDate,
    this.initialPayment,
  });
  @override
  State<_ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<_ReceiptDialog> {
  late final CafeState _cafe = context.read<CafeState>();
  late final List<OrderItem> _items = List.of(_cafe.cart);
  late final double _sub = _cafe.subtotal;
  late final double _discount = _cafe.discountAmount;
  late final double _tax = _cafe.tax;
  late final double _total = _cafe.total;
  late final int _taxPct = _cafe.taxEnabled ? (_cafe.taxRate * 100).round() : 0;
  late final Shift? _shift = _cafe.shift;
  bool _busy = false;

  Future<void> _save({required bool print}) async {
    final c = context.colors;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final order = await _cafe.checkout(
        table: widget.table,
        paymentType: widget.payment,
        customerName: widget.customerName,
        customerPhone: widget.customerPhone,
        dueDate: widget.dueDate,
        initialPayment: widget.initialPayment,
      );
      if (print) {
        try {
          await printReceipt(order);
        } catch (_) {
          messenger.showSnackBar(SnackBar(
            content: Text('تم حفظ الفاتورة لكن تعذّرت الطباعة', style: TextStyle(color: c.onError)),
            backgroundColor: c.error,
          ));
        }
      }
      if (_cafe.kitchenPrinterEnabled && _cafe.kitchenPrintMode != 'direct_bridge') {
        try {
          await printKitchenTicketFromOrder(order);
        } catch (_) {
          messenger.showSnackBar(SnackBar(
            content: Text('تم حفظ الفاتورة لكن تعذّرت طباعة تذكرة المطبخ', style: TextStyle(color: c.onError)),
            backgroundColor: c.error,
          ));
        }
      }
      final savedMsg = _cafe.kitchenScreenEnabled
          ? 'تم إرسال الطلب لبار المشروبات وحفظ الفاتورة بنجاح!'
          : 'تم حفظ الفاتورة بنجاح!';
      messenger.showSnackBar(SnackBar(
        content: Text(savedMsg, style: TextStyle(color: c.onSuccess)),
        backgroundColor: c.success,
      ));
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showErrorDialog(context, e.message, title: 'تعذر حفظ الفاتورة');
      }
    }
  }

  Widget _meta(AppColors c, String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(a, style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
          Text(b, style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w600, fontSize: 13)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 650),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(child: Image.asset('assets/logo.png', height: 48, fit: BoxFit.contain)),
                  const SizedBox(height: 8),
                  Text(
                    AppConfig.cafeName,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Cairo', color: c.primary, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Divider(color: c.outlineVariant),
                  _meta(c, 'فاتورة رقم:', '${(_shift?.orderCounter ?? 0) + 1}'),
                  _meta(c, 'الطاولة:', widget.table),
                  _meta(c, 'الدفع:', widget.payment),
                  if (widget.customerName != null && widget.customerName!.isNotEmpty)
                    _meta(c, 'العميل:', widget.customerName!),
                  if (widget.payment == 'آجل' && (widget.initialPayment ?? 0) > 0)
                    _meta(c, 'الدفعة المقدمة:', money(widget.initialPayment!)),
                  _meta(c, 'الموظف:', _shift?.employeeName ?? '—'),
                  _meta(c, 'الشيفت:', shiftLabel(_shift?.shiftType)),
                  _meta(
                    c,
                    'الوقت:',
                    '${DateTime.now().year}/${DateTime.now().month.toString().padLeft(2, '0')}/${DateTime.now().day.toString().padLeft(2, '0')} - ${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
                  ),
                  Divider(color: c.outlineVariant),
                  for (final i in _items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(i.name, style: TextStyle(fontWeight: FontWeight.w600, color: c.onSurface)),
                            if (i.note.isNotEmpty)
                              Text(i.note, style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                          ]),
                        ),
                        Text('${i.qty}x   ', style: TextStyle(color: c.onSurfaceVariant)),
                        Text(money(i.totalRevenue), style: TextStyle(fontWeight: FontWeight.bold, color: c.onSurface)),
                      ]),
                    ),
                  Divider(color: c.outlineVariant),
                  _meta(c, 'الإجمالي الفرعي', money(_sub)),
                  if (_discount > 0) _meta(c, 'الخصم', '- ${money(_discount)}'),
                  _meta(c, 'ضريبة ($_taxPct%)', money(_tax)),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text('الإجمالي', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16, color: c.onSurface)),
                      Text(money(_total), style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 17, color: c.primary)),
                    ]),
                  ),
                  Divider(color: c.outlineVariant),
                  Text('شكراً لزيارتكم', textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant)),
                  if (_cafe.kitchenPrinterEnabled) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: c.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: c.outlineVariant),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.print_rounded, size: 15, color: c.primary),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _cafe.kitchenPrintMode == 'direct_bridge'
                                  ? 'طابعة المطبخ المباشرة مفعّلة (ستُطبع تلقائياً في المطبخ)'
                                  : 'ماكينة طباعة المطبخ مفعّلة (ستُطبع تذكرة للمطبخ)',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.primary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ]),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _busy ? null : () => _save(print: true),
                icon: const Icon(Icons.print_rounded, size: 18),
                label: const Text('طباعة وحفظ'),
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _save(print: false), child: const Text('حفظ بدون طباعة'))),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('إلغاء'))),
            ]),
          ]),
        ),
      ),
    );
  }
}
