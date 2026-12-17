import test from 'node:test';
import assert from 'node:assert/strict';
import { generateSalesDecisions, normalizeArabic } from '../sales_decisions.js';

test('normalizeArabic normalizes alef, teh marbuta, alef maksura, tatweel, and diacritics', () => {
  assert.equal(normalizeArabic('تَأْخِيرٌ وَقَهْوَةٌ بَارِدَةٌ عَلَى الطَّاوِلَةِ'), 'تاخير وقهوه بارده علي الطاوله');
  assert.equal(normalizeArabic('أإآ ى ة سيّئة بطـــيئة'), 'ااا ي ه سييه بطييه');
});

test('returns collect_reviews onboarding decision when reviews and orders are empty', () => {
  const result = generateSalesDecisions({ reviews: [], products: [], orders: [] });
  assert.equal(result.summary.analyzedReviews, 0);
  assert.equal(result.summary.analyzedOrders, 0);
  assert.ok(result.summary.totalDecisions >= 1);
  assert.equal(result.decisions[0].type, 'collect_reviews');
  assert.ok(!Number.isNaN(result.summary.highPriorityCount));
});

test('emits high-priority protect_bestseller when top-selling product has low rating', () => {
  const products = [
    { product_code: 8, name: 'كافيه لاتيه', price: 55, cost_price: 20, category: 'hot_drinks', stock: 40 },
    { product_code: 1, name: 'قهوة تركي سادة', price: 30, cost_price: 10, category: 'hot_drinks', stock: 50 },
  ];
  const orders = Array.from({ length: 8 }, (_, idx) => ({
    total: 55,
    date_full: `2026-11-2${idx % 9}T18:00:00.000Z`,
    items: [{ id: 8, name: 'كافيه لاتيه', qty: 1, price: 55, cost_price: 20, category: 'hot_drinks' }],
  }));
  const reviews = [
    { product_code: 8, product_name: 'كافيه لاتيه', rating: 2, comment: 'طعمه مش مظبوط النهاردة', created_at: '2026-11-29T10:00:00Z' },
    { product_code: 8, product_name: 'كافيه لاتيه', rating: 3, comment: 'كان أفضل قبل كده', created_at: '2026-11-28T10:00:00Z' },
  ];

  const result = generateSalesDecisions({ reviews, products, orders });
  const protect = result.decisions.find((d) => d.type === 'protect_bestseller');
  assert.ok(protect, 'Expected protect_bestseller decision');
  assert.equal(protect.priority, 'high');
  assert.equal(protect.relatedProduct, 'كافيه لاتيه');
});

test('emits hidden_gem for high-rated low-selling product', () => {
  const products = [
    { product_code: 2, name: 'قهوة تركي مظبوط', price: 30, cost_price: 10, category: 'hot_drinks', stock: 50 },
    { product_code: 27, name: 'عصير مانجو فريش', price: 45, cost_price: 18, category: 'juices', stock: 30 },
  ];
  const orders = Array.from({ length: 10 }, () => ({
    total: 30,
    date_full: '2026-11-29T19:00:00.000Z',
    items: [{ id: 2, name: 'قهوة تركي مظبوط', qty: 1, price: 30, cost_price: 10, category: 'hot_drinks' }],
  }));
  const reviews = [
    { product_code: 27, product_name: 'عصير مانجو فريش', rating: 5, comment: 'تحفة وطعمه رهيب', created_at: '2026-11-29T12:00:00Z' },
    { product_code: 27, product_name: 'عصير مانجو فريش', rating: 5, comment: 'أفضل عصير مانجو', created_at: '2026-11-28T12:00:00Z' },
  ];

  const result = generateSalesDecisions({ reviews, products, orders });
  const gem = result.decisions.find((d) => d.type === 'hidden_gem');
  assert.ok(gem, 'Expected hidden_gem decision');
  assert.equal(gem.priority, 'opportunity');
  assert.equal(gem.relatedProduct, 'عصير مانجو فريش');
});

test('emits bundle pairing top-rated item with cross-category high-margin bestseller', () => {
  const products = [
    { product_code: 8, name: 'كافيه لاتيه', price: 55, cost_price: 20, category: 'hot_drinks', stock: 40 },
    { product_code: 27, name: 'عصير مانجو فريش', price: 45, cost_price: 18, category: 'juices', stock: 30 },
  ];
  const orders = Array.from({ length: 6 }, () => ({
    total: 55,
    date_full: '2026-11-29T20:00:00.000Z',
    items: [{ id: 8, name: 'كافيه لاتيه', qty: 1, price: 55, cost_price: 20, category: 'hot_drinks' }],
  }));
  const reviews = [
    { product_code: 27, product_name: 'عصير مانجو فريش', rating: 5, comment: 'رائع جدا', created_at: '2026-11-29T12:00:00Z' },
    { product_code: 8, product_name: 'كافيه لاتيه', rating: 5, comment: 'ممتاز', created_at: '2026-11-29T11:00:00Z' },
  ];

  const result = generateSalesDecisions({ reviews, products, orders });
  const bundle = result.decisions.find((d) => d.type === 'bundle');
  assert.ok(bundle, 'Expected bundle decision');
  assert.ok(bundle.decision.includes('عصير مانجو فريش'));
  assert.ok(bundle.decision.includes('كافيه لاتيه'));
});

