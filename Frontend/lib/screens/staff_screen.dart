import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../services/api.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/brand_footer.dart';

/// شاشة إدارة طاقم العمل والموظفين والرواتب والسلفيات (Staff & Payroll Management)
class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  final _api = Api.instance;
  List<StaffMember> _staff = [];
  bool _loading = true;
  String _searchQuery = '';
  String _activeRoleFilter = 'all';

  static const _rolesList = [
    'باريستا محترف',
    'باريستا عصائر ومشروبات',
    'كاشير رئيسي',
    'ويتر صالة',
    'مساعد وعامل نظافة',
    'مشرف صالة ومساعد مدير',
    'مدير فرع',
  ];

  @override
  void initState() {
    super.initState();
    _loadStaff();
  }

  Future<void> _loadStaff() async {
    setState(() => _loading = true);
    try {
      final res = await _api.get('/api/staff');
      if (res is List) {
        _staff = res.map((e) => StaffMember.fromJson(e as Map<String, dynamic>)).toList();
      } else {
        _staff = [];
      }
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message, error: true);
    } catch (_) {
      if (mounted) snack(context, 'خطأ في جلب بيانات طاقم العمل', error: true);
    }
    if (mounted) setState(() => _loading = false);
  }

  List<StaffMember> get _filteredStaff {
    return _staff.where((s) {
      if (_activeRoleFilter != 'all' && !s.role.contains(_activeRoleFilter)) return false;
      return s.matches(_searchQuery);
    }).toList();
  }

  Future<void> _addOrEditStaff({StaffMember? existing}) async {
    final c = context.colors;
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final roleCtrl = TextEditingController(text: existing?.role ?? 'باريستا محترف');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final nationalIdCtrl = TextEditingController(text: existing?.nationalId ?? '');
    final salaryCtrl = TextEditingController(text: existing != null ? num2(existing.salary) : '4000');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    String salaryType = existing?.salaryType ?? 'monthly';
    String shiftPref = existing?.shiftPreference ?? 'morning';
    String status = existing?.status ?? 'active';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
                child: Icon(isEdit ? Icons.edit_note : Icons.person_add_alt_1, color: c.primary, size: 24),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isEdit ? 'تعديل بيانات الموظف' : 'إضافة موظف جديد لطاقم العمل',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: c.onSurface),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('الاسم بالكامل', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      hintText: 'أدخل اسم الموظف بالكامل...',
                      prefixIcon: Icon(Icons.badge_outlined, color: c.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('المسمى الوظيفي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              value: _rolesList.contains(roleCtrl.text) ? roleCtrl.text : _rolesList.first,
                              isExpanded: true,
                              items: _rolesList.map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 12)))).toList(),
                              onChanged: (v) => setDState(() => roleCtrl.text = v ?? roleCtrl.text),
                              decoration: InputDecoration(prefixIcon: Icon(Icons.work_outline, color: c.primary)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('رقم الهاتف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                hintText: '01xxxxxxxxx',
                                prefixIcon: Icon(Icons.phone_outlined, color: c.primary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('الراتب الأساسي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: salaryCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(
                                hintText: 'المبلغ...',
                                prefixIcon: Icon(Icons.attach_money, color: c.primary),
                                suffixText: 'ج.م',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('نظام الراتب', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              value: salaryType,
                              items: const [
                                DropdownMenuItem(value: 'monthly', child: Text('شهري')),
                                DropdownMenuItem(value: 'daily', child: Text('يومي')),
                                DropdownMenuItem(value: 'hourly', child: Text('بالساعة')),
                              ],
                              onChanged: (v) => setDState(() => salaryType = v ?? salaryType),
                              decoration: InputDecoration(prefixIcon: Icon(Icons.calendar_today, color: c.primary)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('الشيفت المفضل', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              value: shiftPref,
                              items: const [
                                DropdownMenuItem(value: 'morning', child: Text('صباحي ☀️')),
                                DropdownMenuItem(value: 'evening', child: Text('مسائي 🌙')),
                                DropdownMenuItem(value: 'all', child: Text('مرن / شيفتين 🔄')),
                              ],
                              onChanged: (v) => setDState(() => shiftPref = v ?? shiftPref),
                              decoration: InputDecoration(prefixIcon: Icon(Icons.schedule, color: c.primary)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('حالة الموظف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              value: status,
                              items: const [
                                DropdownMenuItem(value: 'active', child: Text('نشط 🟢')),
                                DropdownMenuItem(value: 'on_leave', child: Text('إجازة 🟡')),
                                DropdownMenuItem(value: 'inactive', child: Text('متوقف 🔴')),
                              ],
                              onChanged: (v) => setDState(() => status = v ?? status),
                              decoration: InputDecoration(prefixIcon: Icon(Icons.check_circle_outline, color: c.primary)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('الرقم القومي / الهوية (اختياري)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nationalIdCtrl,
                    decoration: InputDecoration(
                      hintText: '14 رقم قومي...',
                      prefixIcon: Icon(Icons.credit_card, color: c.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('ملاحظات إضافية', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(hintText: 'خبرات سابقة، أوقات التفرغ، ملاحظات الإدارة...'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(isEdit ? 'حفظ التعديلات' : 'إضافة الموظف'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final name = nameCtrl.text.trim();
      final role = roleCtrl.text.trim();
      final phone = phoneCtrl.text.trim();
      final nationalId = nationalIdCtrl.text.trim();
      final salary = double.tryParse(salaryCtrl.text.trim()) ?? 0.0;
      final notes = notesCtrl.text.trim();

      if (name.isEmpty) return snack(context, 'اسم الموظف مطلوب', error: true);

      final body = {
        'name': name,
        'role': role,
        'phone': phone,
        'national_id': nationalId,
        'salary': salary,
        'salary_type': salaryType,
        'shift_preference': shiftPref,
        'status': status,
        'notes': notes,
      };

      final ok = await guarded(
        context,
        () => isEdit ? _api.put('/api/staff/${existing.id}', body) : _api.post('/api/staff', body),
        success: isEdit ? 'تم تحديث بيانات الموظف بنجاح!' : 'تمت إضافة الموظف لطاقم العمل بنجاح!',
      );

      if (ok) await _loadStaff();
    }

    nameCtrl.dispose();
    roleCtrl.dispose();
    phoneCtrl.dispose();
    nationalIdCtrl.dispose();
    salaryCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _deleteStaff(StaffMember s) async {
    if (!await confirmDialog(context, 'هل تريد بالتأكيد حذف الموظف "${s.name}" وسجلاته من طاقم العمل؟') || !mounted) return;
    final ok = await guarded(
      context,
      () => _api.delete('/api/staff/${s.id}'),
      success: 'تم حذف الموظف بنجاح',
    );
    if (ok) await _loadStaff();
  }

  /// نافذة تسجيل سلفة / مكافأة / خصم / صرف راتب
  Future<void> _addTransaction(StaffMember s) async {
    final c = context.colors;
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String transType = 'advance';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: c.warningContainer, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.payments_outlined, color: c.warning, size: 24),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('معاملة مالية للموظف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: c.onSurface)),
                    Text(s.name, style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('نوع المعاملة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: transType,
                  items: const [
                    DropdownMenuItem(value: 'advance', child: Text('سلفة نقدية من الراتب 💵')),
                    DropdownMenuItem(value: 'bonus', child: Text('مكافأة أو حافز إضافي 🎁')),
                    DropdownMenuItem(value: 'deduction', child: Text('خصم أو جزاء 🔻')),
                    DropdownMenuItem(value: 'salary', child: Text('صرف الراتب الشهري 💳')),
                  ],
                  onChanged: (v) => setDState(() => transType = v ?? transType),
                  decoration: InputDecoration(prefixIcon: Icon(Icons.category, color: c.primary)),
                ),
                const SizedBox(height: 14),
                Text('المبلغ (ج.م)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                const SizedBox(height: 6),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'أدخل المبلغ...',
                    prefixIcon: Icon(Icons.attach_money, color: c.primary),
                    suffixText: 'ج.م',
                  ),
                ),
                const SizedBox(height: 14),
                Text('ملاحظات / السبب', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                const SizedBox(height: 6),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(hintText: 'سبب السلفة أو المكافأة أو الخصم...'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: c.success, foregroundColor: c.onSuccess),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تسجيل المعاملة'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final amount = double.tryParse(amountCtrl.text.trim());
      if (amount == null || amount <= 0) return snack(context, 'يرجى إدخال مبلغ صحيح', error: true);

      final ok = await guarded(
        context,
        () => _api.post('/api/staff/${s.id}/transactions', {
          'type': transType,
          'amount': amount,
          'notes': notesCtrl.text.trim(),
        }),
        success: 'تم تسجيل المعاملة المالية بنجاح!',
      );

      if (ok) await _loadStaff();
    }

    amountCtrl.dispose();
    notesCtrl.dispose();
  }

  /// نافذة عرض كشف حساب وسجل معاملات الموظف
  Future<void> _viewStatement(StaffMember s) async {
    showDialog(
      context: context,
      builder: (ctx) => _StatementDialog(staff: s, api: _api, onRefreshStaff: _loadStaff),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final auth = context.watch<AuthState>();
    final admin = auth.isAdmin;
    final list = _filteredStaff;

    // إحصائيات سريعة
    final totalStaff = _staff.length;
    final activeStaff = _staff.where((s) => s.isActive).length;
    final totalSalaries = _staff.where((s) => s.isActive).fold(0.0, (sum, s) => sum + s.salary);
    final totalAdvances = _staff.fold(0.0, (sum, s) => sum + s.currentMonthAdvances);

    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: Column(
          children: [
            AppSubPageHeader(
              title: context.tr('إدارة طاقم العمل والموظفين', 'Staff & Payroll Management'),
              subtitle: context.tr('متابعة بيانات العاملين، الشيفتات، الرواتب الشهرية، والسلفيات', 'Track employees, shifts, payroll, and advances'),
              onBack: () => context.canPop() ? context.pop() : context.go('/cafe'),
              actions: [
                IconButton(
                  tooltip: context.tr('تحديث البيانات', 'Refresh'),
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _loadStaff,
                ),
                if (admin)
                  ElevatedButton.icon(
                    icon: const Icon(Icons.person_add, size: 18),
                    label: Text(context.tr('إضافة موظف', 'Add Staff')),
                    onPressed: () => _addOrEditStaff(),
                  ),
              ],
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1200),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // 1. بطاقات المؤشرات المالية والإدارية لطاقم العمل
                              Wrap(
                                spacing: 14,
                                runSpacing: 14,
                                children: [
                                  _kpiCard(c, 'إجمالي العاملين', '$totalStaff موظف', Icons.people_alt_rounded, c.primary, c.surfaceContainerHigh, subtitle: 'كافة المسجلين بالكافيه'),
                                  _kpiCard(c, 'الموظفين النشطين', '$activeStaff على رأس العمل', Icons.check_circle_rounded, c.success, c.successContainer, subtitle: 'جاهزون لاستلام الشيفتات'),
                                  _kpiCard(c, 'مسير الرواتب الشهري', money(totalSalaries), Icons.account_balance_wallet_rounded, c.secondary, c.secondaryContainer, subtitle: 'إجمالي الرواتب الأساسية'),
                                  _kpiCard(c, 'سلفيات الشهر الحالي', money(totalAdvances), Icons.payments_rounded, c.warning, c.warningContainer, subtitle: 'إجمالي السلف المخصومة'),
                                ],
                              ),

                              const SizedBox(height: 20),

                              // 2. شريط البحث والفلترة حسب الدور الوظيفي
                              Panel(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    TextField(
                                      onChanged: (v) => setState(() => _searchQuery = normalizeText(v)),
                                      decoration: InputDecoration(
                                        prefixIcon: Icon(Icons.search, color: c.primary),
                                        hintText: 'ابحث عن موظف بالاسم أو الوظيفة أو رقم الهاتف أو الرقم القومي...',
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          _filterChip(c, 'الكل (${_staff.length})', 'all'),
                                          for (final role in ['باريستا', 'كاشير', 'ويتر', 'نظافة', 'مشرف', 'مدير']) ...[
                                            const SizedBox(width: 8),
                                            _filterChip(c, '$role (${_staff.where((s) => s.role.contains(role)).length})', role),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 18),

                              // 3. بطاقات الموظفين
                              if (list.isEmpty)
                                Container(
                                  padding: const EdgeInsets.all(40),
                                  alignment: Alignment.center,
                                  child: Column(
                                    children: [
                                      Icon(Icons.person_off_outlined, size: 48, color: c.onSurfaceVariant),
                                      const SizedBox(height: 12),
                                      Text('لا يوجد موظفون مطابقون لبيانات البحث', style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.bold, fontSize: 14)),
                                    ],
                                  ),
                                )
                              else
                                for (final s in list)
                                  _StaffCard(
                                    staff: s,
                                    admin: admin,
                                    onEdit: () => _addOrEditStaff(existing: s),
                                    onDelete: () => _deleteStaff(s),
                                    onAddTransaction: () => _addTransaction(s),
                                    onViewStatement: () => _viewStatement(s),
                                  ),

                              const SizedBox(height: 20),
                              const BrandFooter(logoHeight: 45),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiCard(AppColors c, String title, String val, IconData icon, Color color, Color bg, {String? subtitle}) {
    final cardBg = context.isDarkTheme ? c.surfaceContainer : c.surfaceContainerLowest;
    return Container(
      width: 240,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: TextStyle(color: c.onSurfaceVariant, fontSize: 13, fontWeight: FontWeight.bold)),
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, color: color, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(val, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w900)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(color: c.onSurfaceVariant, fontSize: 11)),
          ],
        ],
      ),
    );
  }

  Widget _filterChip(AppColors c, String label, String filterKey) {
    final active = _activeRoleFilter == filterKey;
    return InkWell(
      onTap: () => setState(() => _activeRoleFilter = filterKey),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? c.primary : c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? c.primary : c.outlineVariant),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? c.onPrimary : c.onSurface,
            fontWeight: active ? FontWeight.bold : FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

/// بطاقة الموظف
class _StaffCard extends StatelessWidget {
  final StaffMember staff;
  final bool admin;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onAddTransaction;
  final VoidCallback onViewStatement;

  const _StaffCard({
    required this.staff,
    required this.admin,
    required this.onEdit,
    required this.onDelete,
    required this.onAddTransaction,
    required this.onViewStatement,
  });

  @override
  Widget build(BuildContext context) {
    final s = staff;
    final c = context.colors;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.start,
              spacing: 14,
              runSpacing: 12,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: c.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.outlineVariant),
                      ),
                      child: Icon(Icons.person, color: c.primary, size: 28),
                    ),
                    const SizedBox(width: 14),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(s.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: c.onSurface)),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: c.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: c.outlineVariant),
                                ),
                                child: Text('#${s.id}', style: TextStyle(fontSize: 11, color: c.onSurfaceVariant, fontWeight: FontWeight.bold)),
                              ),
                              Text(s.statusDisplay, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: c.onSurface)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Chip(
                                label: Text(s.role, style: TextStyle(fontSize: 11, color: c.onSurface, fontWeight: FontWeight.bold)),
                                backgroundColor: c.surfaceContainerHigh,
                                side: BorderSide(color: c.outlineVariant),
                                visualDensity: VisualDensity.compact,
                              ),
                              if (s.phone.isNotEmpty)
                                Chip(
                                  avatar: Icon(Icons.phone, size: 14, color: c.primary),
                                  label: Text(s.phone, style: TextStyle(fontSize: 11, color: c.primary, fontWeight: FontWeight.bold)),
                                  backgroundColor: c.surfaceContainerHigh,
                                  side: BorderSide(color: c.outlineVariant),
                                  visualDensity: VisualDensity.compact,
                                ),
                              Chip(
                                avatar: Icon(Icons.access_time, size: 14, color: c.warning),
                                label: Text('الشيفت: ${s.shiftDisplay}', style: TextStyle(fontSize: 11, color: c.onWarningContainer)),
                                backgroundColor: c.warningContainer,
                                side: BorderSide(color: c.warning.withValues(alpha: 0.45)),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: c.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('الراتب: ${money(s.salary)} (${s.salaryTypeDisplay})', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: c.onSurface)),
                      const SizedBox(height: 4),
                      Text('سلف الشهر: ${money(s.currentMonthAdvances)}', style: TextStyle(fontSize: 11, color: c.error, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text('صافي المستحق: ${money(s.netPayable)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: c.success)),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),
            Divider(height: 1, color: c.outlineVariant),
            const SizedBox(height: 10),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (s.notes.isNotEmpty)
                  Expanded(
                    child: Text('ملاحظة: ${s.notes}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 11, fontStyle: FontStyle.italic), maxLines: 1, overflow: TextOverflow.ellipsis),
                  )
                else
                  const Spacer(),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: const Size(0, 34),
                      ),
                      icon: const Icon(Icons.receipt_long, size: 16),
                      label: const Text('كشف الحساب', style: TextStyle(fontSize: 11)),
                      onPressed: onViewStatement,
                    ),
                    if (admin) ...[
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.warning,
                          foregroundColor: c.onWarning,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          minimumSize: const Size(0, 34),
                        ),
                        icon: const Icon(Icons.payments_outlined, size: 16),
                        label: const Text('سلفة / مكافأة', style: TextStyle(fontSize: 11)),
                        onPressed: onAddTransaction,
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          minimumSize: const Size(0, 34),
                        ),
                        icon: const Icon(Icons.edit, size: 16),
                        label: const Text('تعديل', style: TextStyle(fontSize: 11)),
                        onPressed: onEdit,
                      ),
                      IconButton(
                        tooltip: 'حذف الموظف',
                        icon: Icon(Icons.delete_outline, color: c.error, size: 18),
                        onPressed: onDelete,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// نافذة كشف حساب معاملات الموظف
class _StatementDialog extends StatefulWidget {
  final StaffMember staff;
  final Api api;
  final VoidCallback onRefreshStaff;

  const _StatementDialog({required this.staff, required this.api, required this.onRefreshStaff});

  @override
  State<_StatementDialog> createState() => _StatementDialogState();
}

class _StatementDialogState extends State<_StatementDialog> {
  List<StaffTransaction> _transactions = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadTransactions();
  }

  Future<void> _loadTransactions() async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.get('/api/staff/${widget.staff.id}/transactions');
      if (res is List) {
        _transactions = res.map((e) => StaffTransaction.fromJson(e as Map<String, dynamic>)).toList();
      } else {
        _transactions = [];
      }
    } catch (_) {
      _transactions = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _deleteTransaction(int transId) async {
    if (!await confirmDialog(context, 'هل تريد بالتأكيد حذف هذه المعاملة المالية؟') || !mounted) return;
    await guarded(context, () => widget.api.delete('/api/staff/transactions/$transId'), success: 'تم حذف المعاملة بنجاح');
    await _loadTransactions();
    widget.onRefreshStaff();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.receipt_long, color: c.primary, size: 24),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('كشف حساب ومعاملات الموظف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: c.onSurface)),
                  Text(widget.staff.name, style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                ],
              ),
            ],
          ),
          IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ],
      ),
      content: SizedBox(
        width: 520,
        height: 380,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _transactions.isEmpty
                ? Center(child: Text('لا توجد معاملات مسجلة لهذا الموظف حتى الآن', style: TextStyle(color: c.onSurfaceVariant)))
                : ListView.separated(
                    itemCount: _transactions.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: c.outlineVariant),
                    itemBuilder: (ctx, i) {
                      final t = _transactions[i];
                      Color color = c.success;
                      if (t.type == 'advance' || t.type == 'deduction') color = c.error;

                      return ListTile(
                        dense: true,
                        leading: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                          child: Icon(Icons.monetization_on_outlined, color: color, size: 20),
                        ),
                        title: Row(
                          children: [
                            Text(t.typeDisplay, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                            const SizedBox(width: 8),
                            Text(t.date, style: TextStyle(fontSize: 11, color: c.onSurfaceVariant)),
                          ],
                        ),
                        subtitle: t.notes.isNotEmpty ? Text(t.notes, style: TextStyle(fontSize: 11, color: c.onSurfaceVariant)) : null,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              money(t.amount),
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: color),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              icon: Icon(Icons.delete_outline, size: 18, color: c.error),
                              onPressed: () => _deleteTransaction(t.id),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
