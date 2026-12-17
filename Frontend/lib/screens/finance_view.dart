import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../services/api.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

class FinanceView extends StatefulWidget {
  const FinanceView({super.key});

  @override
  State<FinanceView> createState() => _FinanceViewState();
}

class _FinanceViewState extends State<FinanceView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  DateTime? _startDate;
  DateTime? _endDate;
  bool _loading = false;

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

  String? _fmtDate(DateTime? d) => d?.toIso8601String().split('T').first;

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await context.read<CafeState>().loadBudget(startDate: _fmtDate(_startDate), endDate: _fmtDate(_endDate));
    } on ApiException catch (e) {
      if (mounted) showErrorDialog(context, e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDateRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2022),
      lastDate: DateTime(2035),
      initialDateRange: _startDate != null && _endDate != null ? DateTimeRange(start: _startDate!, end: _endDate!) : null,
    );
    if (range != null) {
      setState(() {
        _startDate = range.start;
        _endDate = range.end;
      });
      await _load();
    }
  }

  Future<void> _editInitialCapital(double current) async {
    final ctrl = TextEditingController(text: current.toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تحديد رأس المال الافتتاحي بالخزينة'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'المبلغ (ج.م)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    final amount = double.tryParse(ctrl.text.trim());
    ctrl.dispose();
    if (ok == true && amount != null && mounted) {
      await guarded(context, () => context.read<CafeState>().setInitialCapital(amount), success: 'تم تحديث رأس المال الافتتاحي');
    }
  }

  Future<void> _addEntryDialog() async {
    String type = 'EXPENSE';
    final amountCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'تشغيل');
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('إضافة حركة مالية بالخزينة'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'EXPENSE', label: Text('مصروف / سحب'), icon: Icon(Icons.arrow_upward)),
                    ButtonSegment(value: 'INCOME', label: Text('إيداع / إيراد'), icon: Icon(Icons.arrow_downward)),
                  ],
                  selected: {type},
                  onSelectionChanged: (v) => setD(() => type = v.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'المبلغ (ج.م)'),
                ),
                const SizedBox(height: 10),
                TextField(controller: catCtrl, decoration: const InputDecoration(labelText: 'البند / التصنيف (كهرباء، إيجار، صيانة...)')),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'البيان / الملاحظات')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تسجيل')),
          ],
        ),
      ),
    );
    final amount = double.tryParse(amountCtrl.text.trim());
    final cat = catCtrl.text.trim().isEmpty ? 'عام' : catCtrl.text.trim();
    final desc = descCtrl.text.trim();
    amountCtrl.dispose();
    catCtrl.dispose();
    descCtrl.dispose();
    if (ok == true && amount != null && amount > 0 && mounted) {
      await guarded(
        context,
        () => context.read<CafeState>().addBudgetEntry(type: type, amount: amount, category: cat, description: desc),
        success: 'تم تسجيل الحركة المالية',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final cafe = context.watch<CafeState>();
    final r = cafe.budgetReport ?? BudgetReport();

    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Text('إدارة الخزينة والتدفقات النقدية', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: c.onSurface)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _pickDateRange,
                  icon: const Icon(Icons.date_range_rounded, size: 17),
                  label: Text(_startDate == null ? 'كل الفترات' : '${_fmtDate(_startDate)} ← ${_fmtDate(_endDate)}'),
                ),
                if (_startDate != null)
                  IconButton(
                    tooltip: 'إلغاء الفلتر',
                    onPressed: () {
                      setState(() {
                        _startDate = null;
                        _endDate = null;
                      });
                      _load();
                    },
                    icon: const Icon(Icons.clear),
                  ),
                OutlinedButton.icon(
                  onPressed: () => _editInitialCapital(r.initialCapital),
                  icon: const Icon(Icons.savings_outlined, size: 17),
                  label: const Text('رأس المال الافتتاحي'),
                ),
                ElevatedButton.icon(
                  onPressed: _addEntryDialog,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('إضافة حركة خزينة'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _stat(c, 'الرصيد الحالي بالخزينة', money(r.currentCapital), c.primary),
            _stat(c, 'رأس المال الافتتاحي', money(r.initialCapital), c.onSurfaceVariant),
            _stat(c, 'مبيعات الكاش الفورية', money(r.cashSales), c.success),
            _stat(c, 'مبيعات الشبكة/المحافظ', money(r.electronicSales), c.info),
            _stat(c, 'تحصيل الآجل (عملاء + تجار)', money(r.creditPaymentsReceived + r.traderPaymentsReceived), c.success),
            _stat(c, 'مدفوعات الموردين', money(r.supplierPayments), c.warning),
            _stat(c, 'الرواتب والسلفيات', money(r.payrollExpenses), c.secondary),
            _stat(c, 'مصروفات يدوية', money(r.manualExpenses), c.error),
            _stat(c, 'صافي الربح', money(r.netProfit), r.netProfit >= 0 ? c.success : c.error),
            _stat(c, 'مستحقات لنا (عملاء/تجار)', money(r.receivables), c.info),
            _stat(c, 'مستحقات علينا (موردين)', money(r.payables), c.error),
          ],
        ),
        const SizedBox(height: 12),
        TabBar(
          controller: _tabs,
          labelColor: c.primary,
          unselectedLabelColor: c.onSurfaceVariant,
          indicatorColor: c.primary,
          tabs: const [
            Tab(text: 'الحركات اليدوية (إيداعات ومصروفات)'),
            Tab(text: 'دفتر التدفق النقدي الشامل'),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _entriesList(cafe),
                    _cashFlowList(cafe.cashFlowItems),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _stat(AppColors c, String title, String val, Color color) => SizedBox(
        width: 195,
        child: Panel(
          padding: const EdgeInsets.all(12),
          radius: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 11, color: c.onSurfaceVariant, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(val, style: TextStyle(fontFamily: 'Source Code Pro', fontSize: 15, fontWeight: FontWeight.bold, color: color)),
            ],
          ),
        ),
      );

  Widget _entriesList(CafeState cafe) {
    final c = context.colors;
    if (cafe.budgetEntries.isEmpty) {
      return Center(child: Text('لا توجد حركات مالية يدوية مسجلة في هذه الفترة', style: TextStyle(color: c.onSurfaceVariant)));
    }
    return ListView.separated(
      itemCount: cafe.budgetEntries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final e = cafe.budgetEntries[i];
        final isIncome = e.type == 'INCOME';
        final accent = isIncome ? c.success : c.error;
        return Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: accent.withValues(alpha: 0.14),
                child: Icon(isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${e.category} ${e.description.isNotEmpty ? "• ${e.description}" : ""}', style: TextStyle(fontWeight: FontWeight.bold, color: c.onSurface)),
                    Text(
                      '${e.entryDate.toString().substring(0, 16)} ${e.createdBy.isNotEmpty ? "• بواسطة: ${e.createdBy}" : ""}',
                      style: TextStyle(fontSize: 12, color: c.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Text('${isIncome ? "+" : "-"} ${money(e.amount)}', style: TextStyle(fontFamily: 'Source Code Pro', fontWeight: FontWeight.bold, color: accent)),
              IconButton(
                tooltip: 'حذف الحركة',
                icon: Icon(Icons.delete_outline_rounded, color: c.error),
                onPressed: () async {
                  if (await confirmDialog(context, 'هل تريد حذف هذه الحركة المالية؟')) {
                    if (mounted) await guarded(context, () => cafe.deleteBudgetEntry(e.id), success: 'تم حذف الحركة');
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _cashFlowList(List<CashFlowItem> items) {
    final c = context.colors;
    if (items.isEmpty) {
      return Center(child: Text('لا توجد تدفقات نقدية مسجلة', style: TextStyle(color: c.onSurfaceVariant)));
    }
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (_, i) {
        final item = items[i];
        final isIn = item.type == 'INCOME';
        final accent = isIn ? c.success : c.error;
        return Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(isIn ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.description.isEmpty ? item.category : item.description, style: TextStyle(fontWeight: FontWeight.w600, color: c.onSurface)),
                    Text('${item.category} • ${item.date.toString().substring(0, 16)}', style: TextStyle(fontSize: 11, color: c.onSurfaceVariant)),
                  ],
                ),
              ),
              Text('${isIn ? "+" : "-"} ${money(item.amount)}', style: TextStyle(fontFamily: 'Source Code Pro', fontWeight: FontWeight.bold, color: accent)),
            ],
          ),
        );
      },
    );
  }
}
