import 'package:flutter_test/flutter_test.dart';
import 'package:cafe_app/models.dart';

void main() {
  test('SalesDecisionsBundle.fromJson parses summary and decisions list', () {
    final json = <String, dynamic>{
      'summary': {
        'totalDecisions': 2,
        'highPriorityCount': 1,
        'opportunityCount': 1,
        'analyzedReviews': 12,
        'analyzedOrders': 30,
      },
      'decisions': [
        {
          'id': 'protect-8',
          'type': 'protect_bestseller',
          'priority': 'high',
          'priorityLabel': 'أولوية عالية',
          'title': 'احمِ مبيعات كافيه لاتيه',
          'decision': 'راجع وصفة التحضير اليوم.',
          'reason': 'تقييمه تراجع إلى 3.2★ رغم ارتفاع المبيعات.',
          'expectedImpact': 'الحفاظ على العملاء المتكررين.',
          'relatedProduct': 'كافيه لاتيه',
          'metrics': {
            'avgRating': 3.2,
            'reviewCount': 4,
            'salesQty': 15,
            'revenue': 825.0,
            'profitMargin': 63.6,
          },
        },
        {
          'id': 'hidden-gem-27',
          'type': 'hidden_gem',
          'priority': 'opportunity',
          'priorityLabel': 'فرصة نمو',
          'title': 'روّج لعصير مانجو فريش',
          'decision': 'أبرزه في أعلى المنيو.',
          'reason': 'تقييمه 5.0★ ومبيعاته قليلة.',
          'expectedImpact': 'زيادة المبيعات.',
          'relatedProduct': 'عصير مانجو فريش',
          'metrics': {},
        },
      ],
    };

    final bundle = SalesDecisionsBundle.fromJson(json);
    expect(bundle.totalDecisions, 2);
    expect(bundle.highPriorityCount, 1);
    expect(bundle.opportunityCount, 1);
    expect(bundle.analyzedReviews, 12);
    expect(bundle.analyzedOrders, 30);
    expect(bundle.decisions.length, 2);

    final first = bundle.decisions.first;
    expect(first.id, 'protect-8');
    expect(first.priority, 'high');
    expect(first.priorityLabel, 'أولوية عالية');
    expect(first.relatedProduct, 'كافيه لاتيه');
    expect(first.avgRating, 3.2);
    expect(first.reviewCount, 4);
    expect(first.salesQty, 15);
    expect(first.profitMargin, 63.6);

    final second = bundle.decisions[1];
    expect(second.avgRating, isNull);
    expect(second.profitMargin, isNull);
    expect(second.salesQty, 0);
  });

  test('FeedbackAnalytics.fromJson tolerates missing salesDecisions and parses when present', () {
    final withoutDecisions = FeedbackAnalytics.fromJson({
      'totalReviews': 0,
      'averageRating': 5.0,
      'satisfactionRate': 100,
    });
    expect(withoutDecisions.salesDecisions, isNull);

    final withDecisions = FeedbackAnalytics.fromJson({
      'totalReviews': 1,
      'averageRating': 5.0,
      'satisfactionRate': 100,
      'salesDecisions': {
        'summary': {'totalDecisions': 1, 'highPriorityCount': 0, 'opportunityCount': 1, 'analyzedReviews': 1, 'analyzedOrders': 0},
        'decisions': [
          {
            'id': 'hidden-gem-1',
            'type': 'hidden_gem',
            'priority': 'opportunity',
            'priorityLabel': 'فرصة نمو',
            'title': 'ترويج',
            'decision': 'اعرض الصنف',
            'reason': 'تقييم 5.0★',
            'expectedImpact': 'زيادة المبيعات',
          }
        ],
      },
    });
    expect(withDecisions.salesDecisions, isNotNull);
    expect(withDecisions.salesDecisions!.decisions.length, 1);
    expect(withDecisions.salesDecisions!.decisions.first.title, 'ترويج');
  });
}
