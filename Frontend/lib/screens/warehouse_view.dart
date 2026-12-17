import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/auth_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

/// شاشة مخزون المواد الخام والمكونات (بدون أسعار - بالكيلو واللتر والعبوة)
class WarehouseView extends StatefulWidget {
  const WarehouseView({super.key});

  @override
  State<WarehouseView> createState() => _WarehouseViewState();
}

class _WarehouseViewState extends State<WarehouseView> {
  final _nameCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController();
  final _alertCtrl = TextEditingController(text: '5.0');
  String _unit = 'كجم';

  String _ruleCategory = categoryLabels.keys.first;
  int? _ruleMaterialId;
  final _ruleQtyCtrl = TextEditingController(text: '1');

  static const _unitOptions = ['كجم', 'لتر', 'عبوة', 'علبة', 'باكت', 'قطعة', 'كيس'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = context.read<CafeState>();
      state.loadMaterials();
      state.loadMaterialRules();
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _qtyCtrl.dispose();
    _alertCtrl.dispose();
    _ruleQtyCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveRule(List<RawMaterial> materials) async {
    if (materials.isEmpty) {
      return snack(context, 'أضف مادة خام للمخزن أولاً قبل ربطها بقسم', error: true);
    }
    final matId = (_ruleMaterialId != null && materials.any((m) => m.id == _ruleMaterialId))
        ? _ruleMaterialId!
        : materials.first.id;
    final qty = double.tryParse(_ruleQtyCtrl.text.trim());
    if (qty == null || qty <= 0) {
      return snack(context, 'أدخل كمية خصم صحيحة أكبر من الصفر (مثال: 1 أو 0.25)', error: true);
    }
    final ok = await guarded(
      context,
      () => context.read<CafeState>().saveMaterialRule(_ruleCategory, matId, qty),
      success: 'تم حفظ قاعدة الخصم التلقائي بنجاح!',
    );
    if (ok && mounted) {
      setState(() => _ruleQtyCtrl.text = '1');
    }
  }

  Future<void> _deleteRule(CategoryMaterialRule rule) async {
    if (!await confirmDialog(context, 'هل تريد حذف قاعدة خصم "${rule.materialName}" من قسم "${catLabel(rule.category)}"؟') || !mounted) {
      return;
    }
    await guarded(
      context,
      () => context.read<CafeState>().deleteMaterialRule(rule.id),
      success: 'تم حذف القاعدة',
    );
  }

  Future<void> _add() async {
    final name = _nameCtrl.text.trim();
    final qty = double.tryParse(_qtyCtrl.text.trim());
    final alert = double.tryParse(_alertCtrl.text.trim()) ?? 5.0;

    if (name.isEmpty || qty == null) {
      return snack(context, 'يرجى إدخال اسم المادة الخام والكمية المتاحة', error: true);
    }

    final ok = await guarded(
      context,
      () => context.read<CafeState>().addMaterial(name, qty, _unit, alert),
      success: 'تمت إضافة المادة الخام بنجاح للمخزن!',
    );

    if (ok) {
      _nameCtrl.clear();
      _qtyCtrl.clear();
      _alertCtrl.text = '5.0';
    }
  }

  Future<void> _quickAdjust(RawMaterial m, bool isAdd) async {
    final colors = context.colors;
    final ctrl = TextEditingController();
    final title = isAdd ? 'إضافة وارد لـ "${m.name}"' : 'صرف / استهلاك من "${m.name}"';
    final hint = isAdd ? 'أدخل الكمية الواردة (${m.unit})...' : 'أدخل الكمية المصروفة (${m.unit})...';

    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('الكمية الحالية: ${num3(m.quantity)} ${m.unit}', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13)),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
              decoration: InputDecoration(hintText: hint, suffixText: m.unit),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isAdd ? colors.primary : colors.error,
              foregroundColor: isAdd ? colors.onPrimary : colors.onError,
            ),
            onPressed: () {
              final val = double.tryParse(ctrl.text.trim());
              if (val != null && val > 0) {
                Navigator.pop(ctx, isAdd ? val : -val);
              } else {
                snack(context, 'يرجى كتابة رقم صحيح أكبر من الصفر', error: true);
              }
            },
            child: Text(isAdd ? 'تسجيل الوارد (+)' : 'تسجيل الصرف (-)'),
          ),
        ],
      ),
    );

    ctrl.dispose();
    if (value != null && mounted) {
      await guarded(
        context,
        () => context.read<CafeState>().adjustMaterial(m.id, value),
        success: 'تم تعديل كمية المخزن بنجاح',
      );
    }
  }

  Future<void> _editMaterial(RawMaterial m) async {
    final colors = context.colors;
    final nameCtrl = TextEditingController(text: m.name);
    final qtyCtrl = TextEditingController(text: '${m.quantity}');
    final alertCtrl = TextEditingController(text: '${m.minAlert}');
    String chosenUnit = m.unit;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: Text('تعديل مادة خام: ${m.name}', style: const TextStyle(fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('اسم المادة الخام', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: colors.onSurface)),
                const SizedBox(height: 4),
                TextField(controller: nameCtrl, decoration: const InputDecoration(isDense: true)),
                const SizedBox(height: 12),
                Text('الكمية المتاحة بالمخزن', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: colors.onSurface)),
                const SizedBox(height: 4),
                TextField(controller: qtyCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(isDense: true)),
                const SizedBox(height: 12),
                Text('وحدة القياس', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: colors.onSurface)),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  value: _unitOptions.contains(chosenUnit) ? chosenUnit : _unitOptions.first,
                  items: _unitOptions.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                  onChanged: (v) => setDState(() => chosenUnit = v ?? chosenUnit),
                  decoration: const InputDecoration(isDense: true),
                ),
                const SizedBox(height: 12),
                Text('حد التنبيه عند نقص المخزون', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: colors.onSurface)),
                const SizedBox(height: 4),
                TextField(controller: alertCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(isDense: true)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ التعديلات')),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final newName = nameCtrl.text.trim();
      final newQty = double.tryParse(qtyCtrl.text.trim()) ?? m.quantity;
      final newAlert = double.tryParse(alertCtrl.text.trim()) ?? m.minAlert;

      await guarded(
        context,
        () => context.read<CafeState>().updateMaterial(
              m.id,
              name: newName.isNotEmpty ? newName : m.name,
              quantity: newQty,
              unit: chosenUnit,
              minAlert: newAlert,
            ),
        success: 'تم تحديث المادة الخام بنجاح',
      );
    }

    nameCtrl.dispose();
    qtyCtrl.dispose();
    alertCtrl.dispose();
  }

  Future<void> _delete(RawMaterial m) async {
    if (!await confirmDialog(context, 'هل تريد حذف المادة الخام "${m.name}" نهائياً من المخزن؟') || !mounted) return;
    await guarded(context, () => context.read<CafeState>().deleteMaterial(m.id), success: 'تم الحذف');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.watch<CafeState>();
    final admin = context.watch<AuthState>().isAdmin;
    final list = s.materialsFiltered;

    final totalCount = s.materials.length;
    final goodCount = s.materials.where((m) => m.isGoodStock).length;
    final lowCount = s.materials.where((m) => m.isLowStock).length;
    final outCount = s.materials.where((m) => m.isOutOfStock).length;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.inventory_2_rounded, color: c.primary, size: 22),
                        const SizedBox(width: 8),
                        Text('مخزون المواد الخام والمكونات الأساسية', style: TextStyle(color: c.onSurface, fontSize: 18, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    IconButton(
                      tooltip: 'تحديث بيانات المخزن',
                      icon: Icon(Icons.refresh_rounded, color: c.primary),
                      onPressed: () {
                        final state = context.read<CafeState>();
                        state.loadMaterials();
                        state.loadMaterialRules();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'متابعة كميات المكونات الفعلية (القهوة بالكيلو، الحليب باللتر، السكر، الأكواب) لمتابعة الهالك والاستهلاك.',
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 12.5),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    _kpiChip(c, 'إجمالي المواد الخام', '$totalCount صنف', Icons.list_alt_rounded, c.primary),
                    _kpiChip(c, 'متوفر بحالة جيدة', '$goodCount صنف', Icons.check_circle_outline_rounded, c.success),
                    _kpiChip(c, 'يقترب من النفاد', '$lowCount صنف', Icons.warning_amber_rounded, c.warning),
                    _kpiChip(c, 'نفذ من المخزن', '$outCount صنف', Icons.error_outline_rounded, c.error),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (admin) ...[
            Panel(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('إضافة مادة خام / مكون جديد', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: c.onSurface)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 220,
                        child: TextField(
                          controller: _nameCtrl,
                          decoration: const InputDecoration(
                            hintText: 'اسم المادة الخام (مثال: بن تركي)',
                            isDense: true,
                            prefixIcon: Icon(Icons.grain_rounded, size: 18),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 120,
                        child: TextField(
                          controller: _qtyCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(hintText: 'الكمية المتاحة', isDense: true),
                        ),
                      ),
                      SizedBox(
                        width: 110,
                        child: DropdownButtonFormField<String>(
                          value: _unit,
                          decoration: const InputDecoration(isDense: true),
                          items: _unitOptions.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                          onChanged: (v) => setState(() => _unit = v ?? _unit),
                        ),
                      ),
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: _alertCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(hintText: 'حد التنبيه', isDense: true),
                        ),
                      ),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.add_rounded, size: 18),
                        onPressed: _add,
                        label: const Text('حفظ بالمخزن'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (admin || s.materialRules.isNotEmpty) ...[
            Panel(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_fix_high_rounded, color: c.primary, size: 20),
                      const SizedBox(width: 8),
                      Text('قواعد الخصم التلقائي عند الطلب (حسب القسم)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: c.onSurface)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'عند طلب أي صنف من قسم معين (من الكاشير أو المنيو)، يتم خصم الكمية المحددة هنا تلقائياً من المخزن، وتعود للمخزن إذا أُلغيت الفاتورة.',
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                  ),
                  if (admin) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 190,
                          child: DropdownButtonFormField<String>(
                            value: categoryLabels.containsKey(_ruleCategory) ? _ruleCategory : categoryLabels.keys.first,
                            isExpanded: true,
                            decoration: const InputDecoration(isDense: true, labelText: 'القسم'),
                            items: categoryLabels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                            onChanged: (v) => setState(() => _ruleCategory = v ?? _ruleCategory),
                          ),
                        ),
                        SizedBox(
                          width: 260,
                          child: DropdownButtonFormField<int>(
                            value: (_ruleMaterialId != null && s.materials.any((m) => m.id == _ruleMaterialId))
                                ? _ruleMaterialId
                                : (s.materials.isNotEmpty ? s.materials.first.id : null),
                            isExpanded: true,
                            decoration: const InputDecoration(isDense: true, labelText: 'المادة الخام المخصومة'),
                            items: s.materials
                                .map((m) => DropdownMenuItem(value: m.id, child: Text('${m.name} (${m.unit})', overflow: TextOverflow.ellipsis)))
                                .toList(),
                            onChanged: (v) => setState(() => _ruleMaterialId = v),
                          ),
                        ),
                        SizedBox(
                          width: 150,
                          child: TextField(
                            controller: _ruleQtyCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'الكمية لكل طلب',
                              hintText: 'مثال: 1 أو 0.25',
                              suffixText: () {
                                final id = (_ruleMaterialId != null && s.materials.any((m) => m.id == _ruleMaterialId))
                                    ? _ruleMaterialId
                                    : (s.materials.isNotEmpty ? s.materials.first.id : null);
                                final mat = s.materials.where((m) => m.id == id).firstOrNull;
                                return mat?.unit ?? '';
                              }(),
                            ),
                          ),
                        ),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.link_rounded, size: 18),
                          onPressed: () => _saveRule(s.materials),
                          label: const Text('حفظ القاعدة'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (s.materialRulesLoading)
                    const Padding(padding: EdgeInsets.all(10), child: Center(child: CircularProgressIndicator()))
                  else if (s.materialRules.isEmpty)
                    Text('لا توجد قواعد خصم تلقائي حالياً.', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12))
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final r in s.materialRules)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: context.isDarkTheme ? c.surfaceContainerHigh : c.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: c.outlineVariant),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: c.successContainer, borderRadius: BorderRadius.circular(999)),
                                  child: Text(catLabel(r.category), style: TextStyle(color: c.onSuccessContainer, fontWeight: FontWeight.bold, fontSize: 11)),
                                ),
                                const SizedBox(width: 8),
                                Text('${r.materialName}: ${num3(r.quantityPerUnit)} ${r.unit} / قطعة', style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w600, fontSize: 12)),
                                if (admin) ...[
                                  const SizedBox(width: 6),
                                  InkWell(
                                    onTap: () => _deleteRule(r),
                                    borderRadius: BorderRadius.circular(12),
                                    child: Icon(Icons.close_rounded, size: 16, color: c.error),
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  onChanged: s.setMaterialSearch,
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded, color: c.primary),
                    hintText: 'ابحث في المواد الخام بالمخزن (مثال: بن، لبن، سكر، أكواب...)...',
                  ),
                ),
                const SizedBox(height: 14),
                if (s.materialsLoading)
                  const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
                else if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(30),
                    child: Center(child: Text('لا توجد مواد خام مسجلة بالمخزن مطابقة للبحث', style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.bold))),
                  )
                else
                  for (final m in list)
                    _RawMaterialCard(
                      material: m,
                      admin: admin,
                      onAdd: () => _quickAdjust(m, true),
                      onDeduct: () => _quickAdjust(m, false),
                      onEdit: () => _editMaterial(m),
                      onDelete: () => _delete(m),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiChip(AppColors c, String title, String val, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.35))),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(val, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13)),
              Text(title, style: TextStyle(color: c.onSurfaceVariant, fontSize: 10, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }
}