test('extracts Arabic complaint themes only from low ratings and ignores positive praise', () => {
  const products = [
    { product_code: 18, name: 'آيس موكا شوكولاتة', price: 65, cost_price: 24, category: 'cold_drinks', stock: 30 },
  ];
  const praiseOnly = generateSalesDecisions({
    products,
    orders: [],
    reviews: [
      { product_code: 18, product_name: 'آيس موكا شوكولاتة', rating: 5, comment: 'خدمة سريعة ونظيفة والسعر ممتاز ومناسب جداً' },
    ],
  });
  assert.equal(praiseOnly.decisions.filter((d) => ['speed_ops', 'pricing_offer', 'quality_fix', 'service_ops'].includes(d.type)).length, 0);

  const complaints = generateSalesDecisions({
    products,
    orders: [],
    reviews: [
      { product_code: null, product_name: '', rating: 2, comment: 'الطلب اتأخر جدا والمشروب طعمه وحش والسعر غالي' },
      { product_code: 18, product_name: 'آيس موكا شوكولاتة', rating: 2, comment: 'الخدمة سيئة والطلب بطيء' },
    ],
  });
  assert.ok(complaints.decisions.some((d) => d.type === 'speed_ops'), 'Expected speed_ops');
  assert.ok(complaints.decisions.some((d) => d.type === 'pricing_offer'), 'Expected pricing_offer');
  assert.ok(complaints.decisions.some((d) => d.type === 'quality_fix'), 'Expected quality_fix');
  assert.ok(complaints.decisions.some((d) => d.type === 'service_ops'), 'Expected service_ops');

  // Mixed 3-star comment with positive quality/price/service phrases must not false-trigger unrelated themes
  const mixedThreeStar = generateSalesDecisions({
    products,
    orders: [],
    reviews: [
      { product_code: 18, product_name: 'آيس موكا شوكولاتة', rating: 3, comment: 'طعمها حلو والسعر ممتاز والخدمة سريعة على طول بس الطلب اتأخر' },
    ],
  });
  assert.ok(mixedThreeStar.decisions.some((d) => d.type === 'speed_ops'), 'Expected speed_ops for اتأخر');
  assert.equal(mixedThreeStar.decisions.some((d) => d.type === 'pricing_offer'), false, 'Should not false-trigger pricing_offer');
  assert.equal(mixedThreeStar.decisions.some((d) => d.type === 'quality_fix'), false, 'Should not false-trigger quality_fix');
  assert.equal(mixedThreeStar.decisions.some((d) => d.type === 'service_ops'), false, 'Should not false-trigger service_ops');
});

test('ignores synthetic note items (id: 9999) and avoids low-rated or mislabeled bundles', () => {
  const products = [
    { product_code: 8, name: 'كافيه لاتيه', price: 55, cost_price: 20, category: 'hot_drinks', stock: 40 },
    { product_code: 27, name: 'عصير مانجو فريش', price: 45, cost_price: 18, category: 'juices', stock: 30 },
    { product_code: 1, name: 'قهوة تركي سادة', price: 30, cost_price: 10, category: 'hot_drinks', stock: 50 },
  ];
  const orders = [
    {
      total: 55,
      date_full: '2026-11-29T20:00:00Z',
      items: [
        { id: 8, name: 'كافيه لاتيه', qty: 1, price: 55, cost_price: 20, category: 'hot_drinks' },
        { id: 9999, name: 'ملاحظة: بدون سكر | هاتف: 01012345678', qty: 1, price: 0, note: 'بدون سكر' },
      ],
    },
  ];
  const reviews = [
    { product_code: 8, product_name: 'كافيه لاتيه', rating: 5, comment: 'ممتاز' },
    { product_code: 27, product_name: 'عصير مانجو فريش', rating: 1, comment: 'سيئة جدا' },
  ];

  const result = generateSalesDecisions({ reviews, products, orders });
  for (const d of result.decisions) {
    assert.ok(!d.title.includes('01012345678') && !d.decision.includes('ملاحظة:'), 'Must not leak synthetic note item');
  }
  const bundle = result.decisions.find((d) => d.type === 'bundle');
  assert.ok(bundle, 'Expected bundle with same-category fallback when other category is 1-star');
  assert.ok(!bundle.decision.includes('عصير مانجو فريش') && !bundle.title.includes('عصير مانجو فريش'), 'Must not bundle 1-star item');
  assert.ok(!bundle.reason.includes('من فئة مكملة'), 'Same-category bundle must not claim complementary category');
});

test('handles malformed order items, null product reviews, and emits quiet_hours offer', () => {
  const products = [
    { product_code: 2, name: 'قهوة تركي مظبوط', price: 30, cost_price: 10, category: 'hot_drinks', stock: 50 },
  ];
  const orders = [
    ...Array.from({ length: 6 }, () => ({
      total: 30,
      date_full: '2026-11-29T20:00:00',
      items: [{ id: 2, name: 'قهوة تركي مظبوط', qty: 1, price: 30, cost_price: 10, category: 'hot_drinks' }],
    })),
    {
      total: 30,
      date_full: '2026-11-29T14:00:00',
      items: null,
    },
  ];
  const reviews = [
    { product_code: null, product_name: '', rating: 5, comment: 'قعدة رايقة' },
    { product_code: 2, product_name: 'قهوة تركي مظبوط', rating: 5, comment: 'أفضل قهوة' },
  ];

  const result = generateSalesDecisions({ reviews, products, orders });
  const quiet = result.decisions.find((d) => d.type === 'quiet_hours');
  assert.ok(quiet, 'Expected quiet_hours decision');
  assert.equal(quiet.priority, 'opportunity');
});
