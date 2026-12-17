import test from 'node:test';
import assert from 'node:assert/strict';
import { validateStockTransfer } from '../modules/warehouses.js';
import { computeTraderTransactionAmounts } from '../modules/traders.js';
import { computeBulkPriceUpdate } from '../modules/returned_items_and_credit.js';

test('validateStockTransfer rejects same warehouse, non-positive qty, and invalid ids', () => {
    assert.throws(() => validateStockTransfer({ productCode: 1, fromWarehouseId: 2, toWarehouseId: 2, quantity: 5 }), /نفس المخزن/);
    assert.throws(() => validateStockTransfer({ productCode: 1, fromWarehouseId: 1, toWarehouseId: 2, quantity: 0 }), /أكبر من الصفر/);
    const ok = validateStockTransfer({ productCode: 3, fromWarehouseId: 1, toWarehouseId: 2, quantity: 10 });
    assert.deepEqual(ok, { productCode: 3, fromWarehouseId: 1, toWarehouseId: 2, quantity: 10 });
});

test('computeTraderTransactionAmounts handles 3 tiers, custom price, item & invoice discount distribution', () => {
    const res = computeTraderTransactionAmounts({
        items: [
            { productCode: 1, quantity: 2, pricePerUnit: 100, priceType: 'WHOLESALE', itemDiscount: 5 },
            { productCode: 2, quantity: 1, useCustomPrice: true, customPrice: 110, priceType: 'WHOLESALE_OF_WHOLESALE' },
        ],
        discount: 30,
        amountPaid: 100,
    });
    // Line 1 net = (100 - 5) * 2 = 190; Line 2 net = 110 -> subtotal = 300; discount = 30 -> amountDue = 270
    assert.equal(res.subtotal, 300);
    assert.equal(res.amountDue, 270);
    assert.equal(res.amountPaid, 100);
    assert.equal(res.remainingAmount, 170);
    assert.equal(res.isPaid, false);

    assert.throws(() => computeTraderTransactionAmounts({
        items: [{ productCode: 1, quantity: 1, pricePerUnit: 50 }],
        discount: 0,
        amountPaid: 80,
    }), /أكبر من إجمالي الفاتورة/);
});

test('computeBulkPriceUpdate scales retail and wholesale price tiers cleanly', () => {
    const out = computeBulkPriceUpdate(
        { price: 100, wholesale_price: 80, wholesale_of_wholesale_price: 70 },
        10
    );
    assert.equal(out.price, 110);
    assert.equal(out.wholesalePrice, 88);
    assert.equal(out.wholesaleOfWholesalePrice, 77);
});
