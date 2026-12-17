import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/sales_decisions_section.dart';

/// شاشة التقارير والأرباح مع تحليلات البيانات المتقدمة (Data Analysis & Business Intelligence)
class ReportsView extends StatefulWidget {
  const ReportsView({super.key});

  @override
  State<ReportsView> createState() => _ReportsViewState();
}

class _ReportsViewState extends State<ReportsView> {
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshData());
  }

  Future<void> _refreshData() async {
    setState(() => _loading = true);
    await context.read<CafeState>().loadReports();
    if (mounted) setState(() => _loading = false);
  }

  num _v(Map<String, dynamic> r, String k) => (r[k] as num?) ?? 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<CafeState>();
    final auth = context.watch<AuthState>();
    final c = context.colors;
    final admin = auth.isAdmin;
    final r = s.reports;

    // استخراج المؤشرات الرئيسية
    final daily = _v(r, 'dailySales');
    final dailyCost = _v(r, 'dailyCost');
    final dailyProfit = _v(r, 'dailyProfit');

    final monthly = _v(r, 'monthlySales');
    final monthlyCost = _v(r, 'monthlyCost');
    final monthlyProfit = _v(r, 'monthlyProfit');

    final yearly = _v(r, 'yearlySales');
    final yearlyCost = _v(r, 'yearlyCost');
    final yearlyProfit = _v(r, 'yearlyProfit');
    final margin = _v(r, 'profitMargin');

    final ordersCount = _v(r, 'totalOrdersCount').toInt();
    final itemsCount = _v(r, 'totalItemsCount').toInt();
    final avgOrder = _v(r, 'avgOrderValue');
    final busiest = (r['busiestHour'] as String?) ?? '—';

    // قائمة المنتجات الأكثر مبيعاً
    final topProducts = (r['topProducts'] as List?)
            ?.map((e) => Map<String, dynamic>.from(e as Map))
            .toList() ??
        [];

    // إحصائيات الأقسام
    final catStats = (r['categoryStats'] as Map?) != null
        ? Map<String, dynamic>.from(r['categoryStats'] as Map)
        : <String, dynamic>{};

    // إحصائيات طرق الدفع
    final paymentStats = (r['paymentStats'] as Map?) != null
        ? Map<String, dynamic>.from(r['paymentStats'] as Map)
        : <String, dynamic>{};

    // إحصائيات الشيفتات
    final shiftStats = (r['shiftStats'] as Map?) != null
        ? Map<String, dynamic>.from(r['shiftStats'] as Map)
        : <String, dynamic>{};

    // توزيع الساعات
    final hourlyStats = (r['hourlyStats'] as List?)
            ?.map((e) => Map<String, dynamic>.from(e as Map))
            .toList() ??
        [];

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. شريط التحكم العلوي
          _buildControlHeader(c, admin, s),

          const SizedBox(height: 18),

          // 2. بطاقات مؤشرات الأداء الرئيسية (KPIs)
          _buildKpiGrid(
            c,
            daily: daily,
            dailyCost: dailyCost,
            dailyProfit: dailyProfit,
            monthly: monthly,
            monthlyCost: monthlyCost,
            monthlyProfit: monthlyProfit,
            yearly: yearly,
            yearlyCost: yearlyCost,
            yearlyProfit: yearlyProfit,
            margin: margin,
            ordersCount: ordersCount,
            avgOrder: avgOrder,
            itemsCount: itemsCount,
            busiest: busiest,
          ),

          const SizedBox(height: 22),

          if (admin && s.salesDecisions != null) ...[
            SalesDecisionsSection(
              bundle: s.salesDecisions!,
              compact: true,
              onOpenAll: () => context.push('/feedback'),
            ),
            const SizedBox(height: 22),
          ],

          // 3. تحليل حركة وساعات الذروة (Peak Hours 24-Hour Analysis)
          _buildHourlyTrafficSection(c, hourlyStats),

          const SizedBox(height: 22),

          // 4. الأصناف الأكثر مبيعاً + توزيع مبيعات الأقسام
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 950) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: _buildTopProductsSection(c, topProducts)),
                    const SizedBox(width: 18),
                    Expanded(flex: 5, child: _buildCategoryDistributionSection(c, catStats, yearly)),
                  ],
                );
              }
              return Column(
                children: [
                  _buildTopProductsSection(c, topProducts),
                  const SizedBox(height: 18),
                  _buildCategoryDistributionSection(c, catStats, yearly),
                ],
              );
            },
          ),

          const SizedBox(height: 22),

          // 5. تحليل طرق الدفع وأداء الشيفتات
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 950) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _buildPaymentMethodsSection(c, paymentStats)),
                    const SizedBox(width: 18),
                    Expanded(child: _buildShiftPerformanceSection(c, shiftStats)),
                  ],
                );
              }
              return Column(
                children: [
                  _buildPaymentMethodsSection(c, paymentStats),
                  const SizedBox(height: 18),
                  _buildShiftPerformanceSection(c, shiftStats),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ---------------- 1. الهيدر والتحكم ----------------
  Widget _buildControlHeader(AppColors c, bool admin, CafeState s) {
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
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
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.successContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.analytics_rounded, color: c.success, size: 24),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(
                      'مركز تحليل البيانات وذكاء الأعمال (Business Intelligence)',
                      'Business Intelligence & Profit Analytics',
                    ),
                    style: TextStyle(color: c.onSurface, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.tr(
                      'رؤى تحليلية فورية لمراقبة نمو المبيعات وسلوك العملاء وأداء الشيفتات',
                      'Real-time insights on sales growth, customer behavior, and shift performance',
                    ),
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                icon: _loading
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh, size: 18),
                label: Text(context.tr('تحديث البيانات', 'Refresh Data')),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  minimumSize: const Size(0, 38),
                ),
                onPressed: _loading ? null : _refreshData,
              ),
              if (admin)
                ElevatedButton.icon(
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.error,
                    foregroundColor: c.onError,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    minimumSize: const Size(0, 38),
                  ),
                  onPressed: () async {
                    if (await confirmDialog(context, 'هل أنت متأكد من مسح كافة سجلات الأرباح والفواتير من قاعدة البيانات نهائياً؟') && mounted) {
                      guarded(context, () => s.resetReports(), success: 'تم تصفير بيانات الفواتير والأرباح بنجاح.');
                    }
                  },
                  label: Text(
                    context.tr('تصفير الفواتير والأرباح', 'Reset Invoices & Profits'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------- 2. بطاقات المؤشرات الرئيسية (KPIs) ----------------
  Widget _buildKpiGrid(
    AppColors c, {
    required num daily,
    required num dailyCost,
    required num dailyProfit,
    required num monthly,
    required num monthlyCost,
    required num monthlyProfit,
    required num yearly,
    required num yearlyCost,
    required num yearlyProfit,
    required num margin,
    required int ordersCount,
    required num avgOrder,
    required int itemsCount,
    required String busiest,
  }) {
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      children: [
        _kpiCard(
          c,
          'أرباح اليوم (صافي)',
          '${dailyProfit >= 0 ? '+' : ''}${money(dailyProfit)}',
          Icons.monetization_on_rounded,
          c.success,
          c.successContainer,
          subtitle: 'مبيعات: ${money(daily)} | تكلفة: ${money(dailyCost)}',
        ),
        _kpiCard(
          c,
          'أرباح الشهر (صافي)',
          '${monthlyProfit >= 0 ? '+' : ''}${money(monthlyProfit)}',
          Icons.calendar_month_rounded,
          c.success,
          c.successContainer,
          subtitle: 'مبيعات: ${money(monthly)} | تكلفة: ${money(monthlyCost)}',
        ),
        _kpiCard(
          c,
          'أرباح السنة (صافي)',
          '${yearlyProfit >= 0 ? '+' : ''}${money(yearlyProfit)}',
          Icons.savings_rounded,
          c.primary,
          c.surfaceContainerHigh,
          subtitle: 'صافي الأرباح بعد خصم أسعار المخزن',
        ),
        _kpiCard(
          c,
          'هامش الربح الإجمالي',
          '${margin.toStringAsFixed(1)}%',
          Icons.pie_chart_rounded,
          c.success,
          c.successContainer,
          subtitle: 'نسبة الأرباح من إجمالي المبيعات',
        ),
        _kpiCard(
          c,
          'مبيعات السنة (الإيراد)',
          money(yearly),
          Icons.query_stats_rounded,
          c.warning,
          c.warningContainer,
          subtitle: 'إجمالي قيمة الفواتير المحصلة',
        ),
        _kpiCard(
          c,
          'تكلفة بضاعة المخزن',
          money(yearlyCost),
          Icons.inventory_2_rounded,
          c.error,
          c.error.withValues(alpha: 0.14),
          subtitle: 'إجمالي سعر شراء المنتجات المباعة',
        ),
        _kpiCard(
          c,
          'إجمالي الفواتير',
          '$ordersCount فاتورة',
          Icons.receipt_long_rounded,
          c.primary,
          c.surfaceContainerHigh,
          subtitle: 'الطلبات المكتملة ($itemsCount صنف)',
        ),
        _kpiCard(
          c,
          'متوسط الفاتورة',
          money(avgOrder),
          Icons.account_balance_wallet_rounded,
          c.secondary,
          c.secondaryContainer,
          subtitle: 'متوسط إنفاق العميل',
        ),
        _kpiCard(
          c,
          'ساعة الذروة',
          busiest,
          Icons.local_fire_department_rounded,
          c.warning,
          c.warningContainer,
          subtitle: 'أعلى فترة نشاط بالكافيه',
        ),
      ],
    );
  }

  Widget _kpiCard(AppColors c, String title, String val, IconData icon, Color color, Color bg, {String? subtitle}) {
    final cardBg = context.isDarkTheme ? c.surfaceContainer : c.surfaceContainerLowest;
    return Container(
      width: 220,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.outlineVariant, width: 1.1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(title, style: TextStyle(color: c.onSurfaceVariant, fontSize: 12.5, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, color: color, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(val, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w900)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(color: c.onSurfaceVariant, fontSize: 11)),
          ],
        ],
      ),
    );
  }

  // ---------------- 3. مخطط حركة وساعات الذروة (24 Hours Traffic) ----------------
  Widget _buildHourlyTrafficSection(AppColors c, List<Map<String, dynamic>> hourly) {
    num maxSales = 1;
    for (var h in hourly) {
      final s = (h['sales'] as num?) ?? 0;
      if (s > maxSales) maxSales = s;
    }

    return Panel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bar_chart_rounded, color: c.success, size: 24),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'تحليل حركة العملاء وساعات الذروة (24-Hour Traffic Analysis)',
                      style: TextStyle(color: c.onSurface, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: c.warningContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.warning.withValues(alpha: 0.45)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.whatshot, color: c.warning, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      'الأعمدة البرتقالية تمثل ساعات الذروة الأعلى إيراداً',
                      style: TextStyle(color: c.onWarningContainer, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'توزيع حجم المبيعات وعدد الطلبات لكل ساعة على مدار الـ 24 ساعة لتحديد أوقات الضغط وتنظيم شيفتات العمل',
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
          ),
          const SizedBox(height: 24),

          SizedBox(
            height: 170,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: hourly.map((h) {
                final hourNum = (h['hour'] as num?)?.toInt() ?? 0;
                final label = (h['label'] as String?) ?? '$hourNum:00';
                final sales = (h['sales'] as num?) ?? 0;
                final count = (h['ordersCount'] as num?)?.toInt() ?? 0;

                final double heightRatio = maxSales > 0 ? (sales / maxSales).clamp(0.04, 1.0) : 0.04;
                final bool isPeak = sales > 0 && (sales >= maxSales * 0.75);
                final bool hasSales = sales > 0;

                final barColor = isPeak
                    ? c.warning
                    : (hasSales ? c.success : c.outlineVariant);

                return Expanded(
                  child: Tooltip(
                    message: '$label\nالمبيعات: ${money(sales)}\nعدد الطلبات: $count',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (hasSales)
                            Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: isPeak ? c.warning : c.primary,
                              ),
                            )
                          else
                            const SizedBox(height: 12),
                          const SizedBox(height: 4),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            height: 110 * heightRatio,
                            decoration: BoxDecoration(
                              color: barColor,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                              boxShadow: hasSales
                                  ? [BoxShadow(color: barColor.withValues(alpha: 0.25), blurRadius: 4, offset: const Offset(0, 2))]
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            hourNum % 2 == 0 ? '${hourNum < 10 ? '0' : ''}$hourNum' : '',
                            style: TextStyle(fontSize: 10, color: c.onSurfaceVariant, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- 4. المنتجات الأكثر مبيعاً ----------------
  Widget _buildTopProductsSection(AppColors c, List<Map<String, dynamic>> topProducts) {
    final maxQty = topProducts.isNotEmpty ? ((topProducts.first['qty'] as num?) ?? 1) : 1;

    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.emoji_events_rounded, color: c.warning, size: 22),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'المنتجات الأكثر مبيعاً وطلباً (Top Sellers)',
                        style: TextStyle(color: c.onSurface, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: c.successContainer, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  'أفضل ${topProducts.length} منتجات',
                  style: TextStyle(color: c.onSuccessContainer, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('ترتيب الأصناف بحسب إجمالي الكميات المباعة والإيرادات المحققة', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
          const SizedBox(height: 16),

          if (topProducts.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              child: Text('لا توجد مبيعات مسجلة حتى الآن', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
            )
          else
            ...List.generate(topProducts.length, (index) {
              final p = topProducts[index];
              final name = (p['name'] as String?) ?? '—';
              final cat = (p['category'] as String?) ?? '';
              final qty = ((p['qty'] as num?) ?? 0).toInt();
              final rev = (p['revenue'] as num?) ?? 0;
              final cost = (p['cost'] as num?) ?? 0;
              final profit = (p['profit'] as num?) ?? 0;
              final ratio = maxQty > 0 ? (qty / maxQty).clamp(0.05, 1.0) : 0.05;

              Color rankBadgeColor = c.onSurfaceVariant;
              Color rankBadgeBg = c.surfaceContainerHigh;
              if (index == 0) {
                rankBadgeColor = c.onWarningContainer;
                rankBadgeBg = c.warningContainer;
              } else if (index == 1) {
                rankBadgeColor = c.onSurface;
                rankBadgeBg = c.surfaceContainerHighest;
              } else if (index == 2) {
                rankBadgeColor = c.onSecondaryContainer;
                rankBadgeBg = c.secondaryContainer;
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: rankBadgeBg, borderRadius: BorderRadius.circular(6)),
                          child: Text('${index + 1}', style: TextStyle(color: rankBadgeColor, fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                              Text(catLabel(cat), style: TextStyle(fontSize: 10, color: c.onSurfaceVariant)),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('$qty طلب', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.success)),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: profit >= 0 ? c.successContainer : c.error.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${profit >= 0 ? '+' : ''}${money(profit)} صافي ربح',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: profit >= 0 ? c.onSuccessContainer : c.error,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text('مبيعات: ${money(rev)} | تكلفة: ${money(cost)}', style: TextStyle(fontSize: 10, color: c.onSurfaceVariant)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 6,
                        backgroundColor: c.surfaceContainerHigh,
                        valueColor: AlwaysStoppedAnimation<Color>(index == 0 ? c.warning : c.success),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ---------------- 5. توزيع مبيعات الأقسام ----------------
  Widget _buildCategoryDistributionSection(AppColors c, Map<String, dynamic> catStats, num totalSales) {
    final entries = catStats.entries.toList();

    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.pie_chart_rounded, color: c.info, size: 22),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'توزيع المبيعات حسب الأقسام (Category Breakdown)',
                        style: TextStyle(color: c.onSurface, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: c.info.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
                child: Text('نسبة الإيراد', style: TextStyle(color: c.info, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('مساهمة كل قسم في إجمالي المبيعات وعدد المنتجات المباعة منه', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
          const SizedBox(height: 16),

          if (entries.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              child: Text('لا توجد مبيعات مسجلة حتى الآن', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
            )
          else
            ...entries.map((e) {
              final val = e.value as Map<String, dynamic>;
              final label = (val['label'] as String?) ?? catLabel(e.key);
              final total = (val['total'] as num?) ?? 0;
              final count = ((val['count'] as num?) ?? 0).toInt();
              final percent = totalSales > 0 ? (total / totalSales * 100) : 0.0;
              final ratio = totalSales > 0 ? (total / totalSales).clamp(0.0, 1.0) : 0.0;

              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(color: c.info, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 8),
                            Text(label, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                            const SizedBox(width: 8),
                            Text('($count مشروب)', style: TextStyle(fontSize: 11, color: c.onSurfaceVariant)),
                          ],
                        ),
                        Row(
                          children: [
                            Text(money(total), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(6)),
                              child: Text('${percent.toStringAsFixed(1)}%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.success)),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 7,
                        backgroundColor: c.surfaceContainerHigh,
                        valueColor: AlwaysStoppedAnimation<Color>(c.info),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ---------------- 6. طرق الدفع ----------------
  Widget _buildPaymentMethodsSection(AppColors c, Map<String, dynamic> payStats) {
    final cash = (payStats['cash'] as Map?) != null ? Map<String, dynamic>.from(payStats['cash'] as Map) : {};
    final card = (payStats['card'] as Map?) != null ? Map<String, dynamic>.from(payStats['card'] as Map) : {};

    final cashTotal = (cash['total'] as num?) ?? 0;
    final cardTotal = (card['total'] as num?) ?? 0;
    final cashCount = ((cash['count'] as num?) ?? 0).toInt();
    final cardCount = ((card['count'] as num?) ?? 0).toInt();
    final grandTotal = cashTotal + cardTotal;

    final cashRatio = grandTotal > 0 ? (cashTotal / grandTotal) : 0.5;

    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.payments_rounded, color: c.success, size: 22),
              const SizedBox(width: 8),
              Text('تحليل طرق الدفع (Cash vs Card)', style: TextStyle(color: c.onSurface, fontSize: 15, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 4),
          Text('نسبة التحصيل النقدي مقارنة بالمدفوعات الإلكترونية / فيزا', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
          const SizedBox(height: 16),

          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  Expanded(
                    flex: (cashRatio * 100).toInt().clamp(1, 100),
                    child: Container(color: c.success),
                  ),
                  Expanded(
                    flex: ((1 - cashRatio) * 100).toInt().clamp(1, 100),
                    child: Container(color: c.primary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: c.successContainer, borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.attach_money, color: c.onSuccessContainer, size: 16),
                          const SizedBox(width: 4),
                          Text('كاش (نقدي)', style: TextStyle(color: c.onSuccessContainer, fontWeight: FontWeight.bold, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(money(cashTotal), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: c.onSuccessContainer)),
                      Text('$cashCount فاتورة', style: TextStyle(fontSize: 11, color: c.onSuccessContainer.withValues(alpha: 0.85))),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.credit_card, color: c.primary, size: 16),
                          const SizedBox(width: 4),
                          Text('إلكتروني / فيزا', style: TextStyle(color: c.primary, fontWeight: FontWeight.bold, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(money(cardTotal), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: c.primary)),
                      Text('$cardCount فاتورة', style: TextStyle(fontSize: 11, color: c.onSurfaceVariant)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------- 7. أداء الشيفتات ----------------
  Widget _buildShiftPerformanceSection(AppColors c, Map<String, dynamic> shiftStats) {
    final morning = (shiftStats['morning'] as Map?) != null ? Map<String, dynamic>.from(shiftStats['morning'] as Map) : {};
    final evening = (shiftStats['evening'] as Map?) != null ? Map<String, dynamic>.from(shiftStats['evening'] as Map) : {};

    final mornTotal = (morning['total'] as num?) ?? 0;
    final eveTotal = (evening['total'] as num?) ?? 0;
    final mornCount = ((morning['count'] as num?) ?? 0).toInt();
    final eveCount = ((evening['count'] as num?) ?? 0).toInt();
    final grandTotal = mornTotal + eveTotal;

    final mornRatio = grandTotal > 0 ? (mornTotal / grandTotal) : 0.5;

    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.schedule_rounded, color: c.warning, size: 22),
              const SizedBox(width: 8),
              Text('أداء ومقارنة الشيفتات (Shift Performance)', style: TextStyle(color: c.onSurface, fontSize: 15, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 4),
          Text('مقارنة حجم الإيرادات وعدد الطلبات بين الشيفت الصباحي والمسائي', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
          const SizedBox(height: 16),

          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  Expanded(
                    flex: (mornRatio * 100).toInt().clamp(1, 100),
                    child: Container(color: c.warning),
                  ),
                  Expanded(
                    flex: ((1 - mornRatio) * 100).toInt().clamp(1, 100),
                    child: Container(color: c.info),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: c.warningContainer, borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.wb_sunny_rounded, color: c.onWarningContainer, size: 16),
                          const SizedBox(width: 4),
                          Text('الشيفت الصباحي', style: TextStyle(color: c.onWarningContainer, fontWeight: FontWeight.bold, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(money(mornTotal), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: c.onWarningContainer)),
                      Text('$mornCount فاتورة', style: TextStyle(fontSize: 11, color: c.onWarningContainer.withValues(alpha: 0.85))),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: c.info.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.nights_stay_rounded, color: c.info, size: 16),
                          const SizedBox(width: 4),
                          Text('الشيفت المسائي', style: TextStyle(color: c.info, fontWeight: FontWeight.bold, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(money(eveTotal), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: c.info)),
                      Text('$eveCount فاتورة', style: TextStyle(fontSize: 11, color: c.info.withValues(alpha: 0.85))),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
