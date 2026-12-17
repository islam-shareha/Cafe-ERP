import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../services/api.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/brand_footer.dart';

class TenantsScreen extends StatefulWidget {
  const TenantsScreen({super.key});

  @override
  State<TenantsScreen> createState() => _TenantsScreenState();
}

class _TenantsScreenState extends State<TenantsScreen> {
  final _api = Api.instance;
  List<Tenant> _tenants = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await _api.get('/api/tenants') as List;
      _tenants = d.map((e) => Tenant.fromJson(e as Map<String, dynamic>)).toList();
      if (mounted) {
        context.read<AuthState>().loadTenants();
      }
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message, error: true);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _showAddDialog() async {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final taxCtrl = TextEditingController(text: '0.10');
    bool copyMenu = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إضافة فرع / كافيه جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم الفرع (مثال: فرع المهندسين)')),
                const SizedBox(height: 10),
                TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'كود الفرع بالإنجليزية (مثال: mohandessin)')),
                const SizedBox(height: 10),
                TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم هاتف الفرع')),
                const SizedBox(height: 10),
                TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'العنوان')),
                const SizedBox(height: 10),
                TextField(controller: taxCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'نسبة الضريبة (مثال: 0.10)')),
                const SizedBox(height: 10),
                CheckboxListTile(
                  title: const Text('نسخ قائمة المنتجات الأساسية تلقائياً للفرع الجديد', style: TextStyle(fontSize: 13)),
                  value: copyMenu,
                  onChanged: (v) => setDialogState(() => copyMenu = v ?? true),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty || codeCtrl.text.trim().isEmpty) {
                  return snack(context, 'اسم الفرع وكوده مطلوبان', error: true);
                }
                Navigator.pop(ctx);
                await guarded(
                  context,
                  () => _api.post('/api/tenants', {
                    'name': nameCtrl.text.trim(),
                    'code': codeCtrl.text.trim(),
                    'phone': phoneCtrl.text.trim(),
                    'address': addrCtrl.text.trim(),
                    'taxRate': double.tryParse(taxCtrl.text) ?? 0.10,
                    'copyProducts': copyMenu,
                  }),
                  success: 'تم إنشاء الفرع الجديد بنجاح!',
                );
                await _load();
              },
              child: const Text('إضافة الفرع'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteTenant(Tenant t) async {
    if (t.id == 1 || t.code == 'main') {
      return snack(context, 'لا يمكن حذف الفرع الرئيسي الافتراضي للنظام', error: true);
    }
    if (!await confirmDialog(context, 'هل أنت متأكد من حذف فرع "${t.name}" وجميع بياناته؟') || !mounted) return;
    await guarded(context, () => _api.delete('/api/tenants/${t.id}'), success: 'تم حذف الفرع بنجاح');
    await _load();
  }

  Future<void> _switchToTenant(Tenant t) async {
    final auth = context.read<AuthState>();
    await auth.switchTenant(t);
    if (!mounted) return;
    await context.read<CafeState>().bootstrap();
    if (!mounted) return;
    snack(context, 'تم الانتقال إلى فرع: ${t.name}');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final auth = context.watch<AuthState>();

    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: Column(
          children: [
            AppSubPageHeader(
              title: context.tr('إدارة الفروع والكافيهات (Multi-Tenant)', 'Branch & Cafe Management'),
              subtitle: context.tr('التنقل بين الفروع وإضافة فروع جديدة', 'Switch branches and create new outlets'),
              onBack: () => context.canPop() ? context.pop() : context.go('/cafe'),
              actions: [
                IconButton(tooltip: context.tr('تحديث', 'Refresh'), icon: const Icon(Icons.refresh_rounded), onPressed: _load),
                ElevatedButton.icon(
                  onPressed: _showAddDialog,
                  icon: const Icon(Icons.add_business_rounded, size: 17),
                  label: Text(context.tr('إضافة فرع', 'Add Branch')),
                ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Panel(
                          padding: const EdgeInsets.all(20),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('نظام الفروع المتعددة (Multi-Tenancy)', style: TextStyle(color: c.onSurface, fontSize: 18, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 4),
                                  Text('الفرع النشط حالياً: ${auth.tenantName ?? 'الفرع الرئيسي'}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
                                ],
                              ),
                              ElevatedButton.icon(
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('إضافة فرع جديد'),
                                onPressed: _showAddDialog,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_loading)
                          const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
                        else
                          for (final t in _tenants) ...[
                            _TenantCard(
                              tenant: t,
                              isActive: t.id == auth.tenantId,
                              onSwitch: () => _switchToTenant(t),
                              onDelete: () => _deleteTenant(t),
                            ),
                            const SizedBox(height: 12),
                          ],
                        const SizedBox(height: 20),
                        const BrandFooter(),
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
}

class _TenantCard extends StatelessWidget {
  final Tenant tenant;
  final bool isActive;
  final VoidCallback onSwitch;
  final VoidCallback onDelete;

  const _TenantCard({
    required this.tenant,
    required this.isActive,
    required this.onSwitch,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: context.isDarkTheme ? c.surfaceContainer : c.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isActive ? c.primary : c.outlineVariant, width: isActive ? 1.8 : 1),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.storefront_rounded, color: isActive ? c.primary : c.onSurfaceVariant, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Text(tenant.name, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: c.onSurface)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.outlineVariant)),
                    child: Text(tenant.code, style: TextStyle(fontFamily: 'Source Code Pro', fontSize: 12, color: c.primary, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              if (isActive)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: c.successContainer, borderRadius: BorderRadius.circular(999)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded, color: c.onSuccessContainer, size: 16),
                      const SizedBox(width: 5),
                      Text('الفرع النشط', style: TextStyle(color: c.onSuccessContainer, fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ),
                )
              else
                OutlinedButton.icon(
                  icon: const Icon(Icons.sync_rounded, size: 16),
                  label: const Text('التبديل لهذا الفرع'),
                  onPressed: onSwitch,
                ),
            ],
          ),
          Divider(height: 24, color: c.outlineVariant),
          Wrap(
            spacing: 20,
            runSpacing: 8,
            children: [
              _infoItem(c, Icons.people_alt_outlined, 'المستخدمين: ${tenant.usersCount}'),
              _infoItem(c, Icons.inventory_2_outlined, 'الأصناف: ${tenant.productsCount}'),
              _infoItem(c, Icons.receipt_long_outlined, 'إجمالي الفواتير: ${tenant.ordersCount}'),
              if (tenant.phone != null && tenant.phone!.isNotEmpty) _infoItem(c, Icons.phone_outlined, tenant.phone!),
              if (tenant.address != null && tenant.address!.isNotEmpty) _infoItem(c, Icons.location_on_outlined, tenant.address!),
            ],
          ),
          if (tenant.id != 1 && tenant.code != 'main') ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  icon: Icon(Icons.delete_outline_rounded, color: c.error, size: 18),
                  label: Text('حذف الفرع', style: TextStyle(color: c.error)),
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoItem(AppColors c, IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: c.onSurfaceVariant),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
      ],
    );
  }
}
