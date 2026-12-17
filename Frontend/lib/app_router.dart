import 'package:go_router/go_router.dart';
import 'screens/cafe_shell.dart';
import 'screens/feedback_dashboard_screen.dart';
import 'screens/forgot_password_screen.dart';
import 'screens/login_screen.dart';
import 'screens/staff_screen.dart';
import 'screens/super_admin_screen.dart';
import 'screens/tenants_screen.dart';
import 'screens/users_screen.dart';
import 'state/auth_state.dart';

/// المسارات (URLs):
///   /login            تسجيل دخول الموظفين والكاشير والأدمن (التعرف التلقائي على الصلاحية)
///   /super-admin      الرابط المنفصل للتحكم في المشرفين والفروع (Multi-Tenant Hub)
///   /forgot-password  استعادة كلمة المرور
///   /cafe             شاشة الكاشير وباقي الأقسام
///   /staff            شؤون الموظفين وطاقم العمل والرواتب والسلفيات (Staff & Payroll)
///   /feedback         داش بورد آراء العملاء و QR المنيو (Feedback Analytics)
///   /users            إدارة المستخدمين والكاشير (أدمن وسوبر أدمن)
///   /tenants          إدارة الفروع والكافيهات (سوبر أدمن Multi-Tenant)
GoRouter buildRouter(AuthState auth) {
  const publicRoutes = ['/login', '/super-admin', '/forgot-password'];
  return GoRouter(
    initialLocation: '/login',
    refreshListenable: auth,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final isPublic = publicRoutes.contains(loc);

      // إذا لم يكن مسجل دخول وليس في رابط عام
      if (!auth.loggedIn && !isPublic) return '/login';

      // إذا كان مسجل دخول وهو في صفحة تسجيل الدخول العادية أو الرئيسية -> يفتح نظام الكاشير (POS) مباشرة
      if (auth.loggedIn && (loc == '/login' || loc == '/')) {
        return '/cafe';
      }

      // إذا كان مسجل دخول كغير سوبر أدمن وحاول دخول صفحة السوبر أدمن
      if (auth.loggedIn && !auth.isSuperAdmin && loc == '/super-admin') return '/cafe';

      // حماية الصفحات الإدارية
      if (loc == '/users' && !auth.isAdmin) return '/cafe';
      if (loc == '/staff' && !auth.isAdmin) return '/cafe';
      if (loc == '/feedback' && !auth.isAdmin) return '/cafe';
      if (loc == '/tenants' && !auth.isSuperAdmin) return '/cafe';

      return null;
    },
    routes: [
      GoRoute(path: '/', redirect: (_, __) => auth.loggedIn ? '/cafe' : '/login'),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/admin-login', redirect: (_, __) => '/login'),
      GoRoute(path: '/super-admin', builder: (_, __) => const SuperAdminScreen()),
      GoRoute(path: '/forgot-password', builder: (_, __) => const ForgotPasswordScreen()),
      GoRoute(path: '/cafe', builder: (_, __) => const CafeShell()),
      GoRoute(path: '/staff', builder: (_, __) => const StaffScreen()),
      GoRoute(path: '/feedback', builder: (_, __) => const FeedbackDashboardScreen()),
      GoRoute(path: '/users', builder: (_, __) => const UsersScreen()),
      GoRoute(path: '/tenants', builder: (_, __) => const TenantsScreen()),
    ],
  );
}
