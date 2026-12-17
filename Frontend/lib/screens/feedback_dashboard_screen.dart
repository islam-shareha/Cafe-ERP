import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../config.dart';
import '../models.dart';
import '../services/api.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/sales_decisions_section.dart';

class FeedbackDashboardScreen extends StatefulWidget {
  const FeedbackDashboardScreen({super.key});

  @override
  State<FeedbackDashboardScreen> createState() => _FeedbackDashboardScreenState();
}

class _FeedbackDashboardScreenState extends State<FeedbackDashboardScreen> {
  bool _loading = true;
  FeedbackAnalytics? _data;
  String _filterStar = 'all';
  String _search = '';
  int _selectedTable = 1;
  int _chartTab = 0; // 0 = منحنى الأداء، 1 = توزيع النجوم
  int _productTab = 0; // 0 = الأعلى تقييماً، 1 = تحتاج متابعة
  int? _hoveredTrendIdx;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final res = await Api.instance.get('/api/reviews');
      if (res is Map<String, dynamic> && res['success'] == true) {
        setState(() {
          _data = FeedbackAnalytics.fromJson(res);
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    } catch (e) {
      if (mounted) snack(context, 'خطأ في تحميل تحليلات آراء العملاء: $e', error: true);
      setState(() => _loading = false);
    }
  }

  Future<void> _deleteReview(CustomerReview rev) async {
    final confirmed = await confirmDialog(
      context,
      'هل أنت متأكد من حذف تقييم العميل "${rev.customerName}"؟',
    );
    if (!confirmed || !mounted) return;

    try {
      final res = await Api.instance.delete('/api/reviews/${rev.id}');
      if (res is Map && res['success'] == true) {
        if (mounted) snack(context, 'تم حذف التقييم بنجاح');
        _fetch();
      }
    } catch (e) {
      if (mounted) snack(context, 'تعذر حذف التقييم: $e', error: true);
    }
  }

  String _getMenuUrl({int? table}) {
    final base = AppConfig.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final tParam = table != null ? '?table=$table' : '';
    return '$base/menu$tParam';
  }

  String _getReviewsUrl() {
    final base = AppConfig.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final tenantId = context.read<AuthState>().tenantId;
    final tQuery = tenantId != null && tenantId > 1 ? '?tenant_id=$tenantId' : '';
    return '$base/reviews$tQuery';
  }

  Future<void> _copyMenuUrl() async {
    final url = _getMenuUrl(table: _selectedTable);
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) snack(context, 'تم نسخ رابط المنيو للطاولة $_selectedTable');
  }

