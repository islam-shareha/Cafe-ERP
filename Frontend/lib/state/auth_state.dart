import 'package:flutter/foundation.dart';
import '../config.dart';
import '../models.dart';
import '../services/api.dart';

class AuthState extends ChangeNotifier {
  String? username;
  String? role;
  int? tenantId;
  String? tenantName;
  UserPermissions permissions = const UserPermissions();
  List<Tenant> tenants = [];
  Tenant? currentTenant;

  AuthState() {
    Api.instance.onUnauthorized = _expired;
  }

  bool get loggedIn => username != null;
  bool get isSuperAdmin => role == 'super_admin' || username?.trim().toLowerCase() == AppConfig.mainAdmin;
  bool get isAdmin => role == 'admin' || isSuperAdmin;
  bool get isCashier => role == 'cashier' || role == 'employee';
  bool hasPermission(String key) => isAdmin || permissions.allows(key);

  /// استرجاع الجلسة المحفوظة
  Future<void> restore() async {
    await Api.instance.init();
    try {
      final d = await Api.instance.get('/api/me');
      username = d['username'] as String?;
      role = d['role'] as String?;
      tenantId = d['tenantId'] as int?;
      tenantName = d['tenantName'] as String?;
      permissions = UserPermissions.fromJson(d['permissions'], role: role ?? 'cashier');
      if (tenantId != null) {
        Api.instance.activeTenantId = tenantId;
      }
      if (isSuperAdmin) {
        await loadTenants();
      }
    } catch (_) {
      username = null;
      role = null;
      tenantId = null;
      tenantName = null;
      permissions = const UserPermissions();
    }
    notifyListeners();
  }

  /// تسجيل الدخول الموحد (يتعرف تلقائياً على الصلاحية: أدمن أو كاشير)
  Future<void> login(String user, String password) async {
    final d = await Api.instance.post(
      '/api/login',
      {'username': user, 'password': password},
    );
    if (d['token'] != null) {
      await Api.instance.setToken(d['token'] as String);
    }
    username = d['username'] as String?;
    role = d['role'] as String?;
    tenantId = d['tenantId'] as int?;
    tenantName = d['tenantName'] as String?;
    permissions = UserPermissions.fromJson(d['permissions'], role: role ?? 'cashier');
    if (tenantId != null) {
      Api.instance.activeTenantId = tenantId;
    }
    if (isSuperAdmin) {
      await loadTenants();
    }
    notifyListeners();
  }

  /// تسجيل دخول السوبر أدمن عبر الرابط المخصص (/super-admin)
  Future<void> superAdminLogin(String user, String password) async {
    final d = await Api.instance.post(
      '/api/super-admin/login',
      {'username': user, 'password': password},
    );
    if (d['token'] != null) {
      await Api.instance.setToken(d['token'] as String);
    }
    username = d['username'] as String?;
    role = d['role'] as String?;
    tenantId = d['tenantId'] as int?;
    tenantName = d['tenantName'] as String?;
    permissions = UserPermissions.fromJson(d['permissions'], role: role ?? 'super_admin');
    if (tenantId != null) {
      Api.instance.activeTenantId = tenantId;
    }
    await loadTenants();
    notifyListeners();
  }

  /// جلب قائمة الفروع للسوبر أدمن
  Future<void> loadTenants() async {
    try {
      final d = await Api.instance.get('/api/tenants') as List;
      tenants = d.map((e) => Tenant.fromJson(e as Map<String, dynamic>)).toList();
      if (tenants.isNotEmpty) {
        currentTenant = tenants.firstWhere((t) => t.id == tenantId, orElse: () => tenants.first);
        tenantName = currentTenant?.name ?? tenantName;
      }
    } catch (_) {}
    notifyListeners();
  }

  /// تبديل الفرع النشط للسوبر أدمن
  Future<void> switchTenant(Tenant tenant) async {
    try {
      await Api.instance.post('/api/tenants/switch', {'tenantId': tenant.id});
      Api.instance.activeTenantId = tenant.id;
      tenantId = tenant.id;
      tenantName = tenant.name;
      currentTenant = tenant;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> logout() async {
    try {
      await Api.instance.post('/api/logout');
    } catch (_) {}
    await Api.instance.clearSession();
    username = null;
    role = null;
    tenantId = null;
    tenantName = null;
    permissions = const UserPermissions();
    tenants.clear();
    currentTenant = null;
    notifyListeners();
  }

  void _expired() {
    if (username != null) {
      username = null;
      role = null;
      tenantId = null;
      tenantName = null;
      permissions = const UserPermissions();
      tenants.clear();
      currentTenant = null;
      notifyListeners();
    }
  }
}
