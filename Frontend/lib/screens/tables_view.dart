import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

class TablesView extends StatefulWidget {
  const TablesView({super.key});

  @override
  State<TablesView> createState() => _TablesViewState();
}

class _TablesViewState extends State<TablesView> {
  int _section = 0;
  String _filter = 'all';
  final _searchCtrl = TextEditingController();

  bool _loadingRes = false;
  String _resFilter = 'pending';
  List<Map<String, dynamic>> _reservations = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CafeState>().loadTableStatus();
      if (context.read<AuthState>().isAdmin) _loadReservations();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadReservations() async {
    setState(() => _loadingRes = true);
    try {
      final data = await Api.instance.get('/api/admin/reservations?status=$_resFilter');
      final list = (data is Map && data['reservations'] is List) ? data['reservations'] as List : [];
      if (mounted) {
        setState(() {
          _reservations = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        });
      }
    } catch (e) {
      if (mounted) snack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loadingRes = false);
    }
  }

  Future<void> _updateReservationStatus(int id, String status) async {
    await guarded(
      context,
      () => Api.instance.put('/api/admin/reservations/$id/status', {'status': status}),
      success: status == 'confirmed'
          ? 'تم تأكيد الحجز بنجاح'
          : 'تم رفض الحجز وإتاحة الطاولة مجدداً',
    );
    await _loadReservations();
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
    final s = context.watch<CafeState>();
    final auth = context.watch<AuthState>();
    final pendingCount = _reservations.where((r) => r['status'] == 'pending').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (auth.isAdmin) ...[
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _sectionTab(context.tr('الطاولات الحالية', 'Active Tables'), _section == 0, () => setState(() => _section = 0)),
              _sectionTab(
                '${context.tr('طلبات حجز الطاولات', 'Reservations')}${pendingCount > 0 ? ' ($pendingCount)' : ''}',
                _section == 1,
                () {
                  setState(() => _section = 1);
                  _loadReservations();
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: _section == 1 && auth.isAdmin
              ? _buildReservationsSection()
              : _buildTablesGridSection(s),
        ),
      ],
    );
  }

  Widget _sectionTab(String label, bool active, VoidCallback onTap) {
    final c = context.colors;
    final inactiveBg = context.isDarkTheme ? c.surfaceContainer : c.surfaceContainerLowest;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: active ? c.primary : inactiveBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? c.primary : c.outlineVariant),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: active ? c.onPrimary : c.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _buildReservationsSection() {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                  _filterChip(context.tr('قيد الانتظار', 'Pending'), _resFilter == 'pending', () {
                    setState(() => _resFilter = 'pending');
                    _loadReservations();
                  }),
                  _filterChip(context.tr('المؤكدة', 'Confirmed'), _resFilter == 'confirmed', () {
                    setState(() => _resFilter = 'confirmed');
                    _loadReservations();
                  }),
                  _filterChip(context.tr('المرفوضة', 'Rejected'), _resFilter == 'rejected', () {
                    setState(() => _resFilter = 'rejected');
                    _loadReservations();
                  }),
                  _filterChip(context.tr('الكل', 'All'), _resFilter == 'all', () {
                    setState(() => _resFilter = 'all');
                    _loadReservations();
                  }),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _loadingRes ? null : _loadReservations,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(context.tr('تحديث', 'Refresh')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _loadingRes
              ? const Center(child: CircularProgressIndicator())
              : _reservations.isEmpty
                  ? Center(
                      child: Text(
                        context.tr('لا توجد طلبات حجز في هذا القسم حالياً', 'No reservations found'),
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
                                      onPressed: () => _updateReservationStatus(id, 'confirmed'),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(foregroundColor: c.error, side: BorderSide(color: c.error.withValues(alpha: 0.6))),
                                      icon: const Icon(Icons.close_rounded, size: 16),
                                      label: Text(context.tr('رفض', 'Reject')),
                                      onPressed: () => _updateReservationStatus(id, 'rejected'),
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

  Widget _buildTablesGridSection(CafeState s) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final allEntries = s.tables.entries.toList();
    final availableCount = allEntries.where((e) => e.value != 'busy').length;
    final busyCount = allEntries.where((e) => e.value == 'busy').length;

    final q = _searchCtrl.text.trim();
    final filtered = allEntries.where((e) {
      if (q.isNotEmpty && !e.key.contains(q)) return false;
      if (_filter == 'available' && e.value == 'busy') return false;
      if (_filter == 'busy' && e.value != 'busy') return false;
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? c.surfaceContainerHigh : c.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.outlineVariant),
                    ),
                    child: Text(
                      '${context.tr('إجمالي الطاولات:', 'Total:')} ${allEntries.length}',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: c.onSurface),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.successContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${context.tr('متاحة:', 'Available:')} $availableCount',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: c.onSuccessContainer),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF421015) : const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${context.tr('مشغولة:', 'Busy:')} $busyCount',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: c.error),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 150,
                    height: 38,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: context.tr('رقم الطاولة...', 'Table #...'),
                        prefixIcon: const Icon(Icons.search_rounded, size: 16),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 14),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() {});
                                },
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                    ),
                  ),
                  _filterChip('${context.tr('الكل', 'All')} (${allEntries.length})', _filter == 'all', () => setState(() => _filter = 'all')),
                  _filterChip('${context.tr('المتاحة', 'Available')} ($availableCount)', _filter == 'available', () => setState(() => _filter = 'available')),
                  _filterChip('${context.tr('المشغولة', 'Busy')} ($busyCount)', _filter == 'busy', () => setState(() => _filter = 'busy')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    context.tr('لا توجد طاولات مطابقة للبحث أو الفلتر المختار', 'No matching tables'),
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 14),
                  ),
                )
              : GridView.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 230,
                    mainAxisExtent: 148,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final tableKey = filtered[i].key;
                    final busy = filtered[i].value == 'busy';

                    return Panel(
                      padding: const EdgeInsets.all(14),
                      color: busy ? (isDark ? const Color(0xFF2E1718) : const Color(0xFFFFF1F2)) : null,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.table_restaurant_rounded, color: busy ? c.error : c.success, size: 20),
                                  const SizedBox(width: 6),
                                  Text(
                                    tableKey,
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: busy ? c.error : c.onSurface),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: busy ? (isDark ? const Color(0xFF421015) : const Color(0xFFFEE2E2)) : c.successContainer,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  busy ? context.tr('مشغولة', 'Busy') : context.tr('متاحة', 'Free'),
                                  style: TextStyle(
                                    color: busy ? c.error : c.onSuccessContainer,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (busy)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(36),
                                side: BorderSide(color: c.error.withValues(alpha: 0.6)),
                                foregroundColor: c.error,
                              ),
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                              label: Text(context.tr('إتاحة الطاولة', 'Free Table'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              onPressed: () async {
                                try {
                                  await s.freeTable(tableKey);
                                } catch (e) {
                                  if (mounted) snack(context, e.toString(), error: true);
                                }
                              },
                            )
                          else
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isDark ? c.surfaceContainerHigh : c.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: c.outlineVariant),
                              ),
                              child: Text(
                                context.tr('جاهزة للاستقبال', 'Ready for Guests'),
                                style: TextStyle(color: c.onSurfaceVariant, fontSize: 11, fontWeight: FontWeight.w600),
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

  Widget _filterChip(String label, bool active, VoidCallback onTap) {
    final c = context.colors;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? c.primary : (context.isDarkTheme ? c.surfaceContainerHigh : c.surfaceContainerLow),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? c.primary : c.outlineVariant),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? c.onPrimary : c.onSurface,
          ),
        ),
      ),
    );
  }
}