  Future<void> _copyReviewsUrl() async {
    final url = _getReviewsUrl();
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) snack(context, 'تم نسخ رابط تقييمات العملاء المنفصل');
  }

  Future<void> _printReviewsQr() async {
    final url = _getReviewsUrl();
    final tenantName = context.read<AuthState>().tenantName ?? 'ASCS Cafe';

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a6,
        build: (pw.Context ctx) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300, width: 2),
              borderRadius: pw.BorderRadius.circular(16),
            ),
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text('ASCS Cafe', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.brown900)),
                pw.SizedBox(height: 4),
                pw.Text(tenantName, style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                pw.SizedBox(height: 12),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.amber100,
                    borderRadius: pw.BorderRadius.circular(12),
                  ),
                  child: pw.Text('Customer Reviews', style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: PdfColors.amber900)),
                ),
                pw.SizedBox(height: 16),
                pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(12),
                  ),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: url,
                    width: 140,
                    height: 140,
                  ),
                ),
                pw.SizedBox(height: 14),
                pw.Text('Scan to rate your experience', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                pw.SizedBox(height: 2),
                pw.Text('امسح الكود لتقييم تجربتك ومشاركة رأيك', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
              ],
            ),
          );
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => doc.save());
  }

  Future<void> _printTableQr({int? table}) async {
    final tNum = table ?? _selectedTable;
    final url = _getMenuUrl(table: tNum);
    final tenantName = context.read<AuthState>().tenantName ?? 'ASCS Cafe';

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a6,
        build: (pw.Context ctx) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300, width: 2),
              borderRadius: pw.BorderRadius.circular(16),
            ),
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text('ASCS Cafe', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
                pw.SizedBox(height: 4),
                pw.Text(tenantName, style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                pw.SizedBox(height: 12),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.green100,
                    borderRadius: pw.BorderRadius.circular(12),
                  ),
                  child: pw.Text('Table / $tNum', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.green800)),
                ),
                pw.SizedBox(height: 16),
                pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(12),
                  ),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: url,
                    width: 140,
                    height: 140,
                  ),
                ),
                pw.SizedBox(height: 14),
                pw.Text('Scan to view menu & order', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                pw.SizedBox(height: 2),
                pw.Text('امسح الكود لعرض المنيو والطلب', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
              ],
            ),
          );
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => doc.save());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final auth = context.watch<AuthState>();

    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(c),
            Expanded(
              child: _loading
                  ? Center(child: CircularProgressIndicator(color: c.primary))
                  : _data == null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.cloud_off_rounded, size: 42, color: c.onSurfaceVariant),
                              const SizedBox(height: 10),
                              Text('تعذر تحميل بيانات التقييمات', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: c.onSurface)),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: _fetch,
                                child: const Text('إعادة المحاولة'),
                              ),
                            ],
                          ),
                        )
                      : _buildBody(c, auth),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(AppColors c) {
    return AppSubPageHeader(
      title: context.tr('تحليلات التقييمات والرضا', 'Feedback & Satisfaction Analytics'),
      subtitle: context.tr('متابعة انطباعات الزبائن وجودة أصناف المنيو', 'Track customer sentiment and menu item quality'),
      onBack: () => context.canPop() ? context.pop() : context.go('/cafe'),
      actions: [
        SizedBox(
          width: 220,
          height: 38,
          child: TextField(
            onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
            style: TextStyle(fontSize: 13, color: c.onSurface),
            decoration: InputDecoration(
              hintText: 'ابحث باسم العميل أو الصنف...',
              prefixIcon: Icon(Icons.search_rounded, size: 18, color: c.onSurfaceVariant),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
            ),
          ),
        ),
        _outlineActionBtn(c, icon: Icons.refresh_rounded, label: context.tr('تحديث', 'Refresh'), onTap: _fetch),
        _outlineActionBtn(c, icon: Icons.link_rounded, label: context.tr('نسخ رابط التقييمات', 'Copy Link'), onTap: _copyReviewsUrl),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          icon: const Icon(Icons.qr_code_2_rounded, size: 18),
          label: Text(context.tr('طباعة QR التقييمات', 'Print Reviews QR'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          onPressed: _printReviewsQr,
        ),
      ],
    );
  }

  Widget _outlineActionBtn(AppColors c, {required IconData icon, required String label, required VoidCallback onTap}) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      icon: Icon(icon, size: 16, color: c.onSurfaceVariant),
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      onPressed: onTap,
    );
  }

  Widget _buildBody(AppColors c, AuthState auth) {
    final d = _data!;
    final filteredReviews = d.reviews.where((r) {
      if (_filterStar != 'all') {
        final s = int.tryParse(_filterStar);
        if (s != null && r.rating != s) return false;
        if (_filterStar == 'positive' && r.rating < 4) return false;
        if (_filterStar == 'negative' && r.rating > 2) return false;
      }
      return r.matches(_search);
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final isDesktop = w >= 1060;
        final isMedium = w >= 680;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildKpiGrid(c, d, isDesktop: isDesktop, isMedium: isMedium),
                  const SizedBox(height: 16),

                  if (d.salesDecisions != null) ...[
                    SalesDecisionsSection(bundle: d.salesDecisions!),
                    const SizedBox(height: 16),
                  ],

                  if (isDesktop)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: _buildTrendsCard(c, d)),
                        const SizedBox(width: 16),
                        Expanded(flex: 4, child: _buildSentimentBreakdownCard(c, d)),
                      ],
                    )
                  else ...[
                    _buildTrendsCard(c, d),
                    const SizedBox(height: 16),
                    _buildSentimentBreakdownCard(c, d),
                  ],
                  const SizedBox(height: 16),

                  if (isDesktop)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: _buildReviewsTableCard(c, filteredReviews, auth.isAdmin)),
                        const SizedBox(width: 16),
                        Expanded(flex: 4, child: _buildProductsAndQrCard(c, d)),
                      ],
                    )
                  else ...[
                    _buildReviewsTableCard(c, filteredReviews, auth.isAdmin),
                    const SizedBox(height: 16),
                    _buildProductsAndQrCard(c, d),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildKpiGrid(AppColors c, FeedbackAnalytics d, {required bool isDesktop, required bool isMedium}) {
    final cards = [
      _kpiHeroDarkCard(
        c,
        title: 'متوسط التقييم العام',
        value: d.averageRating.toStringAsFixed(1),
        suffix: '/ 5.0',
        badgeText: '↑ ${d.satisfactionRate}% نسبة الرضا',
        badgeColor: c.success,
        icon: Icons.star_rounded,
      ),
      _kpiCard(
        c,
        title: 'إجمالي التقييمات',
        value: '${d.totalReviews}',
        badgeText: 'منيو الـ QR المباشر',
        badgeBg: c.surfaceContainerHigh,
        badgeTextColor: c.primary,
        icon: Icons.forum_outlined,
      ),
      _kpiCard(
        c,
        title: 'تقييمات إيجابية (4-5★)',
        value: '${d.positiveCount}',
        badgeText: '↑ ${d.positivePercent}% إيجابي',
        badgeBg: c.successContainer,
        badgeTextColor: c.onSuccessContainer,
        icon: Icons.sentiment_satisfied_alt_rounded,
      ),
      _kpiCard(
        c,
        title: 'بحاجة لمتابعة (1-2★)',
        value: '${d.negativeCount}',
        badgeText: d.negativeCount == 0 ? 'ممتاز 0%' : '${d.negativePercent}% من الآراء',
        badgeBg: d.negativeCount == 0 ? c.successContainer : c.error.withValues(alpha: 0.16),
        badgeTextColor: d.negativeCount == 0 ? c.onSuccessContainer : c.error,
        icon: Icons.flag_outlined,
      ),
    ];

    if (isDesktop) {
      return Row(
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            Expanded(child: cards[i]),
            if (i < cards.length - 1) const SizedBox(width: 14),
          ],
        ],
      );
    }
    if (isMedium) {
      return Column(
        children: [
          Row(children: [Expanded(child: cards[0]), const SizedBox(width: 14), Expanded(child: cards[1])]),
          const SizedBox(height: 14),
          Row(children: [Expanded(child: cards[2]), const SizedBox(width: 14), Expanded(child: cards[3])]),
        ],
      );
    }
    return Column(
      children: [
        for (int i = 0; i < cards.length; i++) ...[
          cards[i],
          if (i < cards.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _kpiHeroDarkCard(
    AppColors c, {
    required String title,
    required String value,
    required String suffix,
    required String badgeText,
    required Color badgeColor,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: c.onPrimaryContainer.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: c.warning, size: 17),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(title, style: TextStyle(color: c.onPrimaryContainer.withValues(alpha: 0.85), fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value, style: TextStyle(color: c.onPrimaryContainer, fontSize: 30, fontWeight: FontWeight.w900, height: 1)),
              const SizedBox(width: 6),
              Text(suffix, style: TextStyle(color: c.onPrimaryContainer.withValues(alpha: 0.7), fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(badgeText, style: TextStyle(color: badgeColor, fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _kpiCard(
    AppColors c, {
    required String title,
    required String value,
    required String badgeText,
    required Color badgeBg,
    required Color badgeTextColor,
    required IconData icon,
  }) {
    final cardBg = context.isDarkTheme ? c.surfaceContainer : c.surfaceContainerLowest;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: c.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: c.outlineVariant),
                ),
                child: Icon(icon, color: c.onSurfaceVariant, size: 17),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(title, style: TextStyle(color: c.onSurfaceVariant, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(value, style: TextStyle(color: c.onSurface, fontSize: 30, fontWeight: FontWeight.w900, height: 1)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(20)),
            child: Text(badgeText, style: TextStyle(color: badgeTextColor, fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  List<_TrendPoint> _buildTrendPoints(FeedbackAnalytics d) {
    if (d.reviews.isEmpty) return [];
    final sorted = [...d.reviews]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final byDay = <String, List<CustomerReview>>{};
    for (final r in sorted) {
      final key = '${r.createdAt.month}/${r.createdAt.day}';
      byDay.putIfAbsent(key, () => []).add(r);
    }

    if (byDay.length >= 3) {
      return byDay.entries.map((e) {
        final avg = e.value.fold<int>(0, (s, r) => s + r.rating) / e.value.length;
        final pos = e.value.where((r) => r.rating >= 4).length;
        return _TrendPoint(
          label: e.key,
          avgRating: avg,
          count: e.value.length,
          positiveCount: pos,
        );
      }).toList();
    }

    final recent = sorted.length > 10 ? sorted.sublist(sorted.length - 10) : sorted;
    return List.generate(recent.length, (i) {
      final r = recent[i];
      return _TrendPoint(
        label: '#${i + 1}',
        avgRating: r.rating.toDouble(),
        count: 1,
        positiveCount: r.rating >= 4 ? 1 : 0,
      );
    });
  }

  Widget _buildTrendsCard(AppColors c, FeedbackAnalytics d) {
    final points = _buildTrendPoints(d);

    return _dashCard(
      c,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('اتجاه التقييمات وتوزيع النجوم', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.onSurface)),
                  const SizedBox(height: 2),
                  Text('مقارنة متوسط التقييم مع نسبة الآراء الإيجابية', style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: c.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.outlineVariant),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _segTab(c, 'منحنى الأداء', _chartTab == 0, () => setState(() => _chartTab = 0)),
                    _segTab(c, 'توزيع النجوم', _chartTab == 1, () => setState(() => _chartTab = 1)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _legendPill(c, 'متوسط التقييم (من 5)', c.primary),
              const SizedBox(width: 10),
              _legendPill(c, 'نسبة التقييم الإيجابي', c.success),
            ],
          ),
          const SizedBox(height: 16),
          if (_chartTab == 0)
            _buildBezierChart(c, points)
          else
            Column(
              children: [
                for (int star = 5; star >= 1; star--) _starBarRow(c, star, d.stars[star] ?? 0, d.totalReviews),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildBezierChart(AppColors c, List<_TrendPoint> points) {
    if (points.length < 2) {
      return Container(
        height: 200,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: BorderRadius.circular(12)),
        child: Text('أضف مزيداً من التقييمات لعرض منحنى التطور الزمني', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
      );
    }

    final activeIdx = (_hoveredTrendIdx != null && _hoveredTrendIdx! < points.length)
        ? _hoveredTrendIdx!
        : (points.length ~/ 2);
    final activePt = points[activeIdx];

    return Column(
      children: [
        SizedBox(
          height: 215,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return GestureDetector(
                onTapDown: (details) => _selectTrendAt(details.localPosition.dx, width, points.length),
                onPanUpdate: (details) => _selectTrendAt(details.localPosition.dx, width, points.length),
                child: MouseRegion(
                  onHover: (event) => _selectTrendAt(event.localPosition.dx, width, points.length),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _TrendChartPainter(
                            points: points,
                            activeIndex: activeIdx,
                            primaryColor: c.primary,
                            successColor: c.success,
                            gridColor: c.outlineVariant,
                            dotCenterColor: context.isDarkTheme ? c.surfaceContainer : c.surfaceContainerLowest,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 6,
                        left: (activeIdx / math.max(1, points.length - 1)) > 0.55 ? 16 : null,
                        right: (activeIdx / math.max(1, points.length - 1)) <= 0.55 ? 16 : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: context.isDarkTheme ? c.surfaceContainerHigh : c.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: c.outlineVariant),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('الفترة ${activePt.label}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.onSurface)),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _Dot(color: c.primary),
                                  const SizedBox(width: 6),
                                  Text('المتوسط: ${activePt.avgRating.toStringAsFixed(1)} ★', style: TextStyle(fontSize: 11, color: c.onSurfaceVariant, fontWeight: FontWeight.w600)),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _Dot(color: c.success),
                                  const SizedBox(width: 6),
                                  Text('الآراء: ${activePt.count} (${activePt.positiveCount} إيجابي)', style: TextStyle(fontSize: 11, color: c.onSurfaceVariant, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final p in points)
              Text(p.label, style: TextStyle(fontSize: 11, color: c.onSurfaceVariant, fontWeight: FontWeight.w600)),
          ],
        ),
      ],
    );
  }

  void _selectTrendAt(double dx, double width, int len) {
    if (len <= 1 || width <= 0) return;
    const padX = 16.0;
    final usable = math.max(1.0, width - padX * 2);
    final ratio = ((dx - padX) / usable).clamp(0.0, 1.0);
    final idx = (ratio * (len - 1)).round().clamp(0, len - 1);
    if (_hoveredTrendIdx != idx) {
      setState(() => _hoveredTrendIdx = idx);
    }
  }

  Widget _starBarRow(AppColors c, int star, int count, int total) {
    final pct = total > 0 ? (count / total) : 0.0;
    final pctInt = (pct * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Row(
              children: [
                Text('$star', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: c.onSurface)),
                const SizedBox(width: 4),
                Icon(Icons.star_rounded, size: 15, color: c.warning),
              ],
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: pct,
                backgroundColor: c.surfaceContainerHigh,
                valueColor: AlwaysStoppedAnimation<Color>(star >= 4 ? c.primary : (star == 3 ? c.warning : c.error)),
                minHeight: 10,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 68,
            child: Text(
              '$count ($pctInt%)',
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSentimentBreakdownCard(AppColors c, FeedbackAnalytics d) {
    final posFlex = math.max(0, d.positivePercent);
    final neuFlex = math.max(0, d.neutralPercent);
    final negFlex = math.max(0, d.negativePercent);
    final hasAny = (posFlex + neuFlex + negFlex) > 0;

    return _dashCard(
      c,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('توزيع انطباعات العملاء', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.onSurface)),
          const SizedBox(height: 2),
          Text('تصنيف الآراء حسب مستوى الرضا العام', style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
          const SizedBox(height: 20),

          if (!hasAny)
            Container(
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: BorderRadius.circular(12)),
              child: Text('لا توجد بيانات كافية', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
            )
          else
            SizedBox(
              height: 58,
              child: Row(
                children: [
                  if (posFlex > 0)
                    Expanded(
                      flex: posFlex,
                      child: _segmentBlock(
                        percent: d.positivePercent,
                        bg: c.primary,
                        textColor: c.onPrimary,
                        marginEnd: (neuFlex > 0 || negFlex > 0) ? 4 : 0,
                      ),
                    ),
                  if (neuFlex > 0)
                    Expanded(
                      flex: neuFlex,
                      child: _segmentBlock(
                        percent: d.neutralPercent,
                        bg: c.warning,
                        textColor: c.onWarning,
                        marginEnd: negFlex > 0 ? 4 : 0,
                      ),
                    ),
                  if (negFlex > 0)
                    Expanded(
                      flex: negFlex,
                      child: _segmentBlock(
                        percent: d.negativePercent,
                        bg: c.error,
                        textColor: c.onError,
                        marginEnd: 0,
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 20),
          _breakdownLegendRow(c, 'إيجابي (4 - 5 نجوم)', d.positiveCount, d.positivePercent, c.primary),
          Divider(height: 20, color: c.outlineVariant),
          _breakdownLegendRow(c, 'محايد (3 نجوم)', d.neutralCount, d.neutralPercent, c.warning),
          Divider(height: 20, color: c.outlineVariant),
          _breakdownLegendRow(c, 'بحاجة لمتابعة (1 - 2 نجوم)', d.negativeCount, d.negativePercent, c.error),
        ],
      ),
    );
  }

  Widget _segmentBlock({
    required int percent,
    required Color bg,
    required Color textColor,
    required double marginEnd,
  }) {
    return Container(
      margin: EdgeInsetsDirectional.only(end: marginEnd),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: percent >= 12
          ? Text('$percent%', style: TextStyle(color: textColor, fontWeight: FontWeight.w800, fontSize: 13))
          : const SizedBox.shrink(),
    );
  }

  Widget _breakdownLegendRow(AppColors c, String label, int count, int percent, Color dotColor) {
    return Row(
      children: [
        _Dot(color: dotColor),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: TextStyle(color: c.onSurface, fontSize: 13, fontWeight: FontWeight.w600)),
        ),
        Text('$count رأي', style: TextStyle(color: c.onSurface, fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(width: 12),
        SizedBox(
          width: 40,
          child: Text('$percent%', textAlign: TextAlign.end, style: TextStyle(color: c.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }

  Widget _buildReviewsTableCard(AppColors c, List<CustomerReview> reviews, bool isAdmin) {
    return _dashCard(
      c,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('سجل آراء العملاء', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.onSurface)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: c.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: c.outlineVariant),
                    ),
                    child: Text('${reviews.length}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: c.onSurfaceVariant)),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: c.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.outlineVariant),
                ),
                child: Wrap(
                  spacing: 2,
                  children: [
                    _segTab(c, 'الكل', _filterStar == 'all', () => setState(() => _filterStar = 'all')),
                    _segTab(c, '5 نجوم', _filterStar == '5', () => setState(() => _filterStar = '5')),
                    _segTab(c, '4 نجوم', _filterStar == '4', () => setState(() => _filterStar = '4')),
                    _segTab(c, '3 نجوم', _filterStar == '3', () => setState(() => _filterStar = '3')),
                    _segTab(c, 'سلبي', _filterStar == 'negative', () => setState(() => _filterStar = 'negative')),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: c.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(flex: 3, child: Text('العميل', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.onSurfaceVariant))),
                Expanded(flex: 2, child: Text('الصنف', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.onSurfaceVariant))),
                Expanded(flex: 2, child: Text('الحالة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.onSurfaceVariant))),
                Expanded(flex: 2, child: Text('التقييم', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.onSurfaceVariant))),
                Expanded(flex: 4, child: Text('التعليق', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.onSurfaceVariant))),
                if (isAdmin) const SizedBox(width: 36),
              ],
            ),
          ),
          const SizedBox(height: 6),

          if (reviews.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text('لا توجد تقييمات تطابق البحث أو الفلتر المحدد', style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w600)),
              ),
            )
          else
            for (int i = 0; i < reviews.length; i++) ...[
              _buildReviewRow(c, reviews[i], isAdmin),
              if (i < reviews.length - 1) Divider(height: 1, color: c.outlineVariant.withValues(alpha: 0.6)),
            ],
        ],
      ),
    );
  }

  Widget _buildReviewRow(AppColors c, CustomerReview rev, bool isAdmin) {
    final isPos = rev.rating >= 4;
    final isNeu = rev.rating == 3;
    final badgeBg = isPos ? c.successContainer : (isNeu ? c.warningContainer : c.error.withValues(alpha: 0.16));
    final badgeText = isPos ? c.onSuccessContainer : (isNeu ? c.onWarningContainer : c.error);
    final statusLabel = rev.rating == 5
        ? 'ممتاز'
        : (rev.rating == 4 ? 'جيد جداً' : (rev.rating == 3 ? 'متوسط' : 'متابعة'));
    final barColor = isPos ? c.primary : (isNeu ? c.warning : c.error);
    final pct = (rev.rating / 5.0).clamp(0.0, 1.0);
    final dateStr =
        '${rev.createdAt.year}-${rev.createdAt.month.toString().padLeft(2, '0')}-${rev.createdAt.day.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: badgeBg,
                  child: Text(
                    rev.customerName.isNotEmpty ? rev.customerName[0] : 'ع',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: badgeText),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rev.customerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: c.onSurface)),
                      Text(dateStr, style: TextStyle(fontSize: 11, color: c.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(6)),
                child: Text(
                  rev.productName.isNotEmpty ? rev.productName : 'عام',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.onSurface),
                ),
              ),
            ),
          ),

          Expanded(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(6)),
                child: Text(statusLabel, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: badgeText)),
              ),
            ),
          ),

          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct,
                        backgroundColor: c.surfaceContainerHigh,
                        valueColor: AlwaysStoppedAnimation<Color>(barColor),
                        minHeight: 6,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('${rev.rating}★', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.onSurface)),
                ],
              ),
            ),
          ),

          Expanded(
            flex: 4,
            child: Text(
              rev.comment.isNotEmpty ? rev.comment : '—',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: c.onSurfaceVariant, height: 1.35),
            ),
          ),

          if (isAdmin)
            SizedBox(
              width: 36,
              child: IconButton(
                icon: Icon(Icons.delete_outline_rounded, color: c.error, size: 18),
                tooltip: 'حذف التقييم',
                onPressed: () => _deleteReview(rev),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProductsAndQrCard(AppColors c, FeedbackAnalytics d) {
    final items = _productTab == 0 ? d.topRatedProducts : d.lowRatedProducts;

    return Column(
      children: [
        _dashCard(
          c,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('أداء الأصناف', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.onSurface)),
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: c.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: c.outlineVariant),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _segTab(c, 'الأعلى', _productTab == 0, () => setState(() => _productTab = 0)),
                        _segTab(c, 'متابعة', _productTab == 1, () => setState(() => _productTab = 1)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (items.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    _productTab == 0 ? 'لا توجد أصناف مقيمة بعد' : 'جميع الأصناف بتقييمات ممتازة!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _productTab == 0 ? c.onSurfaceVariant : c.success,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                )
              else
                for (int i = 0; i < items.length; i++) ...[
                  _productProgressTile(
                    c,
                    name: items[i]['name']?.toString() ?? '',
                    avg: (items[i]['average'] as num?)?.toDouble() ?? 5.0,
                    count: (items[i]['count'] as num?)?.toInt() ?? 0,
                    isTop: _productTab == 0,
                  ),
                  if (i < items.length - 1) const SizedBox(height: 10),
                ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _dashCard(
          c,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('أكواد QR المنفصلة', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.onSurface)),
                      Text('QR منفصل لتقييمات العملاء + QR منفصل لمنيو الطاولات', style: TextStyle(fontSize: 11, color: c.onSurfaceVariant)),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _circleStepBtn(
                        c,
                        icon: Icons.chevron_left_rounded,
                        onTap: _selectedTable > 1 ? () => setState(() => _selectedTable--) : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text('طاولة $_selectedTable', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: c.onSurface)),
                      ),
                      _circleStepBtn(
                        c,
                        icon: Icons.chevron_right_rounded,
                        onTap: _selectedTable < 50 ? () => setState(() => _selectedTable++) : null,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('نسخ رابط التقييمات', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      onPressed: _copyReviewsUrl,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(minimumSize: const Size(0, 40)),
                      icon: const Icon(Icons.star_rounded, size: 16),
                      label: const Text('طباعة QR التقييمات', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      onPressed: _printReviewsQr,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('نسخ رابط المنيو', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      onPressed: _copyMenuUrl,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: c.secondaryContainer,
                        foregroundColor: c.onSecondaryContainer,
                        minimumSize: const Size(0, 40),
                      ),
                      icon: const Icon(Icons.print_rounded, size: 16),
                      label: const Text('طباعة QR المنيو', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      onPressed: () => _printTableQr(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _productProgressTile(
    AppColors c, {
    required String name,
    required double avg,
    required int count,
    required bool isTop,
  }) {
    final pct = (avg / 5.0).clamp(0.0, 1.0);
    final accent = isTop ? c.primary : c.warning;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: c.onSurface)),
              ),
              const SizedBox(width: 8),
              Text('${avg.toStringAsFixed(1)} ★', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: accent)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              backgroundColor: c.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(accent),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 6),
          Text('$count تقييم مسجل', style: TextStyle(fontSize: 11, color: c.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _circleStepBtn(AppColors c, {required IconData icon, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: c.surfaceContainerLow,
          shape: BoxShape.circle,
          border: Border.all(color: c.outlineVariant),
        ),
        child: Icon(icon, size: 17, color: onTap == null ? c.outline : c.onSurface),
      ),
    );
  }

  Widget _dashCard(AppColors c, {required Widget child}) {
    return Panel(
      padding: const EdgeInsets.all(18),
      child: child,
    );
  }

  Widget _segTab(AppColors c, String label, bool active, VoidCallback onTap) {
    final activeBg = context.isDarkTheme ? c.surfaceContainerHigh : c.surfaceContainerLowest;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.bold : FontWeight.w600,
            color: active ? c.primary : c.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _legendPill(AppColors c, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(color: color),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.onSurface)),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  const _Dot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _TrendPoint {
  final String label;
  final double avgRating;
  final int count;
  final int positiveCount;

  const _TrendPoint({
    required this.label,
    required this.avgRating,
    required this.count,
    required this.positiveCount,
  });
}

class _TrendChartPainter extends CustomPainter {
  final List<_TrendPoint> points;
  final int activeIndex;
  final Color primaryColor;
  final Color successColor;
  final Color gridColor;
  final Color dotCenterColor;

  const _TrendChartPainter({
    required this.points,
    required this.activeIndex,
    required this.primaryColor,
    required this.successColor,
    required this.gridColor,
    required this.dotCenterColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    const padX = 16.0;
    const padTop = 18.0;
    const padBottom = 16.0;
    final chartW = size.width - padX * 2;
    final chartH = size.height - padTop - padBottom;

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.65)
      ..strokeWidth = 1;
    for (int i = 0; i <= 4; i++) {
      final y = padTop + (chartH / 4) * i;
      canvas.drawLine(Offset(padX, y), Offset(size.width - padX, y), gridPaint);
    }

    final ratingOffsets = <Offset>[];
    final posOffsets = <Offset>[];
    for (int i = 0; i < points.length; i++) {
      final x = padX + (chartW * i / (points.length - 1));
      final rNorm = (points[i].avgRating / 5.0).clamp(0.0, 1.0);
      final pRatio = points[i].count > 0 ? (points[i].positiveCount / points[i].count).clamp(0.0, 1.0) : 0.0;
      ratingOffsets.add(Offset(x, padTop + chartH * (1 - rNorm)));
      posOffsets.add(Offset(x, padTop + chartH * (1 - pRatio)));
    }

    final activeX = ratingOffsets[activeIndex].dx;
    final highlightPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.09)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(activeX - 16, padTop, 32, chartH), const Radius.circular(8)),
      highlightPaint,
    );
    final vLinePaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.3)
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(activeX, padTop), Offset(activeX, padTop + chartH), vLinePaint);

    final posPath = _smoothPath(posOffsets);
    canvas.drawPath(
      posPath,
      Paint()
        ..color = successColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );

    final ratingPath = _smoothPath(ratingOffsets);
    final fillPath = Path.from(ratingPath)
      ..lineTo(ratingOffsets.last.dx, padTop + chartH)
      ..lineTo(ratingOffsets.first.dx, padTop + chartH)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [primaryColor.withValues(alpha: 0.18), primaryColor.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, padTop, size.width, chartH)),
    );

    canvas.drawPath(
      ratingPath,
      Paint()
        ..color = primaryColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    for (final pt in [
      (posOffsets[activeIndex], successColor),
      (ratingOffsets[activeIndex], primaryColor),
    ]) {
      canvas.drawCircle(pt.$1, 5.5, Paint()..color = dotCenterColor);
      canvas.drawCircle(
        pt.$1,
        5.5,
        Paint()
          ..color = pt.$2
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
  }

  Path _smoothPath(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final curr = pts[i];
      final next = pts[i + 1];
      final ctrlX = (curr.dx + next.dx) / 2;
      path.cubicTo(ctrlX, curr.dy, ctrlX, next.dy, next.dx, next.dy);
    }
    return path;
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) {
    return oldDelegate.activeIndex != activeIndex ||
        oldDelegate.points != points ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.gridColor != gridColor;
  }
}
