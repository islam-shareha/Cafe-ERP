import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../services/api.dart';
import '../state/app_prefs_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/brand_footer.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _username = TextEditingController();
  final _code = TextEditingController();
  final _pw1 = TextEditingController();
  final _pw2 = TextEditingController();
  int _step = 1;
  bool _busy = false;
  String? _msg;
  bool _ok = false;

  @override
  void dispose() {
    for (final c in [_username, _code, _pw1, _pw2]) {
      c.dispose();
    }
    super.dispose();
  }

  void _show(String text, {required bool ok}) => setState(() {
        _msg = text;
        _ok = ok;
      });

  Future<void> _requestCode() async {
    setState(() => _busy = true);
    try {
      final d = await Api.instance
          .post('/api/forgot/request', {'username': _username.text.trim()});
      setState(() => _step = 2);
      _show((d['message'] ?? '').toString(), ok: true);
    } on ApiException catch (e) {
      _show(e.message, ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (_pw1.text != _pw2.text) {
      return _show(
          context.tr('كلمتا المرور غير متطابقتين', 'Passwords do not match'),
          ok: false);
    }
    final redirectMsg =
        context.tr('جاري تحويلك لتسجيل الدخول...', 'Redirecting to sign in...');
    setState(() => _busy = true);
    try {
      final d = await Api.instance.post('/api/forgot/reset', {
        'username': _username.text.trim(),
        'code': _code.text,
        'newPassword': _pw1.text,
      });
      if (!mounted) return;
      _show('${d['message']} — $redirectMsg', ok: true);
      await Future.delayed(const Duration(milliseconds: 1800));
      if (mounted) context.go('/login');
    } on ApiException catch (e) {
      _show(e.message, ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 4),
        child: Text(
          t,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w600,
            fontSize: 12,
            color: context.colors.onSurface,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final cardBg = isDark ? c.surfaceContainer : c.surfaceContainerLowest;

    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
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
                      Text(
                        'ASCS Cafe',
                        style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: c.primary),
                      ),
                    ],
                  ),
                  const AppPrefsControls(),
                ],
              ),
              const SizedBox(height: 32),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 448),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(28),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: c.outlineVariant),
                        ),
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
                                child: Icon(Icons.lock_reset_rounded,
                                    size: 26, color: c.onPrimary),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              context.tr(
                                  'استعادة كلمة المرور', 'Reset Password'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontFamily: 'Cairo',
                                  color: c.onSurface,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _step == 1
                                  ? context.tr(
                                      'اكتب اسم المستخدم المسجّل في حسابك. إذا كان له بريد إلكتروني، سنرسل إليه رمزاً من 6 أرقام.',
                                      'Enter your username. If it has a registered email, we will send a 6-digit code there.',
                                    )
                                  : context.tr(
                                      'دخّل الكود اللي وصلك وكلمة المرور الجديدة. الكود صالح 10 دقائق.',
                                      'Enter the verification code and your new password. Code expires in 10 minutes.',
                                    ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontFamily: 'Tajawal',
                                  color: c.onSurfaceVariant,
                                  height: 1.5),
                            ),
                            const SizedBox(height: 18),
                            if (_msg != null)
                              Container(
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: _ok
                                      ? c.successContainer
                                      : (isDark
                                          ? const Color(0xFF421015)
                                          : const Color(0xFFFEE2E2)),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: (_ok ? c.success : c.error)
                                          .withValues(alpha: 0.5)),
                                ),
                                child: Text(
                                  _msg!,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w600,
                                    color: _ok ? c.onSuccessContainer : c.error,
                                  ),
                                ),
                              ),
                            if (_step == 1) ...[
                              _label(context,
                                  context.tr('اسم المستخدم', 'Username')),
                              TextField(
                                controller: _username,
                                textInputAction: TextInputAction.done,
                                decoration: InputDecoration(
                                    hintText: context.tr('أدخل اسم المستخدم...',
                                        'Enter username...'),
                                    prefixIcon: const Icon(
                                        Icons.person_outline_rounded,
                                        size: 18)),
                                onSubmitted: (_) => _requestCode(),
                              ),
                              const SizedBox(height: 18),
                              SizedBox(
                                height: 46,
                                child: ElevatedButton(
                                  onPressed: _busy ? null : _requestCode,
                                  child: Text(
                                      context.tr('إرسال الكود', 'Send Code')),
                                ),
                              ),
                            ] else ...[
                              _label(
                                  context,
                                  context.tr(
                                      'كود التأكيد', 'Verification Code')),
                              TextField(
                                controller: _code,
                                maxLength: 6,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly
                                ],
                                textAlign: TextAlign.center,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                    fontFamily: 'Source Code Pro',
                                    letterSpacing: 8,
                                    fontSize: 20),
                                decoration: const InputDecoration(
                                    hintText: '••••••', counterText: ''),
                              ),
                              const SizedBox(height: 12),
                              _label(
                                  context,
                                  context.tr(
                                      'كلمة المرور الجديدة', 'New Password')),
                              TextField(
                                controller: _pw1,
                                obscureText: true,
                                decoration: InputDecoration(
                                    hintText: context.tr('8 حروف على الأقل',
                                        'At least 8 characters')),
                              ),
                              const SizedBox(height: 12),
                              _label(
                                  context,
                                  context.tr(
                                      'تأكيد كلمة المرور', 'Confirm Password')),
                              TextField(
                                  controller: _pw2,
                                  obscureText: true,
                                  onSubmitted: (_) => _reset()),
                              const SizedBox(height: 18),
                              SizedBox(
                                height: 46,
                                child: ElevatedButton(
                                  onPressed: _busy ? null : _reset,
                                  child: Text(context.tr(
                                      'تغيير كلمة المرور', 'Update Password')),
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(() {
                                  _step = 1;
                                  _msg = null;
                                }),
                                child: Text(context.tr(
                                    'تغيير اسم المستخدم / إرسال رمز جديد',
                                    'Change username / resend code')),
                              ),
                            ],
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () => context.go('/login'),
                              child: Text(context.tr(
                                  'العودة لتسجيل الدخول', 'Back to Sign In')),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      const BrandFooter(logoHeight: 56),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
