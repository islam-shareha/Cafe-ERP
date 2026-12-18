import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../services/api.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../theme.dart';
import '../ui.dart';

/// /login : صفحة تسجيل الدخول الموحدة (تتعرف تلقائياً على الصلاحية: كاشير أو أدمن)
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _user.text.trim();
    final password = _pass.text;

    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = context.tr(
            'يرجى كتابة اسم المستخدم وكلمة المرور',
            'Please enter your username and password',
          ));
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await context.read<AuthState>().login(username, password);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.tr(
              'حدث خطأ في الاتصال بالخادم',
              'Could not connect to the server',
            ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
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
                  // Minimal Auth Top Bar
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
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(Icons.coffee_rounded,
                                size: 20, color: c.onPrimary),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'ASCS Cafe',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: c.primary,
                            ),
                          ),
                        ],
                      ),
                      const AppPrefsControls(),
                    ],
                  ),

                  // Centered Auth Card
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 448),
                        child: Column(
                          children: [
                            Container(
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                    color: c.outlineVariant, width: 1),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Card Header
                                  Container(
                                    padding: const EdgeInsets.all(28),
                                    decoration: BoxDecoration(
                                      color: c.primaryContainer,
                                      border: Border(
                                          bottom: BorderSide(
                                              color: c.outlineVariant)),
                                    ),
                                    child: Column(
                                      children: [
                                        Container(
                                          width: 56,
                                          height: 56,
                                          decoration: BoxDecoration(
                                            color: c.primary,
                                            borderRadius:
                                                BorderRadius.circular(16),
                                          ),
                                          child: Icon(Icons.local_cafe_rounded,
                                              size: 28, color: c.onPrimary),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          'ASCS Cafe',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 22,
                                            fontWeight: FontWeight.w700,
                                            color: c.onPrimaryContainer,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          context.tr(
                                            'نظام إدارة المبيعات والفواتير (POS)',
                                            'Point of Sale & Billing System (POS)',
                                          ),
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontFamily: 'Tajawal',
                                            fontSize: 14,
                                            color: c.onPrimaryContainer
                                                .withValues(alpha: 0.88),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Form Body
                                  Padding(
                                    padding: const EdgeInsets.all(28),
                                    child: AutofillGroup(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Text(
                                            context.tr(
                                                'اسم المستخدم', 'Username'),
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: c.onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          TextField(
                                            controller: _user,
                                            autofillHints: const [
                                              AutofillHints.username
                                            ],
                                            textInputAction:
                                                TextInputAction.next,
                                            decoration: InputDecoration(
                                              hintText: context.tr(
                                                  'أدخل اسم المستخدم...',
                                                  'Enter username...'),
                                              prefixIcon: Icon(
                                                  Icons.person_outline_rounded,
                                                  color: c.onSurfaceVariant,
                                                  size: 18),
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            context.tr(
                                                'كلمة المرور', 'Password'),
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: c.onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          TextField(
                                            controller: _pass,
                                            obscureText: _hide,
                                            autofillHints: const [
                                              AutofillHints.password
                                            ],
                                            onSubmitted: (_) => _submit(),
                                            decoration: InputDecoration(
                                              hintText: context.tr(
                                                  'أدخل كلمة المرور الخاصة بحسابك...',
                                                  'Enter your password...'),
                                              prefixIcon: Icon(
                                                  Icons.lock_outline_rounded,
                                                  color: c.onSurfaceVariant,
                                                  size: 18),
                                              suffixIcon: IconButton(
                                                icon: Icon(
                                                  _hide
                                                      ? Icons
                                                          .visibility_off_outlined
                                                      : Icons
                                                          .visibility_outlined,
                                                  color: c.onSurfaceVariant,
                                                  size: 18,
                                                ),
                                                onPressed: () => setState(
                                                    () => _hide = !_hide),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Align(
                                            alignment:
                                                AlignmentDirectional.centerEnd,
                                            child: TextButton(
                                              onPressed: () => context
                                                  .go('/forgot-password'),
                                              child: Text(
                                                context.tr('نسيت كلمة المرور؟',
                                                    'Forgot password?'),
                                                style: TextStyle(
                                                  fontFamily: 'Cairo',
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: c.primary,
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (_error != null) ...[
                                            const SizedBox(height: 6),
                                            Container(
                                              margin: const EdgeInsets.only(
                                                  bottom: 12),
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(
                                                color: isDark
                                                    ? const Color(0xFF421015)
                                                    : const Color(0xFFFEE2E2),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border: Border.all(
                                                    color: c.error.withValues(
                                                        alpha: 0.5)),
                                              ),
                                              child: Row(
                                                children: [
                                                  Icon(
                                                      Icons
                                                          .error_outline_rounded,
                                                      color: c.error,
                                                      size: 18),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      _error!,
                                                      style: TextStyle(
                                                        fontFamily: 'Cairo',
                                                        color: c.error,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 4),
                                          SizedBox(
                                            height: 48,
                                            child: ElevatedButton.icon(
                                              onPressed: _busy ? null : _submit,
                                              icon: _busy
                                                  ? SizedBox(
                                                      height: 18,
                                                      width: 18,
                                                      child:
                                                          CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                              color:
                                                                  c.onPrimary),
                                                    )
                                                  : const Icon(
                                                      Icons.login_rounded,
                                                      size: 18),
                                              label: Text(
                                                _busy
                                                    ? context.tr(
                                                        'جاري التحقق...',
                                                        'Signing in...')
                                                    : context.tr(
                                                        'تسجيل الدخول للنظام',
                                                        'Sign In to System'),
                                                style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight:
                                                        FontWeight.w700),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 14),
                              decoration: BoxDecoration(
                                color: c.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: c.outlineVariant),
                              ),
                              child: Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  '© ${DateTime.now().year} All Rights Reserved by ASCS Company',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: c.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
