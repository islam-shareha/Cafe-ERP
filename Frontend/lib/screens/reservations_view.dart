import 'dart:async';
import 'package:flutter/material.dart';
import '../services/api.dart';
import '../state/app_prefs_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/uiverse_alert_card.dart';

class ReservationsView extends StatefulWidget {
  final VoidCallback? onChanged;
  const ReservationsView({super.key, this.onChanged});

  @override
  State<ReservationsView> createState() => _ReservationsViewState();
}

class _ReservationsViewState extends State<ReservationsView> {
  bool _loading = false;
  String _filter = 'pending';
  List<Map<String, dynamic>> _reservations = [];
  Timer? _autoRefresh;

  @override
  void initState() {
    super.initState();
    _load();
    _autoRefresh = Timer.periodic(const Duration(seconds: 10), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final data = await Api.instance.get('/api/admin/reservations?status=$_filter');
      final list = (data is Map && data['reservations'] is List) ? data['reservations'] as List : [];
      if (mounted) {
        setState(() {
          _reservations = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        });
      }
    } catch (e) {
      if (!silent && mounted) snack(context, e.toString(), error: true);
    } finally {
      if (!silent && mounted) setState(() => _loading = false);
    }
  }

  Future<void> _updateStatus(int id, String status) async {
    await guarded(
      context,
      () => Api.instance.put('/api/admin/reservations/$id/status', {'status': status}),
      success: status == 'confirmed'
          ? 'تم تأكيد الحجز بنجاح'
          : 'تم رفض الحجز وإتاحة الطاولة مجدداً',
    );
    await _load();
    widget.onChanged?.call();
  }

  String _hallLabel(String? hall) {
    switch (hall) {
      case 'vip':
        return 'VIP';
      case 'outdoor':
        return context.tr('خارجية', 'Outdoor');
      default:
        return context.tr('داخلية', 'Indoor');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final pendingCount = _reservations.where((r) => r['status'] == 'pending').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pendingCount > 0 && _filter == 'pending') ...[
          UiverseAlertCard(
            type: UiverseAlertType.warning,
            message: 'يوجد $pendingCount طلب حجز طاولة في انتظار تأكيدك أو رفضك.',
          ),
          const SizedBox(height: 12),
        ],
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _chip(context.tr('قيد الانتظار', 'Pending'), _filter == 'pending', () {
                    setState(() => _filter = 'pending');
                    _load();
                  }),
                  _chip(context.tr('المؤكدة', 'Confirmed'), _filter == 'confirmed', () {
                    setState(() => _filter = 'confirmed');
                    _load();
                  }),
                  _chip(context.tr('المرفوضة', 'Rejected'), _filter == 'rejected', () {
                    setState(() => _filter = 'rejected');
                    _load();
                  }),
                  _chip(context.tr('الكل', 'All'), _filter == 'all', () {
                    setState(() => _filter = 'all');
                    _load();
                  }),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(context.tr('تحديث', 'Refresh')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _reservations.isEmpty
                  ? Center(
                      child: Text(
                        context.tr('لا توجد حجوزات في هذا القسم حالياً', 'No reservations in this filter'),
                        style: TextStyle(color: c.onSurfaceVariant, fontSize: 14),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _reservations.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final r = _reservations[i];
                        final id = r['id'] as int;
                        final status = (r['status'] ?? 'pending').toString();
                        final isPending = status == 'pending';
                        final isConfirmed = status == 'confirmed';

                        return Panel(
                          padding: const EdgeInsets.all(14),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 10,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '${context.tr('حجز', 'Res')} #$id — ${context.tr('طاولة', 'Table')} ${r['table_number'] ?? ''}',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: c.onSurface),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: isDark ? c.surfaceContainerHigh : c.surfaceContainerLow,
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(color: c.outlineVariant),
                                        ),
                                        child: Text(_hallLabel(r['hall_type']?.toString()), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.primary)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${r['customer_name'] ?? ''}   •   ${r['customer_phone'] ?? ''}',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.onSurface),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${r['reservation_date'] ?? ''}   •   ${r['reservation_time'] ?? ''}   •   ${context.tr('عدد الضيوف:', 'Guests:')} ${r['guests_count'] ?? 1}',
                                    style: TextStyle(fontSize: 12.5, color: c.onSurfaceVariant),
                                  ),
                                ],
                              ),
                              if (isPending)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(backgroundColor: c.success, foregroundColor: c.onSuccess),
                                      icon: const Icon(Icons.check_rounded, size: 16),
                                      label: Text(context.tr('تأكيد الحجز', 'Confirm')),
                                      onPressed: () => _updateStatus(id, 'confirmed'),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(foregroundColor: c.error, side: BorderSide(color: c.error.withValues(alpha: 0.6))),
                                      icon: const Icon(Icons.close_rounded, size: 16),
                                      label: Text(context.tr('رفض', 'Reject')),
                                      onPressed: () => _updateStatus(id, 'rejected'),
                                    ),
                                  ],
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: isConfirmed ? c.successContainer : (isDark ? const Color(0xFF421015) : const Color(0xFFFEE2E2)),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    isConfirmed ? context.tr('مؤكد', 'Confirmed') : context.tr('مرفوض / ملغي', 'Rejected'),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: isConfirmed ? c.onSuccessContainer : c.error,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) {
    final c = context.colors;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? c.primary : (context.isDarkTheme ? c.surfaceContainerHigh : c.surfaceContainerLow),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? c.primary : c.outlineVariant),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w600,
            fontSize: 12,
            color: active ? c.onPrimary : c.onSurface,
          ),
        ),
      ),
    );
  }
}
