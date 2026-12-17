/**
 * Helpers for category material deduction rules:
 * - Global / per-rule enable/disable support
 * - Approximate range (min -> max) deduction sampling
 */

export function normalizeRuleRange(minRaw, maxRaw) {
    const minVal = parseFloat(minRaw);
    const hasMax = maxRaw !== undefined && maxRaw !== null && String(maxRaw).trim() !== '';
    const maxVal = hasMax ? parseFloat(maxRaw) : minVal;

    if (isNaN(minVal) || minVal <= 0 || minVal > 100000) {
        return { ok: false, error: 'الحد الأدنى للكمية المخصومة يجب أن يكون أكبر من صفر' };
    }
    if (isNaN(maxVal) || maxVal < minVal || maxVal > 100000) {
        return { ok: false, error: 'الحد الأقصى للكمية يجب أن يكون أكبر من أو يساوي الحد الأدنى' };
    }

    const minQty = Number(minVal.toFixed(3));
    const maxQty = Number(maxVal.toFixed(3));
    const avgQty = Number(((minQty + maxQty) / 2).toFixed(3));

    return { ok: true, minQty, maxQty, avgQty };
}

export function computeApproxRuleDeduction(rule, count, randFn = Math.random) {
    const qtyCount = Number(count) || 0;
    if (qtyCount <= 0) return 0;

    const min = Number(rule?.min_quantity_per_unit ?? rule?.qty_per_unit ?? rule?.quantity_per_unit ?? 0);
    const max = Number(rule?.max_quantity_per_unit ?? rule?.qty_per_unit ?? rule?.quantity_per_unit ?? min);
    if (min <= 0) return 0;
    if (max <= min) {
        return Number((qtyCount * min).toFixed(3));
    }

    let total = 0;
    const wholeUnits = Math.floor(qtyCount);
    const fracUnit = qtyCount - wholeUnits;
    for (let i = 0; i < wholeUnits; i++) {
        total += min + randFn() * (max - min);
    }
    if (fracUnit > 0) {
        total += fracUnit * (min + randFn() * (max - min));
    }
    return Number(total.toFixed(3));
}
