import test from 'node:test';
import assert from 'node:assert/strict';
import { resolveCheckoutLinePrice, sanitizeDraftPayload } from '../modules/drafts.js';

test('checkout ignores client price, cost, and discounts without discount permission', () => {
  const line = resolveCheckoutLinePrice(
    { price: 40, cost_price: 20, wholesale_price: 30, wholesale_of_wholesale_price: 25 },
    { price: 1, cost_price: 0.01, itemDiscount: 39, useCustomPrice: true, customPrice: 1 },
    { allowPriceOverrides: false }
  );
  assert.equal(line.unitPrice, 40);
  assert.equal(line.netUnitPrice, 40);
  assert.equal(line.itemDiscount, 0);
  assert.equal(line.itemCost, 20);
});

test('checkout honors custom price only when caller grants the existing discount permission', () => {
  const line = resolveCheckoutLinePrice(
    { price: 40, cost_price: 20, wholesale_price: 30, wholesale_of_wholesale_price: 25 },
    { price: 1, customPrice: 15, useCustomPrice: true, itemDiscount: 2 },
    { allowPriceOverrides: true }
  );
  assert.equal(line.unitPrice, 15);
  assert.equal(line.netUnitPrice, 13);
  assert.equal(line.itemDiscount, 2);
});

test('draft payload preserves price override intent for permission check at checkout', () => {
  const draft = sanitizeDraftPayload({
    items: [{ id: 5, name: 'Coffee', price: 12, useCustomPrice: true, customPrice: 12, itemDiscount: 1, priceType: 'RETAIL' }],
  });
  assert.equal(draft.items[0].useCustomPrice, true);
  assert.equal(draft.items[0].customPrice, 12);
  assert.equal(draft.items[0].itemDiscount, 1);
});
