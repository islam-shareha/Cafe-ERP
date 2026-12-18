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

/// /super-admin : الرابط المنفصل والمخصص حصرياً للسوبر أدمن
class SuperAdminScreen extends StatefulWidget {
  const SuperAdminScreen({super.key});

  @override
  State<SuperAdminScreen> createState() => _SuperAdminScreenState();
}

class _SuperAdminScreenState extends State<SuperAdminScreen> {
  final _api = Api.instance;

  final _loginUser = TextEditingController();
  final _loginPass = TextEditingController();
  bool _loginBusy = false;
  bool _loginHide = true;
  String? _loginError;

  int _activeTab = 0;

  List<AppUser> _users = [];
  List<Tenant> _tenants = [];
  bool _loading = false;
  String? _loadError;

  final _searchCtrl = TextEditingController();
  String _roleFilter = 'all';
  String _statusFilter = 'all';
  int _tenantFilter = 0;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<AuthState>().isSuperAdmin) {
        _loadData();
      }
    });
  }

  @override
  void dispose() {
    _loginUser.dispose();
    _loginPass.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        _api.get('/api/users'),
        _api.get('/api/tenants'),
      ]);

      final usersData = results[0] as List;
      _users = usersData
          .map((e) => AppUser.fromJson(e as Map<String, dynamic>))
          .toList();

      final tenantsData = results[1] as List;
      _tenants = tenantsData
          .map((e) => Tenant.fromJson(e as Map<String, dynamic>))
          .toList();

      if (mounted) {
        context.read<AuthState>().loadTenants();
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _loadError = e.message);
        snack(context, e.message, error: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadError = 'حدث خطأ أثناء تحميل البيانات: $e');
        snack(context, 'تعذر تحميل البيانات من السيرفر', error: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitLogin() async {
    final u = _loginUser.text.trim();
    final p = _loginPass.text;
    if (u.isEmpty || p.isEmpty) {
      setState(() => _loginError = context.tr(
          'يرجى إدخال اسم المستخدم وكلمة المرور',
          'Please enter username and password'));
      return;
    }
    setState(() {
      _loginBusy = true;
      _loginError = null;
    });

    try {
      await context.read<AuthState>().superAdminLogin(u, p);
      await _loadData();
    } on ApiException catch (e) {
      if (mounted) setState(() => _loginError = e.message);
    } catch (_) {
      if (mounted)
        setState(() => _loginError = context.tr(
            'حدث خطأ أثناء الاتصال بالخادم', 'Server connection error'));
    } finally {
      if (mounted) setState(() => _loginBusy = false);
    }
  }

  Future<void> _toggleUserStatus(AppUser user) async {
    final currentUsername = context.read<AuthState>().username;
    if (user.isSuperAdmin) {
      snack(context, 'لا يمكن تعطيل حساب السوبر أدمن', error: true);
      return;
    }
    if (user.username == currentUsername && user.isActive) {
      snack(context, 'لا يمكنك تعطيل حسابك الحالي المسجل به حالياً',
          error: true);
      return;
    }

    final newStatus = !user.isActive;
    final actionText = newStatus ? 'تفعيل' : 'تعطيل';

    final confirmed = await confirmDialog(
      context,
      'هل أنت متأكد من $actionText حساب المستخدم "${user.username}" (${user.roleDisplay})؟\n${newStatus ? 'سيتمكن المستخدم من تسجيل الدخول واستخدام النظام فوراً.' : 'لن يتمكن هذا المستخدم من تسجيل الدخول للنظام نهائياً حتى يتم إعادة تفعيله.'}',
    );
    if (!confirmed || !mounted) return;

    final ok = await guarded(
      context,
      () => _api.put('/api/users/${Uri.encodeComponent(user.username)}/status',
          {'isActive': newStatus}),
      success: newStatus
          ? 'تم تفعيل حساب ${user.username} بنجاح'
          : 'تم تعطيل حساب ${user.username} بنجاح',
    );
    if (ok) await _loadData();
  }

  Future<void> _showAddUserDialog() async {
    final c = context.colors;
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    String selectedRole = 'admin';
    int? selectedTenant = _tenants.isNotEmpty ? _tenants.first.id : null;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.person_add_rounded, color: c.primary),
              const SizedBox(width: 8),
              Text(context.tr('إضافة حساب موظف جديد', 'Add Staff Account'),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 17)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                    controller: userCtrl,
                    decoration: InputDecoration(
                        labelText: context.tr('اسم المستخدم', 'Username'))),
                const SizedBox(height: 12),
                TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: InputDecoration(
                        labelText: context.tr('كلمة المرور', 'Password'))),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  decoration: InputDecoration(
                      labelText: context.tr('رقم الموبايل (مثال: 01012345678)',
                          'Phone (e.g. 01012345678)')),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: selectedRole,
                  items: [
                    DropdownMenuItem(
                        value: 'admin',
                        child: Text(
                            context.tr('أدمن فرع (مدير فرع)', 'Branch Admin'))),
                    DropdownMenuItem(
                        value: 'cashier',
                        child: Text(context.tr('كاشير / موظف بيع', 'Cashier'))),
                  ],
                  onChanged: (v) =>
                      setDState(() => selectedRole = v ?? 'admin'),
                  decoration: InputDecoration(
                      labelText: context.tr('الصلاحية والدور', 'Role')),
                ),
                const SizedBox(height: 14),
                if (_tenants.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: selectedTenant,
                    items: _tenants
                        .map((t) =>
                            DropdownMenuItem(value: t.id, child: Text(t.name)))
                        .toList(),
                    onChanged: (v) => setDState(() => selectedTenant = v),
                    decoration: InputDecoration(
                        labelText: context.tr('الفرع التابع له', 'Branch')),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      context.tr('سيتم تعيين المستخدم للفرع الرئيسي تلقائياً',
                          'User will be assigned to Main Branch automatically'),
                      style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(context.tr('إلغاء', 'Cancel'))),
            ElevatedButton(
              onPressed: () async {
                if (userCtrl.text.trim().isEmpty || passCtrl.text.isEmpty) {
                  return snack(context, 'اسم المستخدم وكلمة المرور مطلوبان',
                      error: true);
                }
                Navigator.pop(ctx);
                final ok = await guarded(
                  context,
                  () => _api.post('/api/users', {
                    'username': userCtrl.text.trim(),
                    'password': passCtrl.text,
                    'phone': phoneCtrl.text.trim(),
                    'role': selectedRole,
                    if (selectedTenant != null) 'tenant_id': selectedTenant,
                  }),
                  success: 'تم إنشاء الحساب بنجاح!',
                );
                if (ok) await _loadData();
              },
              child: Text(context.tr('إنشاء الحساب', 'Create Account')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editUserCredentials(AppUser u) async {
    final c = context.colors;
    final userCtrl = TextEditingController(text: u.username);
    final emailCtrl = TextEditingController(text: u.email ?? '');
    final passCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    bool hidePass = true;
    bool hideConfirm = true;

    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: c.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.manage_accounts_rounded,
                    color: c.primary, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('تعديل بيانات الدخول', 'Edit Credentials'),
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: c.onSurface)),
                    Text('${u.username} (${u.roleDisplay})',
                        style:
                            TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: c.outlineVariant),
                    ),
                    child: Text(
                      'يمكن للسوبر أدمن تحديث اسم المستخدم و/أو كلمة المرور لهذا الحساب.',
                      style: TextStyle(
                          fontSize: 12,
                          color: c.onSurfaceVariant,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(context.tr('اسم المستخدم (Username)', 'Username'),
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: c.onSurface)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: userCtrl,
                    decoration: InputDecoration(
                      prefixIcon:
                          Icon(Icons.person_outline_rounded, color: c.primary),
                      helperText: '3 أحرف على الأقل، بدون مسافات',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                      context.tr('البريد الإلكتروني لاستعادة كلمة المرور',
                          'Password reset email'),
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: c.onSurface)),
                  const SizedBox(height: 6),
                  TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration:
                          const InputDecoration(hintText: 'name@example.com')),
                  const SizedBox(height: 14),
                  Text(context.tr('كلمة المرور الجديدة', 'New Password'),
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: c.onSurface)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: passCtrl,
                    obscureText: hidePass,
                    decoration: InputDecoration(
                      prefixIcon:
                          Icon(Icons.lock_outline_rounded, color: c.primary),
                      hintText: 'اتركها فارغة إذا لم ترد التغيير...',
                      suffixIcon: IconButton(
                        icon: Icon(
                            hidePass
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: c.onSurfaceVariant),
                        onPressed: () => setDState(() => hidePass = !hidePass),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                      context.tr(
                          'تأكيد كلمة المرور الجديدة', 'Confirm New Password'),
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: c.onSurface)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: confirmPassCtrl,
                    obscureText: hideConfirm,
                    decoration: InputDecoration(
                      prefixIcon:
                          Icon(Icons.lock_reset_rounded, color: c.primary),
                      hintText: 'أعد كتابة كلمة المرور للتأكيد...',
                      suffixIcon: IconButton(
                        icon: Icon(
                            hideConfirm
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: c.onSurfaceVariant),
                        onPressed: () =>
                            setDState(() => hideConfirm = !hideConfirm),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.tr('إلغاء', 'Cancel'))),
            ElevatedButton.icon(
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(context.tr('حفظ التعديلات', 'Save Changes')),
              onPressed: () async {
                final newUsername = userCtrl.text.trim();
                final newEmail = emailCtrl.text.trim();
                final newPass = passCtrl.text;
                final confirmPass = confirmPassCtrl.text;

                if (newUsername.length < 3) {
                  return snack(context, 'اسم المستخدم يجب ألا يقل عن 3 أحرف',
                      error: true);
                }
                if (newPass.isNotEmpty) {
                  if (newPass.length < 6) {
                    return snack(context, 'كلمة المرور يجب ألا تقل عن 6 أحرف',
                        error: true);
                  }
                  if (newPass != confirmPass) {
                    return snack(context, 'كلمتا المرور غير متطابقتين',
                        error: true);
                  }
                }
                final usernameChanged = newUsername != u.username;
                final emailChanged = newEmail != (u.email ?? '');
                final passChanged = newPass.isNotEmpty;
                if (!usernameChanged && !emailChanged && !passChanged) {
                  return snack(context,
                      'لم تقم بتغيير اسم المستخدم أو إدخال كلمة مرور جديدة',
                      error: true);
                }

                Navigator.pop(ctx, true);
                final ok = await guarded(
                  context,
                  () => _api.put(
                    '/api/users/${Uri.encodeComponent(u.username)}/credentials',
                    {
                      if (usernameChanged) 'newUsername': newUsername,
                      if (emailChanged) 'email': newEmail,
                      if (passChanged) 'newPassword': newPass,
                    },
                  ),
                  success:
                      'تم تحديث بيانات الدخول للمستخدم (${usernameChanged ? newUsername : u.username}) بنجاح!',
                );
                if (ok) await _loadData();
              },
            ),
          ],
        ),
      ),
    );

    userCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
    confirmPassCtrl.dispose();
  }

  Future<void> _changeUserPassword(AppUser u) async {
    final ctrl = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تغيير كلمة المرور لـ "${u.username}"'),
        content: TextField(
            controller: ctrl,
            obscureText: true,
            decoration:
                const InputDecoration(hintText: 'أدخل كلمة المرور الجديدة...')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('حفظ')),
        ],
      ),
    );
    ctrl.dispose();
    if (value == null || value.isEmpty || !mounted) return;
    await guarded(
      context,
      () => _api.put('/api/users/${Uri.encodeComponent(u.username)}/password',
          {'newPassword': value}),
      success: 'تم تحديث كلمة المرور لـ ${u.username}',
    );
  }

  Future<void> _changeUserBranch(AppUser u) async {
    if (_tenants.isEmpty) {
      snack(context,
          'لا توجد فروع مسجلة حالياً، يمكنك إنشاء فروع من تبويب إدارة الفروع',
          error: true);
      return;
    }
    int chosenTenant = u.tenantId ?? _tenants.first.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: Text('نقل "${u.username}" لفرع آخر'),
          content: DropdownButtonFormField<int>(
            value: chosenTenant,
            items: _tenants
                .map((t) => DropdownMenuItem(value: t.id, child: Text(t.name)))
                .toList(),
            onChanged: (v) => setDState(() => chosenTenant = v ?? chosenTenant),
            decoration: const InputDecoration(labelText: 'اختر الفرع الجديد'),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('نقل الحساب')),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final ok = await guarded(
        context,
        () => _api.put('/api/users/${Uri.encodeComponent(u.username)}/tenant',
            {'tenant_id': chosenTenant}),
        success: 'تم نقل ${u.username} للفرع الجديد بنجاح!',
      );
      if (ok) await _loadData();
    }
  }

  Future<void> _changeUserRole(AppUser u) async {
    if (u.isSuperAdmin) {
      snack(context, 'لا يمكن تغيير صلاحية حساب السوبر أدمن', error: true);
      return;
    }
    final chosenRole = u.role == 'admin' ? 'cashier' : 'admin';
    final roleName = chosenRole == 'admin' ? 'أدمن فرع' : 'كاشير';

    final confirmed = await confirmDialog(context,
        'هل تريد تغيير صلاحية المستخدم "${u.username}" إلى ($roleName)؟');
    if (!confirmed || !mounted) return;

    final ok = await guarded(
      context,
      () => _api.put('/api/users/${Uri.encodeComponent(u.username)}/role',
          {'role': chosenRole}),
      success: 'تم تغيير صلاحية ${u.username} إلى $roleName بنجاح',
    );
    if (ok) await _loadData();
  }

  Future<void> _deleteUser(AppUser u) async {
    if (u.isSuperAdmin) {
      snack(context, 'لا يمكن حذف حساب سوبر أدمن', error: true);
      return;
    }
    if (u.username == context.read<AuthState>().username) {
      snack(context, 'لا يمكنك حذف حسابك الحالي', error: true);
      return;
    }
    if (!await confirmDialog(context,
            'هل تريد حذف حساب المستخدم "${u.username}" نهائياً من النظام؟') ||
        !mounted) return;
    final ok = await guarded(
      context,
      () => _api.delete('/api/users/${Uri.encodeComponent(u.username)}'),
      success: 'تم حذف المستخدم بنجاح',
    );
    if (ok) await _loadData();
  }

  Future<void> _showAddTenantDialog() async {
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
          title: Text(context.tr('إضافة فرع / كافيه جديد', 'Add New Branch')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                        labelText: 'اسم الفرع (مثال: فرع الشيخ زايد)')),
                const SizedBox(height: 10),
                TextField(
                    controller: codeCtrl,
                    decoration: const InputDecoration(
                        labelText: 'كود الفرع بالإنجليزية (مثال: zayed)')),
                const SizedBox(height: 10),
                TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'رقم هاتف الفرع')),
                const SizedBox(height: 10),
                TextField(
                    controller: addrCtrl,
                    decoration: const InputDecoration(labelText: 'العنوان')),
                const SizedBox(height: 10),
                TextField(
                    controller: taxCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'نسبة الضريبة (مثال: 0.10)')),
                const SizedBox(height: 10),
                CheckboxListTile(
                  title: const Text(
                      'نسخ قائمة المنتجات الأساسية تلقائياً للفرع الجديد',
                      style: TextStyle(fontSize: 13)),
                  value: copyMenu,
                  onChanged: (v) => setDialogState(() => copyMenu = v ?? true),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty ||
                    codeCtrl.text.trim().isEmpty) {
                  return snack(context, 'اسم الفرع وكوده مطلوبان', error: true);
                }
                Navigator.pop(ctx);
                final ok = await guarded(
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
                if (ok) await _loadData();
              },
              child: const Text('إنشاء الفرع'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final auth = context.watch<AuthState>();

    // 1. شاشة تسجيل دخول المشرف (مطابقة لتصميم تسجيل دخول المشرف)
    if (!auth.isSuperAdmin) {
      final cardBg = isDark ? c.surfaceContainer : c.surfaceContainerLowest;
      return Scaffold(
        backgroundColor: c.surface,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    minHeight:
                        (constraints.maxHeight - 48).clamp(0, double.infinity)),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                  color: c.primary,
                                  borderRadius: BorderRadius.circular(10)),
                              child: Icon(Icons.coffee_rounded,
                                  size: 20, color: c.onPrimary),
                            ),
                            const SizedBox(width: 8),
                            Text('ASCS Cafe',
                                style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: c.primary)),
                          ],
                        ),
                        const AppPrefsControls(),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 448),
                          child: Container(
                            padding: const EdgeInsets.all(28),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: c.outlineVariant),
                            ),
                            child: AutofillGroup(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Center(
                                    child: Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        color: c.primary,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Icon(
                                          Icons.admin_panel_settings_rounded,
                                          color: c.onPrimary,
                                          size: 26),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    context.tr('تسجيل دخول المشرف',
                                        'Supervisor Sign In'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700,
                                        color: c.onSurface),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    context.tr(
                                        'أدخل بيانات السوبر أدمن للوصول إلى لوحة التراخيص',
                                        'Enter Super Admin credentials to access the licensing console'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontFamily: 'Tajawal',
                                        fontSize: 14,
                                        color: c.onSurfaceVariant),
                                  ),
                                  const SizedBox(height: 22),
                                  Text(context.tr('اسم المستخدم', 'Username'),
                                      style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: c.onSurface)),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _loginUser,
                                    autofillHints: const [
                                      AutofillHints.username
                                    ],
                                    textInputAction: TextInputAction.next,
                                    decoration: InputDecoration(
                                      hintText: context.tr(
                                          'اسم المستخدم', 'Username'),
                                      prefixIcon: Icon(
                                          Icons.admin_panel_settings_outlined,
                                          color: c.onSurfaceVariant,
                                          size: 18),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(context.tr('كلمة المرور', 'Password'),
                                      style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: c.onSurface)),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _loginPass,
                                    obscureText: _loginHide,
                                    autofillHints: const [
                                      AutofillHints.password
                                    ],
                                    onSubmitted: (_) => _submitLogin(),
                                    decoration: InputDecoration(
                                      hintText: context.tr(
                                          'أدخل كلمة مرور السوبر أدمن...',
                                          'Enter Super Admin password...'),
                                      prefixIcon: Icon(
                                          Icons.lock_outline_rounded,
                                          color: c.onSurfaceVariant,
                                          size: 18),
                                      suffixIcon: IconButton(
                                        icon: Icon(
                                            _loginHide
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                            color: c.onSurfaceVariant,
                                            size: 18),
                                        onPressed: () => setState(
                                            () => _loginHide = !_loginHide),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  if (_loginError != null)
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 14),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF421015)
                                            : const Color(0xFFFEE2E2),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                            color:
                                                c.error.withValues(alpha: 0.5)),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(Icons.error_outline_rounded,
                                              color: c.error, size: 18),
                                          const SizedBox(width: 8),
                                          Expanded(
                                              child: Text(_loginError!,
                                                  style: TextStyle(
                                                      color: c.error,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 13))),
                                        ],
                                      ),
                                    ),
                                  SizedBox(
                                    height: 48,
                                    child: ElevatedButton(
                                      onPressed:
                                          _loginBusy ? null : _submitLogin,
                                      child: _loginBusy
                                          ? SizedBox(
                                              height: 20,
                                              width: 20,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: c.onPrimary))
                                          : Text(context.tr('دخول لوحة التحكم',
                                              'Enter Control Panel')),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  OutlinedButton.icon(
                                    onPressed: () => context.go('/login'),
                                    icon: const Icon(Icons.arrow_back_rounded,
                                        size: 18),
                                    label: Text(context.tr(
                                        'الذهاب لتسجيل الدخول العادي',
                                        'Go to Standard Login')),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Text(
                      'ASCS Cafe • Super Admin Portal',
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    // 2. لوحة تحكم السوبر أدمن بالهيدر الأفقي الموحد
    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: c.surfaceContainerLow,
                border: Border(bottom: BorderSide(color: c.outlineVariant)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                                color: c.primary,
                                borderRadius: BorderRadius.circular(10)),
                            child: Icon(Icons.coffee_rounded,
                                size: 20, color: c.onPrimary),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('ASCS Cafe',
                                  style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: c.primary)),
                              Text(
                                  context.tr('لوحة السوبر أدمن',
                                      'Super Admin Console'),
                                  style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 12,
                                      color: c.onSurfaceVariant)),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: c.surfaceContainer,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: c.outlineVariant),
                        ),
                        child: Wrap(
                          spacing: 4,
                          children: [
                            _tabPill(0, Icons.people_alt_rounded,
                                '${context.tr('المستخدمين', 'Users')} (${_users.length})'),
                            _tabPill(1, Icons.hub_outlined,
                                '${context.tr('الفروع', 'Branches')} (${_tenants.length})'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _loadData,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: Text(context.tr('تحديث', 'Refresh')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => context.go('/cafe'),
                        icon: const Icon(Icons.point_of_sale_rounded, size: 16),
                        label: Text(context.tr('الكاشير POS', 'Cashier POS')),
                      ),
                      const AppPrefsControls(),
                      IconButton(
                        tooltip: context.tr('تسجيل الخروج', 'Sign Out'),
                        icon: Icon(Icons.logout_rounded, color: c.error),
                        onPressed: () async => auth.logout(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : (_activeTab == 0
                      ? _buildAllUsersTab()
                      : _buildTenantsTab()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabPill(int index, IconData icon, String label) {
    final c = context.colors;
    final selected = _activeTab == index;
    return Material(
      color: selected ? c.primary : Colors.transparent,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => setState(() => _activeTab = index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 16, color: selected ? c.onPrimary : c.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? c.onPrimary : c.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAllUsersTab() {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final q = _searchCtrl.text.trim().toLowerCase();
    final filteredUsers = _users.where((u) {
      if (q.isNotEmpty) {
        final mName = u.username.toLowerCase().contains(q);
        final mPhone = (u.phone ?? '').toLowerCase().contains(q);
        final mTenant = (u.tenantName ?? '').toLowerCase().contains(q);
        if (!mName && !mPhone && !mTenant) return false;
      }
      if (_roleFilter == 'admin' && u.role != 'admin') return false;
      if (_roleFilter == 'cashier' && !u.isCashier) return false;
      if (_roleFilter == 'super_admin' && !u.isSuperAdmin) return false;
      if (_statusFilter == 'active' && !u.isActive) return false;
      if (_statusFilter == 'inactive' && u.isActive) return false;
      if (_tenantFilter != 0 && u.tenantId != _tenantFilter) return false;
      return true;
    }).toList();

    final activeCount = _users.where((u) => u.isActive).length;
    final inactiveCount = _users.where((u) => !u.isActive).length;
    final adminsCount = _users.where((u) => u.role == 'admin').length;
    final cashiersCount = _users.where((u) => u.isCashier).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Page Header
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 12,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('إدارة تراخيص الأجهزة وحسابات المستخدمين',
                            'Device Licenses & Staff Accounts'),
                        style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: c.onSurface),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.tr(
                            'التحكم الشامل في حسابات الموظفين، الصلاحيات، وتوزيع الفروع',
                            'Manage staff accounts, roles, and branch assignments'),
                        style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 14,
                            color: c.onSurfaceVariant),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: _showAddUserDialog,
                    icon: const Icon(Icons.person_add_rounded, size: 18),
                    label: Text(context.tr(
                        'إضافة حساب موظف جديد', 'Add Staff Account')),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              if (_loadError != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF421015)
                        : const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.error.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.cloud_off_rounded, color: c.error, size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(_loadError!,
                              style: TextStyle(
                                  color: c.error,
                                  fontWeight: FontWeight.w600))),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: c.error,
                            foregroundColor: c.onError),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: Text(context.tr('إعادة المحاولة', 'Retry')),
                        onPressed: _loadData,
                      ),
                    ],
                  ),
                ),

              // 5 KPI Cards (matching HTML grid-cols-5)
              LayoutBuilder(
                builder: (context, box) {
                  final cols =
                      box.maxWidth >= 900 ? 5 : (box.maxWidth >= 560 ? 3 : 2);
                  final width = (box.maxWidth - (cols - 1) * 12) / cols;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _kpiCard(
                          width,
                          context.tr('إجمالي الحسابات', 'Total Accounts'),
                          '${_users.length}',
                          c.primary),
                      _kpiCard(
                          width,
                          context.tr('الحسابات المفعلة', 'Active Accounts'),
                          '$activeCount',
                          c.success),
                      _kpiCard(
                          width,
                          context.tr('الحسابات المعطلة', 'Disabled'),
                          '$inactiveCount',
                          c.error),
                      _kpiCard(
                          width,
                          context.tr('مشرفين الفروع', 'Branch Admins'),
                          '$adminsCount',
                          c.secondary),
                      _kpiCard(width, context.tr('موظفي الكاشير', 'Cashiers'),
                          '$cashiersCount', c.onSurface),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),

              // Search + Directory Panel
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr('سجل مستخدمي وموظفي النظام',
                                  'System Users & Staff Directory'),
                              style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: c.onSurface),
                            ),
                            Text(
                              context.tr(
                                  'تعديل أسماء المستخدمين، تغيير كلمات المرور، أو تعطيل صلاحيات الدخول',
                                  'Update usernames, reset passwords, or toggle login permissions'),
                              style: TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 13,
                                  color: c.onSurfaceVariant),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _filterChip(
                                context.tr('الكل', 'All'),
                                _roleFilter == 'all',
                                () => setState(() => _roleFilter = 'all')),
                            _filterChip(
                                context.tr('المشرفين (Admin)', 'Admins'),
                                _roleFilter == 'admin',
                                () => setState(() => _roleFilter = 'admin')),
                            _filterChip(
                                context.tr('الكاشير (Cashier)', 'Cashiers'),
                                _roleFilter == 'cashier',
                                () => setState(() => _roleFilter = 'cashier')),
                            _filterChip(
                                context.tr('سوبر أدمن', 'Super Admin'),
                                _roleFilter == 'super_admin',
                                () => setState(
                                    () => _roleFilter = 'super_admin')),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Divider(color: c.outlineVariant, height: 1),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        SizedBox(
                          width: 340,
                          child: TextField(
                            controller: _searchCtrl,
                            decoration: InputDecoration(
                              hintText: context.tr(
                                  'بحث باسم المستخدم أو الهاتف أو الفرع...',
                                  'Search username, phone, or branch...'),
                              prefixIcon: Icon(Icons.search_rounded,
                                  color: c.onSurfaceVariant, size: 18),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () => _searchCtrl.clear())
                                  : null,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: DropdownButtonFormField<int>(
                            value: _tenantFilter,
                            items: [
                              DropdownMenuItem(
                                  value: 0,
                                  child: Text(
                                      context.tr('كل الفروع', 'All Branches'))),
                              ..._tenants.map((t) => DropdownMenuItem(
                                  value: t.id, child: Text(t.name))),
                            ],
                            onChanged: (v) =>
                                setState(() => _tenantFilter = v ?? 0),
                          ),
                        ),
                        _filterChip(
                            '${context.tr('الكل', 'All')} (${_users.length})',
                            _statusFilter == 'all',
                            () => setState(() => _statusFilter = 'all')),
                        _filterChip(
                            '${context.tr('مفعل', 'Active')} ($activeCount)',
                            _statusFilter == 'active',
                            () => setState(() => _statusFilter = 'active')),
                        _filterChip(
                            '${context.tr('معطل', 'Disabled')} ($inactiveCount)',
                            _statusFilter == 'inactive',
                            () => setState(() => _statusFilter = 'inactive')),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (filteredUsers.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Center(
                          child: Text(
                            context.tr('لا يوجد مستخدمين مطابقين لمعايير البحث',
                                'No matching users found'),
                            style: TextStyle(
                                color: c.onSurfaceVariant,
                                fontSize: 15,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      )
                    else
                      for (final user in filteredUsers) _buildUserCard(user),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const BrandFooter(logoHeight: 54),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kpiCard(double width, String label, String value, Color valueColor) {
    final c = context.colors;
    return SizedBox(
      width: width,
      child: Panel(
        padding: const EdgeInsets.all(16),
        radius: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.onSurfaceVariant)),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: valueColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, bool isSelected, VoidCallback onTap) {
    final c = context.colors;
    final bg = isSelected
        ? c.primary
        : (context.isDarkTheme
            ? c.surfaceContainerHigh
            : c.surfaceContainerLow);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: isSelected ? c.primary : c.outlineVariant),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            color: isSelected ? c.onPrimary : c.onSurfaceVariant,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildUserCard(AppUser user) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final currentUsername = context.read<AuthState>().username;
    final isRootAdmin = user.isSuperAdmin;
    final isSelf = user.username == currentUsername;
    final isProtected = isRootAdmin || isSelf;
    final cardBg = isDark ? c.surfaceContainerHigh : c.surfaceContainerLow;
    final initial = user.username.isNotEmpty
        ? user.username.substring(0, 1).toUpperCase()
        : 'U';

    final (roleBg, roleFg) = user.isSuperAdmin
        ? (c.warningContainer, c.onWarningContainer)
        : (user.role == 'admin'
            ? (c.secondaryContainer, c.onSecondaryContainer)
            : (
                isDark ? c.surfaceContainer : c.surfaceContainerLowest,
                c.onSurface
              ));

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: user.isActive
                ? c.outlineVariant
                : c.error.withValues(alpha: 0.55)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: user.isSuperAdmin ? c.primary : roleBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.outlineVariant),
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: user.isSuperAdmin ? c.onPrimary : roleFg,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.username,
                    style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: c.onSurface),
                  ),
                  Text(
                    '${user.phone != null && user.phone!.isNotEmpty ? '${context.tr('هاتف', 'Phone')}: ${user.phone} • ' : ''}${user.email != null && user.email!.isNotEmpty ? '${context.tr('البريد', 'Email')}: ${user.email} • ' : ''}${context.tr('الفرع', 'Branch')}: ${user.tenantName ?? context.tr('الفرع الرئيسي', 'Main Branch')}',
                    style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: c.onSurfaceVariant),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: roleBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: c.outlineVariant)),
                child: Text(user.roleDisplay,
                    style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: roleFg)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: user.isActive
                      ? c.successContainer
                      : (isDark
                          ? const Color(0xFF421015)
                          : const Color(0xFFFEE2E2)),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  user.isActive
                      ? context.tr('مفعّل', 'Active')
                      : context.tr('معطّل', 'Disabled'),
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: user.isActive ? c.onSuccessContainer : c.error,
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: () => _editUserCredentials(user),
                child: Text(context.tr('تعديل البيانات', 'Edit')),
              ),
              if (!isProtected)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: user.isActive ? c.error : c.success,
                    side: BorderSide(
                        color: (user.isActive ? c.error : c.success)
                            .withValues(alpha: 0.5)),
                  ),
                  onPressed: () => _toggleUserStatus(user),
                  child: Text(user.isActive
                      ? context.tr('تعطيل', 'Disable')
                      : context.tr('تفعيل', 'Enable')),
                ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert_rounded, color: c.onSurfaceVariant),
                onSelected: (val) {
                  if (val == 'edit_creds') _editUserCredentials(user);
                  if (val == 'pass') _changeUserPassword(user);
                  if (val == 'branch') _changeUserBranch(user);
                  if (val == 'role') _changeUserRole(user);
                  if (val == 'del') _deleteUser(user);
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                      value: 'edit_creds',
                      child: Text(context.tr('تعديل اسم المستخدم وكلمة المرور',
                          'Edit username & password'))),
                  PopupMenuItem(
                      value: 'pass',
                      child: Text(context.tr(
                          'تغيير كلمة المرور فقط', 'Change password only'))),
                  if (!user.isSuperAdmin && _tenants.isNotEmpty)
                    PopupMenuItem(
                        value: 'branch',
                        child: Text(context.tr(
                            'نقل لفرع آخر', 'Move to another branch'))),
                  if (!user.isSuperAdmin)
                    PopupMenuItem(
                      value: 'role',
                      child: Text(user.role == 'admin'
                          ? context.tr('تحويل لكاشير', 'Demote to Cashier')
                          : context.tr('ترقية لأدمن فرع', 'Promote to Admin')),
                    ),
                  if (!isProtected)
                    PopupMenuItem(
                      value: 'del',
                      child: Text(
                          context.tr('حذف الحساب نهائياً', 'Delete Account'),
                          style: TextStyle(color: c.error)),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTenantsTab() {
    final c = context.colors;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            context.tr(
                                'إدارة الفروع والكافيهات (Multi-Tenancy)',
                                'Branch & Cafe Management'),
                            style: TextStyle(
                                color: c.onSurface,
                                fontSize: 18,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(
                            context.tr(
                                'كل فرع لديه قاعدة بيانات منفصلة للطلبات والمنتجات والشيفتات والكاشير.',
                                'Each branch has isolated orders, menu, shifts, and staff.'),
                            style: TextStyle(
                                color: c.onSurfaceVariant, fontSize: 13)),
                      ],
                    ),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.add_business_rounded, size: 18),
                      label: Text(context.tr('إضافة فرع جديد', 'Add Branch')),
                      onPressed: _showAddTenantDialog,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (_tenants.isEmpty)
                Panel(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                        context.tr('لا توجد فروع مسجلة حالياً',
                            'No branches registered yet'),
                        style:
                            TextStyle(color: c.onSurfaceVariant, fontSize: 15)),
                  ),
                )
              else
                for (final t in _tenants)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel(
                      padding: const EdgeInsets.all(16),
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
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                    color: c.surfaceContainerHigh,
                                    borderRadius: BorderRadius.circular(12)),
                                child: Icon(Icons.storefront_rounded,
                                    color: c.primary, size: 24),
                              ),
                              const SizedBox(width: 14),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t.name,
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16,
                                          color: c.onSurface)),
                                  Text(
                                    'كود: ${t.code} • الضريبة: ${(t.taxRate * 100).toInt()}% • ${t.phone ?? 'بدون هاتف'}',
                                    style: TextStyle(
                                        color: c.onSurfaceVariant,
                                        fontSize: 12),
                                  ),
                                  if (t.address != null &&
                                      t.address!.isNotEmpty)
                                    Text(t.address!,
                                        style: TextStyle(
                                            color: c.onSurfaceVariant,
                                            fontSize: 11)),
                                ],
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            children: [
                              Chip(
                                  label: Text(
                                      '${t.usersCount} ${context.tr('موظف', 'staff')}')),
                              Chip(
                                  label: Text(
                                      '${t.productsCount} ${context.tr('منتج', 'items')}')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              const SizedBox(height: 20),
              const BrandFooter(logoHeight: 54),
            ],
          ),
        ),
      ),
    );
  }
}
