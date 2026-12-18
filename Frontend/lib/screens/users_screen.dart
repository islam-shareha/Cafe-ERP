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

/// /users : إدارة المستخدمين والكاشير
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _api = Api.instance;
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  String _role = 'cashier';
  int? _selectedTenantId;
  List<AppUser> _users = [];
  List<Tenant> _tenants = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final auth = context.read<AuthState>();
      final futures = <Future<dynamic>>[_api.get('/api/users')];
      if (auth.isSuperAdmin) futures.add(_api.get('/api/tenants'));

      final results = await Future.wait(futures);
      _users = (results[0] as List)
          .map((e) => AppUser.fromJson(e as Map<String, dynamic>))
          .toList();

      if (results.length > 1) {
        _tenants = (results[1] as List)
            .map((e) => Tenant.fromJson(e as Map<String, dynamic>))
            .toList();
        if (_tenants.isNotEmpty && _selectedTenantId == null) {
          _selectedTenantId = auth.tenantId ?? _tenants.first.id;
        }
      }
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message, error: true);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _add() async {
    if (_user.text.trim().isEmpty || _pass.text.isEmpty) {
      return snack(context, 'اسم المستخدم وكلمة المرور مطلوبين', error: true);
    }
    final auth = context.read<AuthState>();
    final body = {
      'username': _user.text.trim(),
      'password': _pass.text,
      'phone': _phone.text.trim(),
      'email': _email.text.trim(),
      'role': _role,
      if (auth.isSuperAdmin && _selectedTenantId != null)
        'tenant_id': _selectedTenantId,
    };

    final ok = await guarded(context, () => _api.post('/api/users', body),
        success: 'تم إضافة الحساب بنجاح!');
    if (ok) {
      _user.clear();
      _pass.clear();
      _phone.clear();
      _email.clear();
      await _load();
    }
  }

  Future<void> _changeRole(AppUser u, String role) async {
    await guarded(
      context,
      () => _api.put(
          '/api/users/${Uri.encodeComponent(u.username)}/role', {'role': role}),
      success: 'تم تغيير صلاحية ${u.username} بنجاح',
    );
    await _load();
  }

  Future<void> _changeBranch(AppUser u) async {
    int? chosenTenant = u.tenantId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: Text('نقل "${u.username}" إلى فرع آخر'),
          content: DropdownButtonFormField<int>(
            value: chosenTenant,
            items: _tenants
                .map((t) => DropdownMenuItem(value: t.id, child: Text(t.name)))
                .toList(),
            onChanged: (v) => setDState(() => chosenTenant = v),
            decoration: const InputDecoration(labelText: 'اختر الفرع الجديد'),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('نقل المستخدم')),
          ],
        ),
      ),
    );

    if (confirmed == true && chosenTenant != null && mounted) {
      await guarded(
        context,
        () => _api.put('/api/users/${Uri.encodeComponent(u.username)}/tenant',
            {'tenant_id': chosenTenant}),
        success: 'تم نقل ${u.username} بنجاح!',
      );
      await _load();
    }
  }

  Future<void> _editCredentials(AppUser u) async {
    final colors = context.colors;
    final userCtrl = TextEditingController(text: u.username);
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
                    color: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.manage_accounts_rounded,
                    color: colors.primary, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('تعديل بيانات الدخول',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: colors.onSurface)),
                    Text('${u.username} (${u.roleDisplay})',
                        style: TextStyle(
                            fontSize: 12, color: colors.onSurfaceVariant)),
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
                  Text('اسم المستخدم (Username)',
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: colors.onSurface)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: userCtrl,
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.person_outline_rounded,
                          color: colors.primary),
                      helperText: '3 أحرف على الأقل',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('كلمة المرور الجديدة',
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: colors.onSurface)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: passCtrl,
                    obscureText: hidePass,
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.lock_outline_rounded,
                          color: colors.primary),
                      hintText: 'اتركها فارغة إذا لم ترد التغيير...',
                      suffixIcon: IconButton(
                        icon: Icon(
                            hidePass
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: colors.onSurfaceVariant),
                        onPressed: () => setDState(() => hidePass = !hidePass),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('تأكيد كلمة المرور الجديدة',
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: colors.onSurface)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: confirmPassCtrl,
                    obscureText: hideConfirm,
                    decoration: InputDecoration(
                      prefixIcon:
                          Icon(Icons.lock_reset_rounded, color: colors.primary),
                      hintText: 'أعد كتابة كلمة المرور...',
                      suffixIcon: IconButton(
                        icon: Icon(
                            hideConfirm
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: colors.onSurfaceVariant),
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
                child: const Text('إلغاء')),
            ElevatedButton.icon(
              icon: const Icon(Icons.save_rounded, size: 17),
              label: const Text('حفظ التعديلات'),
              onPressed: () async {
                final newUsername = userCtrl.text.trim();
                final newPass = passCtrl.text;
                final confirmPass = confirmPassCtrl.text;
                if (newUsername.length < 3) {
                  return snack(context, 'اسم المستخدم يجب ألا يقل عن 3 أحرف',
                      error: true);
                }
                if (newPass.isNotEmpty &&
                    (newPass.length < 6 || newPass != confirmPass)) {
                  return snack(context, 'تأكد من طول كلمة المرور وتطابقها',
                      error: true);
                }
                final usernameChanged = newUsername != u.username;
                final passChanged = newPass.isNotEmpty;
                if (!usernameChanged && !passChanged) return;
                Navigator.pop(ctx, true);
                final ok = await guarded(
                  context,
                  () => _api.put(
                      '/api/users/${Uri.encodeComponent(u.username)}/credentials',
                      {
                        if (usernameChanged) 'newUsername': newUsername,
                        if (passChanged) 'newPassword': newPass,
                      }),
                  success: 'تم تحديث بيانات الدخول بنجاح!',
                );
                if (ok) await _load();
              },
            ),
          ],
        ),
      ),
    );

    userCtrl.dispose();
    passCtrl.dispose();
    confirmPassCtrl.dispose();
  }

  Future<void> _changePassword(AppUser u) async {
    final auth = context.read<AuthState>();
    if (!auth.isSuperAdmin) {
      snack(context,
          'عذراً، تعديل بيانات الدخول وكلمات المرور مخصص حصرياً للسوبر أدمن',
          error: true);
      return;
    }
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
        success: 'تم تحديث كلمة المرور');
  }

  Future<void> _changePhone(AppUser u) async {
    final ctrl = TextEditingController(text: u.phone ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('رقم الموبايل لـ "${u.username}"'),
        content: TextField(
            controller: ctrl,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration:
                const InputDecoration(hintText: 'اتركه فاضي لمسح الرقم')),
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
    if (value == null || !mounted) return;
    await guarded(
        context,
        () => _api.put('/api/users/${Uri.encodeComponent(u.username)}/phone',
            {'phone': value}),
        success: 'تم تحديث رقم الموبايل');
    await _load();
  }

  Future<void> _changeEmail(AppUser u) async {
    final ctrl = TextEditingController(text: u.email ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('البريد الإلكتروني لـ "${u.username}"'),
        content: TextField(
            controller: ctrl,
            keyboardType: TextInputType.emailAddress,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(hintText: 'name@example.com')),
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
    if (value == null || !mounted) return;
    await guarded(
        context,
        () => _api.put('/api/users/${Uri.encodeComponent(u.username)}/email',
            {'email': value}),
        success: 'تم تحديث البريد الإلكتروني');
    await _load();
  }

  Future<void> _toggleStatus(AppUser u) async {
    final newStatus = !u.isActive;
    final text = newStatus ? 'تفعيل' : 'تعطيل';
    if (!await confirmDialog(
            context, 'هل تريد $text حساب المستخدم "${u.username}"؟') ||
        !mounted) return;
    final ok = await guarded(
      context,
      () => _api.put('/api/users/${Uri.encodeComponent(u.username)}/status',
          {'isActive': newStatus}),
      success: newStatus
          ? 'تم تفعيل حساب ${u.username}'
          : 'تم تعطيل حساب ${u.username}',
    );
    if (ok) await _load();
  }

  Future<void> _delete(AppUser u) async {
    if (!await confirmDialog(context,
            'هل تريد حذف المستخدم "${u.username}" نهائياً من النظام؟') ||
        !mounted) return;
    await guarded(context,
        () => _api.delete('/api/users/${Uri.encodeComponent(u.username)}'),
        success: 'تم الحذف');
    await _load();
  }

  Widget _label(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 5),
        child: Text(t,
            style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: context.colors.onSurface)),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final auth = context.watch<AuthState>();

    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: Column(
          children: [
            AppSubPageHeader(
              title:
                  context.tr('إدارة المستخدمين والكاشير', 'Users & Cashiers'),
              subtitle: context.tr(
                  'إضافة حسابات الكاشير والمشرفين والتحكم في الصلاحيات',
                  'Manage staff accounts and roles'),
              onBack: () =>
                  context.canPop() ? context.pop() : context.go('/cafe'),
              actions: [
                IconButton(
                    tooltip: context.tr('تحديث', 'Refresh'),
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: _load),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 880),
                    child: Column(children: [
                      Panel(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('إضافة مستخدم أو كاشير جديد',
                                  style: TextStyle(
                                      color: c.onSurface,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold)),
                              _label(context, 'اسم المستخدم الجديد'),
                              TextField(
                                  controller: _user,
                                  decoration: const InputDecoration(
                                      hintText: 'أدخل اسم المستخدم...')),
                              _label(context, 'كلمة المرور'),
                              TextField(
                                  controller: _pass,
                                  obscureText: true,
                                  decoration: const InputDecoration(
                                      hintText: 'أدخل كلمة المرور...')),
                              _label(context,
                                  'رقم الموبايل (لاستعادة كلمة المرور)'),
                              TextField(
                                  controller: _phone,
                                  keyboardType: TextInputType.phone,
                                  textDirection: TextDirection.ltr,
                                  textAlign: TextAlign.right,
                                  decoration: const InputDecoration(
                                      hintText: 'مثال: 01012345678')),
                              _label(context,
                                  'البريد الإلكتروني لاستعادة كلمة المرور'),
                              TextField(
                                  controller: _email,
                                  keyboardType: TextInputType.emailAddress,
                                  textDirection: TextDirection.ltr,
                                  decoration: const InputDecoration(
                                      hintText: 'name@example.com')),
                              _label(context, 'صلاحية الحساب'),
                              DropdownButtonFormField<String>(
                                value: _role,
                                items: [
                                  const DropdownMenuItem(
                                      value: 'cashier',
                                      child: Text(
                                          'كاشير (صلاحيات الكاشير والـ POS)')),
                                  const DropdownMenuItem(
                                      value: 'admin',
                                      child: Text(
                                          'أدمن فرع (إدارة المخزن والأسعار والفواتير)')),
                                  if (auth.isSuperAdmin)
                                    const DropdownMenuItem(
                                        value: 'super_admin',
                                        child: Text(
                                            'سوبر أدمن (تحكم كامل بجميع الفروع)')),
                                ],
                                onChanged: (v) =>
                                    setState(() => _role = v ?? _role),
                              ),
                              if (auth.isSuperAdmin && _tenants.isNotEmpty) ...[
                                _label(context, 'الفرع / الكافيه المخصص له'),
                                DropdownButtonFormField<int>(
                                  value: _selectedTenantId ?? _tenants.first.id,
                                  items: _tenants
                                      .map((t) => DropdownMenuItem(
                                          value: t.id, child: Text(t.name)))
                                      .toList(),
                                  onChanged: (v) =>
                                      setState(() => _selectedTenantId = v),
                                ),
                              ],
                              const SizedBox(height: 18),
                              ElevatedButton.icon(
                                icon: const Icon(Icons.person_add_rounded,
                                    size: 18),
                                onPressed: _add,
                                label: const Text('حفظ الحساب في الداتابيز'),
                              ),
                            ]),
                      ),
                      const SizedBox(height: 16),
                      Panel(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('حسابات المستخدمين والكاشير',
                                      style: TextStyle(
                                          color: c.onSurface,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold)),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                        color: c.surfaceContainerHigh,
                                        borderRadius:
                                            BorderRadius.circular(999)),
                                    child: Text('${_users.length} مستخدم',
                                        style: TextStyle(
                                            color: c.primary,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (_loading)
                                const Padding(
                                    padding: EdgeInsets.all(20),
                                    child: Center(
                                        child: CircularProgressIndicator())),
                              for (final u in _users)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: u.isActive
                                        ? (isDark
                                            ? c.surfaceContainerHigh
                                            : c.surfaceContainerLow)
                                        : (isDark
                                            ? const Color(0xFF421015)
                                            : const Color(0xFFFFF1F2)),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: u.isActive
                                            ? c.outlineVariant
                                            : c.error.withValues(alpha: 0.5)),
                                  ),
                                  child: Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 12,
                                    runSpacing: 8,
                                    children: [
                                      Wrap(
                                        spacing: 12,
                                        runSpacing: 6,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          SizedBox(
                                            width: 170,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Text(u.username,
                                                        style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.bold,
                                                            fontSize: 15,
                                                            color: u.isActive
                                                                ? c.onSurface
                                                                : c.error)),
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 8,
                                                          vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: u.isActive
                                                            ? c.successContainer
                                                            : (isDark
                                                                ? const Color(
                                                                    0xFF421015)
                                                                : const Color(
                                                                    0xFFFEE2E2)),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(999),
                                                      ),
                                                      child: Text(
                                                        u.isActive
                                                            ? 'مفعل'
                                                            : 'معطل',
                                                        style: TextStyle(
                                                            color: u.isActive
                                                                ? c
                                                                    .onSuccessContainer
                                                                : c.error,
                                                            fontSize: 10,
                                                            fontWeight:
                                                                FontWeight
                                                                    .bold),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                Text(
                                                  u.roleDisplay,
                                                  style: TextStyle(
                                                      color: u.isSuperAdmin
                                                          ? c.secondary
                                                          : (u.isAdmin
                                                              ? c.primary
                                                              : c
                                                                  .onSurfaceVariant),
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (auth.isSuperAdmin &&
                                              u.tenantName != null)
                                            InkWell(
                                              onTap: () => _changeBranch(u),
                                              child: Chip(
                                                label: Text(u.tenantName!,
                                                    style: TextStyle(
                                                        fontSize: 11,
                                                        color: c.onSurface,
                                                        fontWeight:
                                                            FontWeight.bold)),
                                                avatar: Icon(
                                                    Icons.store_rounded,
                                                    size: 14,
                                                    color: c.primary),
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                            ),
                                          Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(u.phone ?? '—',
                                                      style: TextStyle(
                                                          color: u.phone == null
                                                              ? c.onSurfaceVariant
                                                              : c.onSurface,
                                                          fontSize: 13)),
                                                  IconButton(
                                                      tooltip: 'تعديل الرقم',
                                                      icon: const Icon(
                                                          Icons
                                                              .phone_iphone_rounded,
                                                          size: 18),
                                                      onPressed: () =>
                                                          _changePhone(u)),
                                                ]),
                                          ),
                                          Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(u.email ?? '—',
                                                      style: TextStyle(
                                                          color: u.email == null
                                                              ? c.onSurfaceVariant
                                                              : c.onSurface,
                                                          fontSize: 12)),
                                                  IconButton(
                                                      tooltip:
                                                          'تعديل البريد الإلكتروني',
                                                      icon: const Icon(
                                                          Icons.email_outlined,
                                                          size: 18),
                                                      onPressed: () =>
                                                          _changeEmail(u)),
                                                ]),
                                          ),
                                        ],
                                      ),
                                      Wrap(
                                        spacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          if (!u.isSuperAdmin)
                                            IconButton(
                                              tooltip: u.isActive
                                                  ? 'تعطيل الحساب'
                                                  : 'تفعيل الحساب',
                                              icon: Icon(
                                                  u.isActive
                                                      ? Icons.block_rounded
                                                      : Icons
                                                          .check_circle_outline_rounded,
                                                  color: u.isActive
                                                      ? c.error
                                                      : c.success,
                                                  size: 20),
                                              onPressed: () => _toggleStatus(u),
                                            ),
                                          if (auth.isSuperAdmin)
                                            IconButton(
                                              tooltip:
                                                  'تعديل اسم المستخدم وكلمة المرور',
                                              icon: Icon(
                                                  Icons.manage_accounts_rounded,
                                                  color: c.primary,
                                                  size: 22),
                                              onPressed: () =>
                                                  _editCredentials(u),
                                            ),
                                          IconButton(
                                            tooltip: 'تغيير كلمة المرور',
                                            icon: Icon(Icons.lock_reset_rounded,
                                                color: c.onSurfaceVariant,
                                                size: 20),
                                            onPressed: () => _changePassword(u),
                                          ),
                                          if (u.isSuperAdmin)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 8),
                                              child: Text('سوبر أدمن',
                                                  style: TextStyle(
                                                      color: c.primary,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 12)),
                                            )
                                          else ...[
                                            if (auth.isSuperAdmin)
                                              DropdownButton<String>(
                                                value: u.role == 'employee'
                                                    ? 'cashier'
                                                    : u.role,
                                                underline: const SizedBox(),
                                                dropdownColor:
                                                    c.surfaceContainer,
                                                items: const [
                                                  DropdownMenuItem(
                                                      value: 'cashier',
                                                      child: Text('كاشير')),
                                                  DropdownMenuItem(
                                                      value: 'admin',
                                                      child: Text('أدمن')),
                                                  DropdownMenuItem(
                                                      value: 'super_admin',
                                                      child: Text('سوبر أدمن')),
                                                ],
                                                onChanged: (v) {
                                                  if (v != null && v != u.role)
                                                    _changeRole(u, v);
                                                },
                                              ),
                                            IconButton(
                                                tooltip: 'حذف الحساب',
                                                icon: Icon(
                                                    Icons
                                                        .delete_outline_rounded,
                                                    color: c.error),
                                                onPressed: () => _delete(u)),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                            ]),
                      ),
                      const SizedBox(height: 20),
                      const BrandFooter(),
                    ]),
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
