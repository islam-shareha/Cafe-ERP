/**
 * محرك توليد قرارات زيادة المبيعات المبني على آراء العملاء والمبيعات.
 */

const PRIORITY_META = {
  high: { label: 'أولوية عالية', weight: 3 },
  medium: { label: 'أولوية متوسطة', weight: 2 },
  opportunity: { label: 'فرصة نمو', weight: 1 },
};

const COMPLAINT_THEMES = [
  {
    type: 'speed_ops',
    priority: 'high',
    keywords: ['تاخير', 'متاخر', 'اتاخر', 'تاخر', 'بطء', 'بطيي', 'بطييه', 'وقت طويل', 'استنيت', 'انتظار', 'اتاخرت', 'طول في', 'طول كتير', 'اخد وقت'],
    negations: ['مفيش تاخير', 'بدون تاخير', 'لا يوجد تاخير', 'من غير تاخير'],
    title: 'تسريع التحضير لتفادي خسارة الزبائن',
    buildDecision: (topProduct) =>
      topProduct
        ? `جهّز مكونات "${topProduct}" مسبقاً قبل ساعة الذروة وراقب زمن تحضيره في البار.`
        : 'قلّل وقت التحضير عبر تجهيز المكونات الأساسية مسبقاً قبل ساعات الذروة.',
    buildImpact: () => 'تقليل إلغاء الطلبات ورفع معدل تكرار زيارة العملاء في أوقات الذروة.',
  },
  {
    type: 'quality_fix',
    priority: 'high',
    keywords: ['بارد', 'بارده', 'ساقع', 'ساقعه', 'ناشف', 'ناشفه', 'قديم', 'قديمه', 'مسكر', 'مالح', 'محروق', 'وحش', 'وحشه', 'سيي', 'سييه', 'مش مظبوط', 'مش مضبوط', 'طعم سيي', 'طعم وحش', 'طعمه مش', 'طعمها مش', 'جوده سييه', 'جوده وحشه', 'مش حلو', 'مش طازه'],
    title: 'مراجعة جودة وطعم المشروبات المنتقدة',
    buildDecision: (topProduct) =>
      topProduct
        ? `راجع وصفة ودرجة حرارة تقديم "${topProduct}" مع الباريستا قبل التوسع في تسويقه.`
        : 'راجع معايير التحضير ودرجة حرارة التقديم للمشروبات التي وردت عنها ملاحظات جودة.',
    buildImpact: () => 'رفع التقييم العام وحماية الإيرادات المتكررة من تراجع رضا العملاء.',
  },
  {
    type: 'pricing_offer',
    priority: 'medium',
    keywords: ['غالي', 'غاليه', 'مكلف', 'مكلفه', 'مبالغ', 'غلو', 'سعر عالي', 'اسعار عاليه', 'سعره عالي', 'سعره غالي', 'السعر عالي', 'السعر غالي', 'اسعار مرتفعه', 'مرتفع'],
    title: 'طرح عرض قيمة أو كومبو لمعالجة حساسية السعر',
    buildDecision: (topProduct) =>
      topProduct
        ? `قدّم "${topProduct}" ضمن باكدج أو حجم اقتصادي أو عرض ساعات الهدوء لزيادة الإحساس بالقيمة.`
        : 'قدّم باقات كومبو أو عروض ساعات الهدوء بخصم مدروس بدل خفض السعر الأساسي.',
    buildImpact: () => 'زيادة معدل تحويل المتصفحين لطلبات فعلية دون التضحية بهامش الربح.',
  },
  {
    type: 'service_ops',
    priority: 'medium',
    keywords: ['خدمه سييه', 'خدمه وحشه', 'خدمه بطييه', 'سوء خدمه', 'معامله سييه', 'معامله وحشه', 'اسلوب وحش', 'اسلوب سيي', 'مش نضيف', 'مش نظيف', 'دوشه', 'ازعاج', 'تنظيم سيي'],
    title: 'تحسين تجربة الصالة والخدمة لرفع المبيعات المتكررة',
    buildDecision: () => 'اعمل متابعة سريعة مع طاقم الصالة على سرعة الاستقبال ونظافة الطاولات وتنظيم الـ QR.',
    buildImpact: () => 'تحويل الزوار الجدد إلى عملاء دائمين ورفع متوسط الجلسة والإنفاق.',
  },
];

