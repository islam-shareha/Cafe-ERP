import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/file_download.dart';
import '../state/app_prefs_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

/// لوحة تحكم الأدمن لاختيار وتفعيل/إيقاف شاشة المطبخ وماكينة الطباعة وربط الطباعة المباشرة
class KitchenSettingsCard extends StatefulWidget {
  final bool compact;
  const KitchenSettingsCard({super.key, this.compact = false});

  @override
  State<KitchenSettingsCard> createState() => _KitchenSettingsCardState();
}

class _KitchenSettingsCardState extends State<KitchenSettingsCard> {
  final TextEditingController _targetCtrl = TextEditingController();
  String _lastSyncedTarget = '';
  bool _showDirectConfig = false;

  @override
  void initState() {
    super.initState();
    _showDirectConfig = !widget.compact;
  }

  @override
  void dispose() {
    _targetCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.watch<CafeState>();
    final screenOn = s.kitchenScreenEnabled;
    final printerOn = s.kitchenPrinterEnabled;
    final directMode = s.kitchenPrintMode == 'direct_bridge';

    if (s.kitchenPrinterTarget != _lastSyncedTarget) {
      _lastSyncedTarget = s.kitchenPrinterTarget;
      _targetCtrl.text = _lastSyncedTarget;
    }

    Future<void> apply({
      bool? screen,
      bool? printer,
      String? printMode,
      String? printerType,
      String? printerTarget,
      String? msg,
    }) async {
      await guarded(
        context,
        () => s.setKitchenSettings(
          screenEnabled: screen,
          printerEnabled: printer,
          printMode: printMode,
          printerType: printerType,
          printerTarget: printerTarget,
        ),
        success: msg,
      );
    }

    Widget modeChip({
      required String label,
      required IconData icon,
      required bool active,
      required VoidCallback onTap,
    }) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: active ? c.primary : c.surfaceContainerLow,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? c.primary : c.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: active ? c.onPrimary : c.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: active ? c.onPrimary : c.onSurface,
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget toggleBox({
      required String title,
      required String activeLabel,
      required String offLabel,
      required IconData icon,
      required bool value,
      required ValueChanged<bool> onToggle,
    }) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: value ? c.successContainer.withValues(alpha: 0.45) : c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: value ? c.success.withValues(alpha: 0.5) : c.outlineVariant),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Icon(icon, size: 18, color: value ? c.success : c.onSurfaceVariant),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: c.onSurface)),
                Text(
                  value ? activeLabel : offLabel,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: value ? c.success : c.error),
                ),
              ],
            ),
            Switch(
              value: value,
              onChanged: onToggle,
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: value ? c.error : c.success,
                side: BorderSide(color: (value ? c.error : c.success).withValues(alpha: 0.55)),
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              ),
              onPressed: () => onToggle(!value),
              child: Text(
                value ? context.tr('إيقاف', 'Disable') : context.tr('تفعيل', 'Enable'),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
    }

    return Panel(
      padding: EdgeInsets.all(widget.compact ? 14 : 16),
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
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
                    child: Icon(Icons.tune_rounded, color: c.primary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('وضع تشغيل المطبخ (شاشة / ماكينة طباعة)', 'Kitchen Mode (Screen / Printer)'),
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.bold, color: c.onSurface),
                        ),
                        Text(
                          context.tr('اختر استقبال الطلبات عبر شاشة المطبخ أو ماكينة الطباعة أو كليهما', 'Choose kitchen display, ticket printer, or both'),
                          style: TextStyle(fontSize: 11.5, color: c.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  modeChip(
                    label: context.tr('شاشة فقط', 'Screen Only'),
                    icon: Icons.monitor_rounded,
                    active: screenOn && !printerOn,
                    onTap: () => apply(
                      screen: true,
                      printer: false,
                      msg: context.tr('تم تفعيل شاشة المطبخ فقط', 'Kitchen screen only enabled'),
                    ),
                  ),
                  modeChip(
                    label: context.tr('ماكينة طباعة فقط', 'Printer Only'),
                    icon: Icons.print_rounded,
                    active: !screenOn && printerOn,
                    onTap: () => apply(
                      screen: false,
                      printer: true,
                      msg: context.tr('تم تفعيل ماكينة طباعة المطبخ فقط', 'Kitchen printer only enabled'),
                    ),
                  ),
                  modeChip(
                    label: context.tr('شاشة + طباعة', 'Both'),
                    icon: Icons.devices_rounded,
                    active: screenOn && printerOn,
                    onTap: () => apply(
                      screen: true,
                      printer: true,
                      msg: context.tr('تم تفعيل شاشة المطبخ وماكينة الطباعة معاً', 'Both screen and printer enabled'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              toggleBox(
                title: context.tr('شاشة المطبخ', 'Kitchen Screen'),
                activeLabel: context.tr('مفعّلة الآن', 'Enabled'),
                offLabel: context.tr('متوقفة', 'Disabled'),
                icon: Icons.monitor_rounded,
                value: screenOn,
                onToggle: (v) => apply(
                  screen: v,
                  msg: v
                      ? context.tr('تم تفعيل شاشة المطبخ', 'Kitchen screen enabled')
                      : context.tr('تم إيقاف شاشة المطبخ', 'Kitchen screen disabled'),
                ),
              ),
              toggleBox(
                title: context.tr('ماكينة طباعة المطبخ', 'Kitchen Printer'),
                activeLabel: directMode
                    ? (s.kitchenBridgeConnected ? context.tr('مباشرة (متصلة)', 'Direct (Online)') : context.tr('مباشرة (انتظار الوكيل)', 'Direct (Offline)'))
                    : context.tr('مفعّلة (متصفح)', 'Enabled (Browser)'),
                offLabel: context.tr('متوقفة', 'Disabled'),
                icon: Icons.print_rounded,
                value: printerOn,
                onToggle: (v) => apply(
                  printer: v,
                  msg: v
                      ? context.tr('تم تفعيل ماكينة طباعة المطبخ', 'Kitchen printer enabled')
                      : context.tr('تم إيقاف ماكينة طباعة المطبخ', 'Kitchen printer disabled'),
                ),
              ),
              if (printerOn && widget.compact)
                OutlinedButton.icon(
                  icon: Icon(_showDirectConfig ? Icons.expand_less_rounded : Icons.settings_ethernet_rounded, size: 17),
                  label: Text(
                    context.tr('ربط الطابعة المباشرة (Direct)', 'Direct Printer Setup'),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () => setState(() => _showDirectConfig = !_showDirectConfig),
                ),
            ],
          ),
          if (printerOn && _showDirectConfig) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            context.tr('طريقة الطباعة:', 'Print Method:'),
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: c.onSurface),
                          ),
                          modeChip(
                            label: context.tr('طباعة مباشرة تلقائية (Direct)', 'Direct Auto-Print Agent'),
                            icon: Icons.bolt_rounded,
                            active: directMode,
                            onTap: () => apply(
                              printMode: 'direct_bridge',
                              msg: context.tr('تم التبديل للطباعة المباشرة عبر وكيل الطباعة', 'Switched to Direct Print Agent'),
                            ),
                          ),
                          modeChip(
                            label: context.tr('نافذة المتصفح', 'Browser Dialog'),
                            icon: Icons.web_rounded,
                            active: !directMode,
                            onTap: () => apply(
                              printMode: 'browser',
                              msg: context.tr('تم التبديل لطباعة المتصفح', 'Switched to browser print dialog'),
                            ),
                          ),
                        ],
                      ),
                      if (directMode)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: s.kitchenBridgeConnected ? c.successContainer : c.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: s.kitchenBridgeConnected ? c.success.withValues(alpha: 0.5) : c.outlineVariant),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                s.kitchenBridgeConnected ? Icons.check_circle_rounded : Icons.cloud_off_rounded,
                                size: 14,
                                color: s.kitchenBridgeConnected ? c.success : c.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                s.kitchenBridgeConnected
                                    ? context.tr('وكيل الطباعة متصل الآن', 'Agent Connected')
                                    : context.tr('غير متصل حالياً', 'Agent Offline'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: s.kitchenBridgeConnected ? c.success : c.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if (directMode) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          context.tr('توصيل طابعة المطبخ:', 'Printer Connection:'),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.onSurfaceVariant),
                        ),
                        modeChip(
                          label: context.tr('طابعة شبكة (IP:9100)', 'Network IP:9100'),
                          icon: Icons.lan_rounded,
                          active: s.kitchenPrinterType == 'network',
                          onTap: () => apply(printerType: 'network', msg: context.tr('تم اختيار طابعة الشبكة', 'Network printer selected')),
                        ),
                        modeChip(
                          label: context.tr('طابعة ويندوز (USB / الاسم)', 'Windows Printer (USB/Name)'),
                          icon: Icons.usb_rounded,
                          active: s.kitchenPrinterType == 'windows',
                          onTap: () => apply(printerType: 'windows', msg: context.tr('تم اختيار طابعة ويندوز', 'Windows printer selected')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _targetCtrl,
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: s.kitchenPrinterType == 'windows'
                                  ? context.tr('اسم طابعة المطبخ في ويندوز', 'Windows Printer Name')
                                  : context.tr('عنوان IP طابعة المطبخ', 'Kitchen Printer IP'),
                              hintText: s.kitchenPrinterType == 'windows' ? 'مثال: XP-80C Kitchen' : 'مثال: 192.168.1.200:9100',
                              prefixIcon: Icon(s.kitchenPrinterType == 'windows' ? Icons.print_outlined : Icons.router_outlined, size: 18),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.save_rounded, size: 17),
                          label: Text(context.tr('حفظ', 'Save')),
                          onPressed: () => apply(
                            printerTarget: _targetCtrl.text.trim(),
                            msg: context.tr('تم حفظ إعدادات طابعة المطبخ', 'Kitchen printer target saved'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: c.secondary, foregroundColor: c.onSecondary),
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: Text(context.tr('تنزيل مشغّل الطباعة (.bat)', 'Download Print Agent (.bat)')),
                          onPressed: () => guarded(
                            context,
                            () async {
                              final bytes = await s.downloadKitchenPrintAgentBat();
                              await saveDownloadedBytes(
                                bytes,
                                filename: 'ASCS-Kitchen-PrintAgent.bat',
                                mimeType: 'application/x-bat',
                              );
                              if (context.mounted) {
                                snack(context, 'تم تنزيل ملف تشغيل الطابعة — شغّله على جهاز الويندوز في الكافيه.');
                              }
                            },
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.receipt_long_rounded, size: 17),
                          label: Text(context.tr('اختبار الطباعة الآن', 'Test Print')),
                          onPressed: () => guarded(
                            context,
                            () async {
                              final msg = await s.sendKitchenTestPrint();
                              if (context.mounted) snack(context, msg);
                            },
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: Text(context.tr('فحص الاتصال', 'Check Status')),
                          onPressed: () => s.loadKitchenSettings(),
                        ),
                        if (s.kitchenPrinterKey.isNotEmpty)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.copy_rounded, size: 15),
                            label: Text(context.tr('نسخ مفتاح الربط', 'Copy Key')),
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: s.kitchenPrinterKey));
                              if (context.mounted) snack(context, 'تم نسخ مفتاح ربط الطابعة.');
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// نافذة إعدادات المطبخ السريعة للأدمن من أي شاشة
Future<void> showKitchenSettingsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(context.tr('إعدادات شاشة وطابعة المطبخ', 'Kitchen Screen & Printer Settings')),
      content: const SizedBox(
        width: 720,
        child: SingleChildScrollView(child: KitchenSettingsCard(compact: false)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(context.tr('إغلاق', 'Close')),
        ),
      ],
    ),
  );
}
