import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'services/api.dart';
import 'state/app_prefs_state.dart';
import 'state/cafe_state.dart';
import 'theme.dart';

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final double radius;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
    this.radius = 16,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bg = color ?? (context.isDarkTheme ? c.surfaceContainer : c.surfaceContainerLowest);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: c.outlineVariant, width: 1),
      ),
      child: child,
    );
  }
}

/// أزرار تبديل اللغة والثيم (مطابقة للتصميم المرجعي)
class AppPrefsControls extends StatelessWidget {
  const AppPrefsControls({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final prefs = context.maybePrefs;
    final isDark = prefs?.isDark ?? context.isDarkTheme;
    final isAr = prefs?.isArabic ?? true;
    final pillBg = isDark ? c.surfaceContainer : c.surfaceContainer;

    Widget pill({
      required IconData icon,
      required String label,
      required Color fg,
      required VoidCallback onTap,
      String? tooltip,
    }) {
      return Tooltip(
        message: tooltip ?? label,
        child: Material(
          color: pillBg,
          shape: StadiumBorder(side: BorderSide(color: c.outlineVariant)),
          child: InkWell(
            onTap: onTap,
            customBorder: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        pill(
          icon: Icons.translate_rounded,
          label: isAr ? 'EN' : 'عربي',
          fg: c.onSurface,
          tooltip: isAr ? 'Switch to English' : 'التبديل للعربية',
          onTap: () => prefs?.toggleLocale(),
        ),
        pill(
          icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          label: isDark
              ? (isAr ? 'الوضع الصباحي' : 'Morning')
              : (isAr ? 'الوضع الليلي' : 'Night'),
          fg: c.primary,
          tooltip: isAr ? 'تبديل الوضع الليلي والصباحي' : 'Toggle Night / Morning theme',
          onTap: () => prefs?.toggleTheme(),
        ),
      ],
    );
  }
}

/// شريط علوي موحد للصفحات الفرعية (الموظفين، المستخدمين، التقييمات، الفروع)
class AppSubPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final List<Widget> actions;

  const AppSubPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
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
              if (onBack != null)
                OutlinedButton.icon(
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 17),
                  label: Text(context.tr('رجوع', 'Back')),
                ),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.coffee_rounded, size: 20, color: c.onPrimary),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: c.onSurface,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.onSurfaceVariant,
                      ),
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
              ...actions,
              const AppPrefsControls(),
            ],
          ),
        ],
      ),
    );
  }
}

void snack(BuildContext context, String message, {bool error = false}) {
  final c = context.colors;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(
        message,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w600,
          color: error ? c.onError : c.onPrimary,
        ),
      ),
      backgroundColor: error ? c.error : c.primary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
}

Future<bool> confirmDialog(BuildContext context, String message) async {
  final c = context.colors;
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          Icon(Icons.help_outline_rounded, color: c.primary),
          const SizedBox(width: 8),
          Text(
            context.tr('تأكيد العملية', 'Confirm Action'),
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: c.onSurface),
          ),
        ],
      ),
      content: Text(message, style: TextStyle(fontSize: 14, color: c.onSurfaceVariant)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(context.tr('إلغاء', 'Cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: c.error,
            foregroundColor: c.onError,
            minimumSize: const Size(90, 40),
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(context.tr('تأكيد', 'Confirm')),
        ),
      ],
    ),
  );
  return r == true;
}

/// بينفّذ عملية API ويعرض رسالة الخطأ/النجاح تلقائياً
Future<bool> guarded(BuildContext context, Future<dynamic> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) snack(context, success);
    return true;
  } on ApiException catch (e) {
    if (context.mounted) snack(context, e.message, error: true);
    return false;
  }
}

/// نافذة خطأ قابلة للنسخ والتمييز
Future<void> showErrorDialog(
  BuildContext context,
  String message, {
  String title = 'تنبيه / خطأ',
  VoidCallback? onTransferStock,
}) {
  final c = context.colors;
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: c.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(title, style: TextStyle(color: c.error, fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ],
      ),
      content: SelectableText(
        message,
        textAlign: TextAlign.right,
        style: TextStyle(fontSize: 14, height: 1.5, color: c.onSurface),
      ),
      actions: [
        if (onTransferStock != null)
          TextButton.icon(
            icon: const Icon(Icons.swap_horiz_rounded),
            label: Text(context.tr('نقل كمية من مخزن آخر', 'Transfer Stock')),
            onPressed: () {
              Navigator.pop(ctx);
              onTransferStock();
            },
          ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(context.tr('حسناً', 'OK')),
        ),
      ],
    ),
  );
}

Future<void> showShiftDialog(BuildContext context) {
  final c = context.colors;
  return showDialog(
    context: context,
    builder: (ctx) {
      Future<void> start(String type) async {
        final cafe = ctx.read<CafeState>();
        final messenger = ScaffoldMessenger.of(ctx);
        Navigator.pop(ctx);
        try {
          await cafe.startShift(type);
          messenger.showSnackBar(SnackBar(
            content: Text(
              'تم بدء الشيفت بنجاح! ستبدأ فواتير هذا الشيفت من رقم 1.',
              style: TextStyle(color: c.onPrimary, fontFamily: 'Cairo', fontWeight: FontWeight.w600),
            ),
            backgroundColor: c.primary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ));
        } on ApiException catch (e) {
          messenger.showSnackBar(SnackBar(
            content: Text(e.message, style: TextStyle(color: c.onError)),
            backgroundColor: c.error,
          ));
        }
      }

      return AlertDialog(
        title: Text(
          context.tr('بدء شيفت جديد', 'Start New Shift'),
          textAlign: TextAlign.center,
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr(
                'أي شيفت نشط حالياً سيتم إغلاقه تلقائياً، ويبدأ ترقيم فواتير الشيفت الجديد من رقم 1.',
                'Any active shift will be closed automatically and invoice numbering restarts at 1.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 14),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.wb_sunny_outlined, size: 18),
                  label: Text(context.tr('صباحي', 'Morning')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.success,
                    foregroundColor: c.onSuccess,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => start('morning'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.nightlight_outlined, size: 18),
                  label: Text(context.tr('مسائي', 'Evening')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.secondary,
                    foregroundColor: c.onSecondary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => start('evening'),
                ),
              ),
            ]),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('إلغاء', 'Cancel')),
          ),
        ],
      );
    },
  );
}
