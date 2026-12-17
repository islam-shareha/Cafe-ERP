import test from 'node:test';
import assert from 'node:assert/strict';
import { normalizeRuleRange, computeApproxRuleDeduction } from '../modules/material_rules.js';

test('normalizeRuleRange validates min/max bounds and defaults max to min when omitted', () => {
    assert.equal(normalizeRuleRange(0, 10).ok, false);
    assert.equal(normalizeRuleRange(-5, 10).ok, false);
    assert.equal(normalizeRuleRange(15, 10).ok, false);

    const exact = normalizeRuleRange(0.012, '');
    assert.equal(exact.ok, true);
    assert.equal(exact.minQty, 0.012);
    assert.equal(exact.maxQty, 0.012);
    assert.equal(exact.avgQty, 0.012);

    const ranged = normalizeRuleRange(0.010, 0.015);
    assert.equal(ranged.ok, true);
    assert.equal(ranged.minQty, 0.01);
    assert.equal(ranged.maxQty, 0.015);
    assert.equal(ranged.avgQty, 0.013);
});

test('computeApproxRuleDeduction samples within [min, max] per unit', () => {
    const rule = {
        min_quantity_per_unit: 0.010,
        max_quantity_per_unit: 0.015,
    };

    assert.equal(computeApproxRuleDeduction(rule, 0), 0);
    assert.equal(computeApproxRuleDeduction(rule, 2, () => 0), 0.02);
    assert.equal(computeApproxRuleDeduction(rule, 2, () => 1), 0.03);
    assert.equal(computeApproxRuleDeduction(rule, 2, () => 0.5), 0.025);

    for (let i = 0; i < 20; i++) {
        const res = computeApproxRuleDeduction(rule, 3);
        assert.ok(res >= 0.03 && res <= 0.045, `Expected ${res} to be in [0.03, 0.045]`);
    }
});
