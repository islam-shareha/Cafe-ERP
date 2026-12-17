import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/edit_order_dialog.dart';

class HistoryView extends StatefulWidget {
  const HistoryView({super.key});
  @override
  State<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<HistoryView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => guarded(context, () => context.read<CafeState>().loadOrders()));
  }

  Widget _kitchenStatusChip(BuildContext context, Order o) {
    final c = context.colors;
    final barista = (o.baristaName ?? '').trim();
    if (o.kitchenStatus == 'ready') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: c.successContainer, borderRadius: BorderRadius.circular(999)),
        child: Text(
          barista.isNotEmpty
              ? context.tr('جاهز • $barista', 'Ready • $barista')
              : context.tr('جاهز', 'Ready'),
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.onSuccessContainer),
        ),
      );
    }
    if (o.kitchenStatus == 'accepted') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: c.info.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
        child: Text(
          barista.isNotEmpty
              ? context.tr('تم الاستلام • $barista', 'Accepted • $barista')
              : context.tr('تم الاستلام', 'Accepted'),
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.info),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.warningContainer, borderRadius: BorderRadius.circular(999)),
      child: Text(
        barista.isNotEmpty
            ? context.tr('بانتظار الاستلام • $barista', 'Pending • $barista')
            : context.tr('بانتظار الاستلام', 'Pending'),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.onWarningContainer),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.watch<CafeState>();
    final admin = context.watch<AuthState>().isAdmin;

    if (s.ordersLoading && s.orders.isEmpty) return const Center(child: CircularProgressIndicator());
    if (s.orders.isEmpty) {
      return Center(
        child: Text(context.tr('لا توجد فواتير مسجلة بعد', 'No invoices recorded yet'), style: TextStyle(color: c.onSurfaceVariant)),
      );
    }

    return RefreshIndicator(
      onRefresh: s.loadOrders,
      child: ListView.separated(
        itemCount: s.orders.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final o = s.orders[i];
          final items = o.items.map((e) => '${e.name}${e.note.isNotEmpty ? ' (${e.note})' : ''} (${e.qty})').join(' ، ');
          return Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(999)),
                    child: Text(
                      '#${o.shiftOrderNumber ?? o.orderId}',
                      style: TextStyle(fontFamily: 'Source Code Pro', color: c.onPrimaryContainer, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  Text('${o.table} (${o.paymentType})', style: TextStyle(fontWeight: FontWeight.w600, color: c.onSurface)),
                  _kitchenStatusChip(context, o),
                  Text(money(o.total), style: TextStyle(fontFamily: 'Source Code Pro', color: c.success, fontWeight: FontWeight.bold, fontSize: 15)),
                ],
              ),
              const SizedBox(height: 8),
              Text(items, style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: Text(
                    '${o.employeeName ?? '—'} / ${shiftLabel(o.shiftType)}  •  ${o.date.year}/${o.date.month.toString().padLeft(2, '0')}/${o.date.day.toString().padLeft(2, '0')} - ${o.time}',
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                  ),
                ),
                if (o.canEditBeforeAccept)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: Text(context.tr('تعديل الطلب', 'Edit Order'), style: const TextStyle(fontSize: 12)),
                    onPressed: () => showEditOrderDialog(
                      context,
                      orderId: o.orderId,
                      initialTable: o.table,
                      initialPaymentType: o.paymentType,
                      initialItems: o.items,
                    ),
                  ),
                if (admin) ...[
                  const SizedBox(width: 6),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: c.error),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(context.tr('حذف', 'Delete')),
                    onPressed: () async {
                      if (await confirmDialog(context, 'هل تريد حذف هذه الفاتورة نهائياً من الداتابيز؟ سيتم إرجاع الكميات للمخزن.') && context.mounted) {
                        guarded(context, () => s.deleteOrder(o.orderId), success: 'تم حذف الفاتورة');
                      }
                    },
                  ),
                ],
              ]),
            ]),
          );
        },
      ),
    );
  }
}