/**
 * تطبيع النص العربي لتوحيد الهمزات والتاء المربوطة والألف المقصورة وحذف التشكيل والتطويل.
 */
export function normalizeArabic(text) {
  if (!text) return '';
  return String(text)
    .toLowerCase()
    .replace(/[\u0640\u064B-\u065F\u0670]/g, '')
    .replace(/[أإآ]/g, 'ا')
    .replace(/ة/g, 'ه')
    .replace(/[ىئ]/g, 'ي')
    .replace(/ؤ/g, 'و')
    .replace(/ء/g, '')
    .replace(/[^\p{L}\p{N}\s]/gu, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function round1(val) {
  return Number.isFinite(val) ? parseFloat(val.toFixed(1)) : 0;
}

function makeProductKey(code, name) {
  const numCode = Number(code);
  if (Number.isInteger(numCode) && numCode > 0) return `code:${numCode}`;
  const normName = normalizeArabic(name);
  return normName ? `name:${normName}` : null;
}

function buildProductAggregates(products, orders, reviews) {
  const map = new Map();
  const byName = new Map();

  const ensureEntry = (code, name, extra = {}) => {
    const numCode = Number(code);
    const validCode = Number.isInteger(numCode) && numCode > 0 ? numCode : null;
    const cleanName = String(name || '').trim();
    const norm = normalizeArabic(cleanName);
    let entry = (validCode && map.get(`code:${validCode}`)) || (norm && byName.get(norm)) || null;

    if (!entry) {
      const key = makeProductKey(validCode, cleanName);
      if (!key) return null;
      entry = {
        key,
        code: validCode,
        name: cleanName || `صنف #${validCode}`,
        category: extra.category || 'other',
        price: Number(extra.price) || 0,
        costPrice: Number(extra.cost_price ?? extra.costPrice) || 0,
        stock: Number(extra.stock) || 0,
        salesQty: 0,
        revenue: 0,
        cost: 0,
        reviewCount: 0,
        ratingSum: 0,
        negativeCount: 0,
        neutralCount: 0,
      };
      map.set(key, entry);
      if (norm) byName.set(norm, entry);
    } else {
      if (validCode && !entry.code) entry.code = validCode;
      if (cleanName && entry.name.startsWith('صنف #')) entry.name = cleanName;
      if (extra.category && entry.category === 'other') entry.category = extra.category;
      if (extra.price && !entry.price) entry.price = Number(extra.price);
      if (extra.cost_price && !entry.costPrice) entry.costPrice = Number(extra.cost_price);
    }
    return entry;
  };

  for (const p of products) {
    ensureEntry(p.product_code ?? p.id, p.name, p);
  }

  const hourlyCounts = Array.from({ length: 24 }, (_, hour) => ({ hour, orders: 0 }));

  for (const ord of orders) {
    const dt = ord?.date_full ? new Date(ord.date_full) : null;
    if (dt && !Number.isNaN(dt.getTime())) {
      hourlyCounts[dt.getHours()].orders += 1;
    }
    const items = Array.isArray(ord?.items) ? ord.items : [];
    for (const item of items) {
      if (!item || typeof item !== 'object') continue;
      const rawCode = Number(item.id ?? item.product_code);
      const rawName = String(item.name || '').trim();
      // تجاهل بنود الملاحظات المصطنعة من طلبات الـ QR (id: 9999) حتى لا تفسد التحليل أو تسرب أرقام العملاء
      if (rawCode === 9999 || rawName.startsWith('ملاحظة:') || (item.note !== undefined && (Number(item.price) || 0) === 0)) {
        continue;
      }
      const qty = Math.max(0, Number(item.qty) || 0);
      if (qty === 0) continue;
      const entry = ensureEntry(item.id ?? item.product_code, item.name, item);
      if (!entry) continue;
      const price = Number(item.price) || entry.price || 0;
      const costPrice = Number(item.cost_price) || entry.costPrice || 0;
      entry.salesQty += qty;
      entry.revenue += price * qty;
      entry.cost += costPrice * qty;
    }
  }

  for (const rev of reviews) {
    const rating = Number(rev?.rating) || 0;
    const entry = ensureEntry(rev?.product_code, rev?.product_name);
    if (!entry) continue;
    entry.reviewCount += 1;
    entry.ratingSum += rating;
    if (rating <= 2) entry.negativeCount += 1;
    else if (rating === 3) entry.neutralCount += 1;
  }

  const list = [...map.values()].map((e) => {
    const avgRating = e.reviewCount > 0 ? round1(e.ratingSum / e.reviewCount) : null;
    const profit = e.revenue - e.cost;
    const profitMargin = e.revenue > 0 ? round1((profit / e.revenue) * 100) : e.price > 0 ? round1(((e.price - e.costPrice) / e.price) * 100) : null;
    return { ...e, avgRating, profit, profitMargin };
  });

  return { productStats: list, hourlyCounts };
}

function makeDecision({ id, type, priority, title, decision, reason, expectedImpact, relatedProduct = null, score = 0, metrics = {} }) {
  const meta = PRIORITY_META[priority] || PRIORITY_META.opportunity;
  return {
    id,
    type,
    priority,
    priorityLabel: meta.label,
    title,
    decision,
    reason,
    expectedImpact,
    relatedProduct,
    metrics: {
      avgRating: metrics.avgRating ?? null,
      reviewCount: metrics.reviewCount ?? 0,
      salesQty: metrics.salesQty ?? 0,
      revenue: round1(metrics.revenue ?? 0),
      profitMargin: metrics.profitMargin ?? null,
    },
    _score: meta.weight * 100 + score,
  };
}

function evaluateComplaintThemes(reviews) {
  const decisions = [];
  const lowRated = reviews.filter((r) => Number(r?.rating) <= 3 && String(r?.comment || '').trim() !== '');

  for (const theme of COMPLAINT_THEMES) {
    const matches = [];
    const productHits = new Map();

    for (const rev of lowRated) {
      const normComment = normalizeArabic(rev.comment);
      if (theme.negations && theme.negations.some((neg) => normComment.includes(neg))) continue;
      if (!theme.keywords.some((kw) => normComment.includes(kw))) continue;
      matches.push(rev);
      const pName = String(rev.product_name || '').trim();
      if (pName) productHits.set(pName, (productHits.get(pName) || 0) + 1);
    }

    if (matches.length === 0) continue;

    let topProduct = null;
    let topCount = 0;
    for (const [name, cnt] of productHits.entries()) {
      if (cnt > topCount) {
        topProduct = name;
        topCount = cnt;
      }
    }

    const avgThemeRating = round1(matches.reduce((s, r) => s + (Number(r.rating) || 0), 0) / matches.length);
    decisions.push(
      makeDecision({
        id: `theme-${theme.type}`,
        type: theme.type,
        priority: theme.priority,
        title: theme.title,
        decision: theme.buildDecision(topProduct),
        reason: `تم رصد ${matches.length} ${matches.length === 1 ? 'تقييم منخفض' : 'تقييمات منخفضة'} (متوسط ${avgThemeRating}★) يشير إلى هذه الملاحظة${topProduct ? ` خصوصاً في "${topProduct}"` : ''}.`,
        expectedImpact: theme.buildImpact(),
        relatedProduct: topProduct,
        score: matches.length * 10,
        metrics: { avgRating: avgThemeRating, reviewCount: matches.length },
      })
    );
  }

  return decisions;
}

function findQuietHoursOpportunity(hourlyCounts, topRatedList) {
  const totalOrders = hourlyCounts.reduce((s, h) => s + h.orders, 0);
  if (totalOrders < 4 || topRatedList.length === 0) return null;

  const operatingHours = hourlyCounts.filter((h) => h.hour >= 9 && h.hour <= 23);
  const peak = [...operatingHours].sort((a, b) => b.orders - a.orders)[0];
  if (!peak || peak.orders < 2) return null;

  const quiet = [...operatingHours]
    .filter((h) => h.hour !== peak.hour && h.orders <= Math.floor(peak.orders / 3))
    .sort((a, b) => a.orders - b.orders)[0];
  if (!quiet) return null;

  const starItem = topRatedList[0];
  const fromHour = `${quiet.hour}:00`;
  const toHour = `${(quiet.hour + 2) % 24}:00`;

  return makeDecision({
    id: `quiet-hours-${quiet.hour}`,
    type: 'quiet_hours',
    priority: 'opportunity',
    title: `تنشيط المبيعات في ساعات الهدوء (${fromHour} – ${toHour})`,
    decision: `أطلق عرض "الساعة السعيدة" بخصم 10–15% على "${starItem.name}" والأصناف الأعلى تقييماً ما بين ${fromHour} و${toHour}.`,
    reason: `ساعة الذروة تسجل ${peak.orders} طلبات بينما الساعة ${fromHour} تسجل ${quiet.orders} طلبات فقط، و"${starItem.name}" حاصل على ${starItem.avgRating}★.`,
    expectedImpact: 'استغلال طاقة التشغيل غير المستغلة وزيادة طلبات الفترة الهادئة.',
    relatedProduct: starItem.name,
    score: 12,
    metrics: {
      avgRating: starItem.avgRating,
      reviewCount: starItem.reviewCount,
      salesQty: starItem.salesQty,
      revenue: starItem.revenue,
      profitMargin: starItem.profitMargin,
    },
  });
}

/**
 * توليد قائمة قرارات لزيادة المبيعات مرتبة حسب الأولوية والأثر.
 */
export function generateSalesDecisions({ reviews = [], products = [], orders = [] } = {}) {
  const safeReviews = Array.isArray(reviews) ? reviews : [];
  const safeProducts = Array.isArray(products) ? products : [];
  const safeOrders = Array.isArray(orders) ? orders : [];

  if (safeReviews.length === 0) {
    const fallback = makeDecision({
      id: 'collect-reviews-onboarding',
      type: 'collect_reviews',
      priority: 'medium',
      title: 'فعّل جمع آراء العملاء لبدء اقتراحات زيادة البيع',
      decision: 'اطلب من الكاشير والويتر تشجيع العملاء على تقييم طلباتهم عبر كيو آر المنيو أو إضافة حافز بسيط لأول تقييم.',
      reason: 'لا توجد تقييمات عملاء مسجلة حالياً لتحليل نقاط القوة وفرص التحسين.',
      expectedImpact: 'بمجرد وصول أول 3–5 تقييمات سيقترح النظام عروضاً وقرارات مخصصة لزيادة المبيعات.',
      score: 10,
    });
    const { _score, ...clean } = fallback;
    return {
      summary: {
        totalDecisions: 1,
        highPriorityCount: 0,
        opportunityCount: 0,
        analyzedReviews: 0,
        analyzedOrders: safeOrders.length,
      },
      decisions: [clean],
    };
  }

  const { productStats, hourlyCounts } = buildProductAggregates(safeProducts, safeOrders, safeReviews);
  const totalSalesQty = productStats.reduce((s, p) => s + p.salesQty, 0);
  const soldProducts = productStats.filter((p) => p.salesQty > 0);
  const avgSalesQty = soldProducts.length > 0 ? totalSalesQty / soldProducts.length : 0;

  const candidates = [];

  // 1. حماية الأصناف الأكثر مبيعاً عندما ينخفض تقييمها
  const atRisk = productStats
    .filter((p) => p.reviewCount >= 2 && p.avgRating !== null && p.avgRating < 4.0 && p.salesQty >= Math.max(3, avgSalesQty * 0.7))
    .sort((a, b) => b.salesQty - a.salesQty || a.avgRating - b.avgRating);

  for (const p of atRisk.slice(0, 2)) {
    candidates.push(
      makeDecision({
        id: `protect-${p.key}`,
        type: 'protect_bestseller',
        priority: 'high',
        title: `احمِ مبيعات "${p.name}" بمراجعة الجودة فوراً`,
        decision: `راجع خامات وطريقة تحضير "${p.name}" مع الطاقم اليوم قبل تراجع الطلب المتكرر عليه.`,
        reason: `الصنف حقق ${p.salesQty} مبيعات لكن تقييمه تراجع إلى ${p.avgRating}★ من ${p.reviewCount} آراء.`,
        expectedImpact: 'الحفاظ على العملاء المتكررين ومنع هبوط مبيعات أحد أهم أصناف المنيو.',
        relatedProduct: p.name,
        score: p.salesQty * 3 + (5 - p.avgRating) * 10,
        metrics: {
          avgRating: p.avgRating,
          reviewCount: p.reviewCount,
          salesQty: p.salesQty,
          revenue: p.revenue,
          profitMargin: p.profitMargin,
        },
      })
    );
  }

  // 2. تحليل شكاوى التعليقات العربية (للتقييمات <= 3)
  candidates.push(...evaluateComplaintThemes(safeReviews));

  // 3. الكنوز المخفية: تقييم عالي + مبيعات قليلة
  const topRated = productStats
    .filter((p) => p.reviewCount >= 1 && p.avgRating !== null && p.avgRating >= 4.4)
    .sort((a, b) => b.avgRating - a.avgRating || b.reviewCount - a.reviewCount);

  const lowSaleThreshold = soldProducts.length > 0 ? Math.max(1, Math.floor(avgSalesQty * 0.6)) : 1;
  const hiddenGems = topRated.filter((p) => p.salesQty <= lowSaleThreshold);

  for (const p of hiddenGems.slice(0, 2)) {
    candidates.push(
      makeDecision({
        id: `hidden-gem-${p.key}`,
        type: 'hidden_gem',
        priority: 'opportunity',
        title: `روّج لـ "${p.name}" — تقييم ممتاز ومبيعات أقل من المتوقع`,
        decision: `ثبّت "${p.name}" في أعلى منيو الـ QR بوسم "الأعلى تقييماً ⭐" ووجّه الويتر لترشيحه للعملاء.`,
        reason: `تقييمه ${p.avgRating}★ (${p.reviewCount} ${p.reviewCount === 1 ? 'رأي' : 'آراء'}) بينما مبيعاته ${p.salesQty} فقط${avgSalesQty > 0 ? ` مقارنة بمتوسط ${round1(avgSalesQty)}` : ''}.`,
        expectedImpact: 'رفع مبيعات صنف مضمون الرضا دون تكلفة إعلانية.',
        relatedProduct: p.name,
        score: p.avgRating * 5 + p.reviewCount * 2,
        metrics: {
          avgRating: p.avgRating,
          reviewCount: p.reviewCount,
          salesQty: p.salesQty,
          revenue: p.revenue,
          profitMargin: p.profitMargin,
        },
      })
    );
  }

  // 4. فرص عروض الكومبو (Cross-sell)
  const bestSellers = [...productStats]
    .filter((p) => p.salesQty > 0 && (p.avgRating === null || p.avgRating >= 4.0))
    .sort((a, b) => b.salesQty - a.salesQty || (b.profitMargin ?? 0) - (a.profitMargin ?? 0));

  if (topRated.length > 0) {
    const anchor = topRated[0];
    const partner =
      bestSellers.find((b) => b.key !== anchor.key && b.category !== anchor.category) ||
      productStats.find((b) => b.key !== anchor.key && b.category !== anchor.category && (b.avgRating === null || b.avgRating >= 4.0) && (b.profitMargin ?? 0) >= 40) ||
      bestSellers.find((b) => b.key !== anchor.key) ||
      productStats.find((b) => b.key !== anchor.key && (b.avgRating === null || b.avgRating >= 4.0) && (b.profitMargin ?? 0) >= 40);

    if (partner) {
      const complementaryText = partner.category !== anchor.category ? ' من فئة مكملة' : '';
      candidates.push(
        makeDecision({
          id: `bundle-${anchor.key}-${partner.key}`,
          type: 'bundle',
          priority: 'opportunity',
          title: `أطلق عرض كومبو: ${anchor.name} + ${partner.name}`,
          decision: `اجمع "${anchor.name}" مع "${partner.name}" في عرض كومبو بسعر أقل 10% من شرائهما منفصلين.`,
          reason: `"${anchor.name}" حاصل على ${anchor.avgRating}★، و"${partner.name}" ${partner.salesQty > 0 ? `من الأكثر طلباً (${partner.salesQty} مبيعات)` : 'يحقق هامش ربح جيد'}${complementaryText}.`,
          expectedImpact: 'رفع متوسط قيمة الفاتورة وزيادة مبيعات الأصناف المكملة.',
          relatedProduct: anchor.name,
          score: 18 + (partner.salesQty > 0 ? 5 : 0),
          metrics: {
            avgRating: anchor.avgRating,
            reviewCount: anchor.reviewCount,
            salesQty: anchor.salesQty,
            revenue: anchor.revenue,
            profitMargin: anchor.profitMargin,
          },
        })
      );
    }
  }

  // 5. استغلال ساعات الهدوء
  const quietDecision = findQuietHoursOpportunity(hourlyCounts, topRated);
  if (quietDecision) candidates.push(quietDecision);

  // ضمان وجود قرار واحد على الأقل إذا كانت كل التقييمات إيجابية ولم تنطبق القواعد السابقة
  if (candidates.length === 0) {
    candidates.push(
      makeDecision({
        id: 'leverage-positive-reviews',
        type: 'collect_reviews',
        priority: 'opportunity',
        title: 'استثمر التقييمات الإيجابية في عرض ولاء للعملاء',
        decision: 'أضف عرض "الزيارة الخامسة بخصم أو مشروب مجاني" للمشتركين من عملاء الـ QR أصحاب التقييمات الإيجابية.',
        reason: `لديك ${safeReviews.length} تقييمات حالية دون شكاوى متكررة، مما يعني جاهزية الكافيه للتوسع في برامج الولاء.`,
        expectedImpact: 'زيادة معدل تكرار الزيارة ورفع المبيعات الشهرية المستقرة.',
        score: 5,
      })
    );
  }

  const seen = new Set();
  const finalDecisions = candidates
    .sort((a, b) => b._score - a._score)
    .filter((d) => {
      if (seen.has(d.id)) return false;
      seen.add(d.id);
      return true;
    })
    .slice(0, 6)
    .map(({ _score, ...rest }) => rest);

  return {
    summary: {
      totalDecisions: finalDecisions.length,
      highPriorityCount: finalDecisions.filter((d) => d.priority === 'high').length,
      opportunityCount: finalDecisions.filter((d) => d.priority === 'opportunity').length,
      analyzedReviews: safeReviews.length,
      analyzedOrders: safeOrders.length,
    },
    decisions: finalDecisions,
  };
}