class _RawMaterialCard extends StatelessWidget {
  final RawMaterial material;
  final bool admin;
  final VoidCallback onAdd;
  final VoidCallback onDeduct;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _RawMaterialCard({
    required this.material,
    required this.admin,
    required this.onAdd,
    required this.onDeduct,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final m = material;

    final (statusColor, statusBg) = m.isOutOfStock
        ? (c.error, isDark ? const Color(0xFF421015) : const Color(0xFFFEE2E2))
        : (m.isLowStock ? (c.onWarningContainer, c.warningContainer) : (c.onSuccessContainer, c.successContainer));

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? c.surfaceContainerHigh : c.surfaceContainerLow,
        border: Border.all(color: m.isOutOfStock ? c.error.withValues(alpha: 0.6) : (m.isLowStock ? c.warning.withValues(alpha: 0.5) : c.outlineVariant)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: c.surfaceContainer, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.outlineVariant)),
                child: Icon(Icons.grain_rounded, color: c.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(m.name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: c.onSurface)),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(999)),
                        child: Text(m.statusText, style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 12,
                    children: [
                      Text('الكمية المتاحة: ${num3(m.quantity)} ${m.unit}', style: TextStyle(fontWeight: FontWeight.bold, color: c.onSurface, fontSize: 13)),
                      Text('حد التنبيه: ${num3(m.minAlert)} ${m.unit}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: c.success, side: BorderSide(color: c.success.withValues(alpha: 0.5))),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('+ وارد', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                onPressed: onAdd,
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: c.warning, side: BorderSide(color: c.warning.withValues(alpha: 0.5))),
                icon: const Icon(Icons.remove_rounded, size: 16),
                label: const Text('- صرف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                onPressed: onDeduct,
              ),
              if (admin) ...[
                IconButton(tooltip: 'تعديل', icon: Icon(Icons.edit_outlined, color: c.primary, size: 20), onPressed: onEdit),
                IconButton(tooltip: 'حذف', icon: Icon(Icons.delete_outline_rounded, color: c.error, size: 20), onPressed: onDelete),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
