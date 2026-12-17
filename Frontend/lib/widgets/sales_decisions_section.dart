import 'package:flutter/material.dart';
import '../models.dart';
import '../theme.dart';

/// قسم عرض القرارات المقترحة لزيادة المبيعات بناءً على آراء العملاء والمبيعات.
class SalesDecisionsSection extends StatefulWidget {
  final SalesDecisionsBundle bundle;
  final bool compact;
  final VoidCallback? onOpenAll;

  const SalesDecisionsSection({
    super.key,
    required this.bundle,
    this.compact = false,
    this.onOpenAll,
  });

  @override
  State<SalesDecisionsSection> createState() => _SalesDecisionsSectionState();
}

class _SalesDecisionsSectionState extends State<SalesDecisionsSection> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final cardBg = isDark ? c.surfaceContainer : c.surfaceContainerLowest;
    final bundle = widget.bundle;
    final allDecisions = bundle.decisions;
    final filtered = widget.compact
        ? allDecisions.take(3).toList()
        : allDecisions.where((d) {
            if (_filter == 'high') return d.priority == 'high';
            if (_filter == 'opportunity') return d.priority == 'opportunity';
            return true;
          }).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.outlineVariant),
      ),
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
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.auto_graph_rounded, color: c.onSecondaryContainer, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'قرارات مقترحة لزيادة المبيعات',
                          style: TextStyle(color: c.onSurface, fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'مبنية على تحليل ${bundle.analyzedReviews} رأي عميل و${bundle.analyzedOrders} فاتورة',
                          style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (widget.compact && widget.onOpenAll != null)
                OutlinedButton.icon(
                  onPressed: widget.onOpenAll,
                  icon: const Icon(Icons.rate_review_outlined, size: 17),
                  label: const Text('تفاصيل الآراء والقرارات', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                )
              else if (!widget.compact)
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _filterChip('all', 'الكل (${allDecisions.length})'),
                    _filterChip('high', 'أولوية عالية (${bundle.highPriorityCount})'),
                    _filterChip('opportunity', 'فرص نمو (${bundle.opportunityCount})'),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: c.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.outlineVariant),
              ),
              child: Text(
                'لا توجد قرارات ضمن هذا الفلتر حالياً.',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 980 ? 3 : (constraints.maxWidth >= 640 ? 2 : 1);
                const spacing = 14.0;
                final cardWidth = (constraints.maxWidth - spacing * (cols - 1)) / cols;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: filtered.map((d) => SizedBox(width: cardWidth, child: _DecisionCard(decision: d))).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _filterChip(String key, String label) {
    final c = context.colors;
    final active = _filter == key;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: active ? c.onPrimary : c.onSurfaceVariant,
        ),
      ),
      selected: active,
      selectedColor: c.primary,
      backgroundColor: context.isDarkTheme ? c.surfaceContainerHigh : c.surfaceContainerLow,
      side: BorderSide(color: active ? c.primary : c.outlineVariant),
      onSelected: (_) => setState(() => _filter = key),
    );
  }
}

class _DecisionCard extends StatelessWidget {
  final SalesDecision decision;
  const _DecisionCard({required this.decision});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final style = _styleFor(c, isDark, decision.priority, decision.type);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? c.surfaceContainerHigh : c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: style.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: style.badgeBg, borderRadius: BorderRadius.circular(999)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(style.icon, size: 14, color: style.badgeText),
                    const SizedBox(width: 5),
                    Text(decision.priorityLabel, style: TextStyle(color: style.badgeText, fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const Spacer(),
              if (decision.relatedProduct != null && decision.relatedProduct!.trim().isNotEmpty)
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.surfaceContainer,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.outlineVariant),
                    ),
                    child: Text(
                      decision.relatedProduct!,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.onSurface, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(decision.title, style: TextStyle(color: c.onSurface, fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.35)),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark ? c.surfaceContainer : c.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('القرار المقترح:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.primary)),
                const SizedBox(height: 3),
                Text(decision.decision, style: TextStyle(fontSize: 12.5, height: 1.45, color: c.onSurface, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('السبب: ${decision.reason}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12, height: 1.4)),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.trending_up_rounded, size: 15, color: c.success),
              const SizedBox(width: 5),
              Expanded(
                child: Text(decision.expectedImpact, style: TextStyle(color: c.success, fontSize: 11.8, fontWeight: FontWeight.w700, height: 1.35)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  _DecisionStyle _styleFor(AppColors c, bool isDark, String priority, String type) {
    if (priority == 'high') {
      return _DecisionStyle(
        badgeBg: isDark ? const Color(0xFF421015) : const Color(0xFFFEE2E2),
        badgeText: c.error,
        border: c.error.withValues(alpha: 0.45),
        icon: Icons.warning_amber_rounded,
      );
    }
    if (priority == 'medium') {
      return _DecisionStyle(
        badgeBg: c.warningContainer,
        badgeText: c.onWarningContainer,
        border: c.warning.withValues(alpha: 0.45),
        icon: Icons.tune_rounded,
      );
    }
    final icon = switch (type) {
      'bundle' => Icons.local_offer_rounded,
      'quiet_hours' => Icons.schedule_rounded,
      _ => Icons.lightbulb_outline_rounded,
    };
    return _DecisionStyle(
      badgeBg: c.successContainer,
      badgeText: c.onSuccessContainer,
      border: c.success.withValues(alpha: 0.45),
      icon: icon,
    );
  }
}

class _DecisionStyle {
  final Color badgeBg;
  final Color badgeText;
  final Color border;
  final IconData icon;

  const _DecisionStyle({required this.badgeBg, required this.badgeText, required this.border, required this.icon});
}
