import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../services/receipt_printer.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/edit_order_dialog.dart';
import '../widgets/kitchen_settings_card.dart';

class KitchenView extends StatefulWidget {
  const KitchenView({super.key});

  @override
  State<KitchenView> createState() => _KitchenViewState();
}

class _KitchenViewState extends State<KitchenView> {
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = context.read<CafeState>();
      s.loadKitchenOrders();
      s.loadKitchenSettings();
      if (s.staffMembers.isEmpty) s.loadStaffMembers();
    });
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) context.read<CafeState>().loadKitchenOrders();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  List<String> _baristaChoices(CafeState s) {
    final active = s.staffMembers.where((m) => m.isActive).toList();
    active.sort((a, b) {
      final aBar = a.role.contains('باريستا') ? 0 : 1;
      final bBar = b.role.contains('باريستا') ? 0 : 1;
      if (aBar != bBar) return aBar.compareTo(bBar);
      return a.name.compareTo(b.name);
    });
    final names = <String>[];
    for (final m in active) {
      final n = m.name.trim();
      if (n.isNotEmpty && !names.contains(n)) names.add(n);
    }
    final cur = s.baristaName.trim();
    if (cur.isNotEmpty && !names.contains(cur)) {
      names.insert(0, cur);
    }
    return names;
  }

  Future<String?> _pickBaristaNameDialog(CafeState s, {String? initialName, String? title}) async {
    final choices = _baristaChoices(s);
    final ctrl = TextEditingController(text: (initialName ?? s.baristaName).trim());
    String selected = choices.contains(ctrl.text) ? ctrl.text : '';

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) {
          final c = ctx.colors;
          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.badge_rounded, color: c.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title ?? context.tr('تحديد اسم الباريستا', 'Select Barista Name'),
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (choices.isNotEmpty) ...[
                    Text(
                      context.tr('اختر من طاقم العمل:', 'Choose from staff:'),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: c.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final name in choices)
                          ChoiceChip(
                            label: Text(name),
                            selected: selected == name,
                            onSelected: (_) => setDState(() {
                              selected = name;
                              ctrl.text = name;
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: ctrl,
                    onChanged: (v) => setDState(() => selected = choices.contains(v.trim()) ? v.trim() : ''),
                    decoration: InputDecoration(
                      labelText: context.tr('اسم الباريستا', 'Barista Name'),
                      hintText: context.tr('أدخل اسم الباريستا...', 'Enter barista name...'),
                      prefixIcon: Icon(Icons.person_outline_rounded, color: c.primary),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(context.tr('إلغاء', 'Cancel')),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.check_rounded, size: 17),
                label: Text(context.tr('تأكيد الاسم', 'Confirm')),
                onPressed: () {
                  final val = ctrl.text.trim();
                  if (val.isEmpty) {
                    snack(ctx, context.tr('يرجى كتابة أو اختيار اسم الباريستا', 'Please enter or pick a barista name'), error: true);
                    return;
                  }
                  Navigator.pop(ctx, val);
                },
              ),
            ],
          );
        },
      ),
    );
    ctrl.dispose();
    return result;
  }

  Future<void> _handleAcceptOrder(CafeState s, KitchenOrder o) async {
    var chosen = (o.baristaName ?? '').trim();
    if (chosen.isEmpty) {
      chosen = s.baristaName.trim();
    }
    if (chosen.isEmpty) {
      final picked = await _pickBaristaNameDialog(
        s,
        title: context.tr('حدد اسم الباريستا لاستلام الطلب #${o.id}', 'Select Barista to Accept Order #${o.id}'),
      );
      if (picked == null || picked.trim().isEmpty || !mounted) return;
      chosen = picked.trim();
    }
    await guarded(
      context,
      () => s.acceptKitchenOrder(o, chosen),
      success: context.tr('تم استلام الطلب #${o.id} بواسطة $chosen', 'Order #${o.id} accepted by $chosen'),
    );
  }

  Future<void> _handleAssignBarista(CafeState s, KitchenOrder o) async {
    final picked = await _pickBaristaNameDialog(
      s,
      initialName: (o.baristaName ?? '').isNotEmpty ? o.baristaName : s.baristaName,
      title: context.tr('تحديد الباريستا للطلب #${o.id}', 'Assign Barista to Order #${o.id}'),
    );
    if (picked == null || picked.trim().isEmpty || !mounted) return;
    await guarded(
      context,
      () => s.assignBaristaToOrder(o, picked),
      success: context.tr('تم تعيين الباريستا $picked للطلب #${o.id}', 'Assigned $picked to order #${o.id}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final s = context.watch<CafeState>();
    final admin = context.watch<AuthState>().isAdmin;
    final choices = _baristaChoices(s);
    final pendingCount = s.kitchen.where((o) => !o.isAccepted).length;
    final acceptedCount = s.kitchen.where((o) => o.isAccepted).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (admin) ...[
          const KitchenSettingsCard(compact: true),
          const SizedBox(height: 12),
        ],
        if (!s.kitchenScreenEnabled)
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Panel(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.tv_off_rounded, size: 52, color: c.onSurfaceVariant),
                      const SizedBox(height: 12),
                      Text(
                        context.tr('شاشة المطبخ متوقفة حالياً', 'Kitchen Screen is currently disabled'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.bold, color: c.onSurface),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.kitchenPrinterEnabled
                            ? context.tr(
                                'يتم إرسال الطلبات الجديدة تلقائياً إلى ماكينة طباعة المطبخ فقط.',
                                'New orders are currently sent automatically to the kitchen printer only.',
                              )
                            : context.tr(
                                'تم إيقاف شاشة المطبخ وماكينة الطباعة معاً — يتم اعتبار الطلبات جاهزة فور الدفع.',
                                'Both kitchen screen and printer are disabled — orders are marked ready automatically.',
                              ),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                      ),
                      if (admin) ...[
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.tv_rounded, size: 18),
                          label: Text(context.tr('تفعيل شاشة المطبخ الآن', 'Enable Kitchen Screen Now')),
                          onPressed: () => guarded(
                            context,
                            () => s.setKitchenSettings(screenEnabled: true),
                            success: 'تم تفعيل شاشة المطبخ بنجاح.',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          )
        else ...[
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${context.tr('طلبات المشروبات قيد التحضير', 'Orders in Preparation')} (${s.kitchen.length})',
                    style: TextStyle(fontFamily: 'Cairo', color: c.onSurface, fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.tr(
                      'بانتظار الاستلام: $pendingCount  •  جاري التحضير: $acceptedCount',
                      'Pending Accept: $pendingCount  •  In Prep: $acceptedCount',
                    ),
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (choices.isNotEmpty)
                    SizedBox(
                      width: 220,
                      child: DropdownButtonFormField<String>(
                        initialValue: choices.contains(s.baristaName) ? s.baristaName : null,
                        isExpanded: true,
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          hintText: context.tr('اختر اسم الباريستا...', 'Select Barista...'),
                          prefixIcon: Icon(Icons.coffee_maker_rounded, size: 18, color: c.primary),
                        ),
                        items: choices
                            .map((name) => DropdownMenuItem<String>(
                                  value: name,
                                  child: Text(name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) s.setBaristaName(v);
                        },
                      ),
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.person_pin_rounded, size: 17),
                    label: Text(
                      s.baristaName.isEmpty
                          ? context.tr('تحديد اسم الباريستا', 'Set Barista Name')
                          : '${context.tr('الباريستا:', 'Barista:')} ${s.baristaName}',
                    ),
                    onPressed: () async {
                      final picked = await _pickBaristaNameDialog(s);
                      if (picked != null && mounted) s.setBaristaName(picked);
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(context.tr('تحديث الطلبات', 'Refresh Orders')),
                    onPressed: () {
                      s.loadKitchenOrders();
                      s.loadStaffMembers();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: s.kitchen.isEmpty
              ? Center(
                  child: Text(
                    context.tr('لا توجد طلبات مشروبات جديدة حالياً في البار.', 'No pending orders at the bar.'),
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 15),
                  ),
                )
              : GridView.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 420,
                    mainAxisExtent: s.kitchenPrinterEnabled ? 435 : 390,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                  ),
                  itemCount: s.kitchen.length,
                  itemBuilder: (_, i) {
                    final o = s.kitchen[i];
                    final accepted = o.isAccepted;
                    final hasBarista = (o.baristaName ?? '').trim().isNotEmpty;
                    final displayBarista = hasBarista ? o.baristaName!.trim() : context.tr('لم يُحدد بعد', 'Unassigned');

                    return Panel(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${context.tr('طلب', 'Order')} #${o.id}',
                                    style: TextStyle(fontFamily: 'Cairo', color: c.onSurface, fontWeight: FontWeight.w700, fontSize: 16),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: accepted ? c.successContainer : c.warningContainer,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      accepted ? context.tr('تم الاستلام', 'Accepted') : context.tr('بانتظار الاستلام', 'Pending'),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: accepted ? c.onSuccessContainer : c.onWarningContainer,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: isDark ? c.surfaceContainerHigh : c.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: c.outlineVariant),
                                  ),
                                  child: Text(
                                    '${o.table} (${o.paymentType})',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: c.primary, fontSize: 11.5, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Text('${context.tr('الوقت:', 'Time:')} ${o.time}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                              InkWell(
                                onTap: () => _handleAssignBarista(s, o),
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: hasBarista ? c.primaryContainer : c.surfaceContainerHigh,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: hasBarista ? c.primary.withValues(alpha: 0.4) : c.outlineVariant),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.person_rounded, size: 13, color: hasBarista ? c.onPrimaryContainer : c.onSurfaceVariant),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          '${context.tr('الباريستا:', 'Barista:')} $displayBarista',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: hasBarista ? c.onPrimaryContainer : c.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(Icons.edit_rounded, size: 11, color: hasBarista ? c.onPrimaryContainer : c.primary),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Divider(color: c.outlineVariant, height: 14),
                          Expanded(
                            child: ListView(
                              children: [
                                for (final it in o.items)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 2.5),
                                    child: Text.rich(TextSpan(children: [
                                      TextSpan(text: '• ${it.name} (${it.qty})', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: c.onSurface)),
                                      if (it.note.isNotEmpty)
                                        TextSpan(text: ' — ${it.note}', style: TextStyle(color: c.warning, fontWeight: FontWeight.bold, fontSize: 12)),
                                    ])),
                                  ),
                              ],
                            ),
                          ),
                          if (o.total > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${context.tr('الإجمالي:', 'Total:')} ${money(o.total)}${o.paidAmount > 0 ? '  •  ${context.tr('المدفوع:', 'Paid:')} ${money(o.paidAmount)}' : ''}',
                              style: TextStyle(fontFamily: 'Source Code Pro', fontSize: 11, color: c.onSurfaceVariant, fontWeight: FontWeight.w600),
                            ),
                          ],
                          const SizedBox(height: 8),
                          if (!accepted) ...[
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(38)),
                              icon: const Icon(Icons.pan_tool_alt_rounded, size: 17),
                              onPressed: () => _handleAcceptOrder(s, o),
                              label: Text(context.tr('استلام الطلب', 'Accept Order')),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 36),
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                    ),
                                    icon: const Icon(Icons.edit_outlined, size: 15),
                                    onPressed: () => showEditOrderDialog(
                                      context,
                                      orderId: o.id,
                                      initialTable: o.table,
                                      initialPaymentType: o.paymentType,
                                      initialItems: o.items,
                                    ),
                                    label: Text(context.tr('تعديل الطلب', 'Edit'), style: const TextStyle(fontSize: 12)),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: c.success,
                                      side: BorderSide(color: c.success.withValues(alpha: 0.55)),
                                      minimumSize: const Size(0, 36),
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                    ),
                                    icon: const Icon(Icons.check_rounded, size: 16),
                                    onPressed: () => guarded(
                                      context,
                                      () => s.finishKitchenOrder(o),
                                      success: 'تم إشعار العميل أن الطلب #${o.id} جاهز!',
                                    ),
                                    label: Text(context.tr('تم التجهيز', 'Ready'), style: const TextStyle(fontSize: 12)),
                                  ),
                                ),
                              ],
                            ),
                          ] else ...[
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: c.success,
                                foregroundColor: c.onSuccess,
                                minimumSize: const Size.fromHeight(40),
                              ),
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                              onPressed: () => guarded(
                                context,
                                () => s.finishKitchenOrder(o, name: o.baristaName),
                                success: 'تم إشعار العميل أن الطلب #${o.id} جاهز!',
                              ),
                              label: Text(context.tr('تم تجهيز الطلب', 'Mark Ready')),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              context.tr('تم الاستلام — التعديل غير متاح بعد الاستلام', 'Accepted — editing locked'),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 10.5, color: c.onSurfaceVariant),
                            ),
                          ],
                          if (s.kitchenPrinterEnabled) ...[
                            const SizedBox(height: 6),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: c.primary,
                                side: BorderSide(color: c.primary.withValues(alpha: 0.5)),
                                minimumSize: const Size.fromHeight(35),
                              ),
                              icon: const Icon(Icons.print_rounded, size: 16),
                              onPressed: () => guarded(
                                context,
                                () async {
                                  if (s.kitchenPrintMode == 'direct_bridge') {
                                    final msg = await s.enqueueDirectKitchenPrint(o.id);
                                    if (context.mounted) snack(context, msg);
                                  } else {
                                    await printKitchenTicketFromKitchenOrder(o);
                                    if (context.mounted) snack(context, 'تم إرسال تذكرة الطلب #${o.id} لطباعة المطبخ.');
                                  }
                                },
                              ),
                              label: Text(context.tr('طباعة تذكرة المطبخ', 'Print Kitchen Ticket'), style: const TextStyle(fontSize: 12)),
                            ),
                          ],
                          if (admin) ...[
                            const SizedBox(height: 6),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: c.error,
                                side: BorderSide(color: c.error.withValues(alpha: 0.5)),
                                minimumSize: const Size.fromHeight(35),
                              ),
                              icon: const Icon(Icons.close_rounded, size: 16),
                              onPressed: () async {
                                if (await confirmDialog(context, 'هل تريد بالتأكيد إزالة هذا الطلب؟ سيتم حذف الفاتورة من الداتابيز وإرجاع الكميات للمخزن.') && context.mounted) {
                                  await s.cancelKitchenOrder(o);
                                  if (context.mounted) snack(context, 'تمت إزالة الطلب وإلغاء الفاتورة بنجاح.');
                                }
                              },
                              label: Text(context.tr('إزالة (حذف الفاتورة)', 'Cancel Order'), style: const TextStyle(fontSize: 12)),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
        ],
      ],
    );
  }
}
