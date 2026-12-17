import test from 'node:test';
import assert from 'node:assert/strict';
import {
    validateBaristaName,
    canCustomerEditOrder,
    parseStoredOrderMetadata,
    resolveMenuOrderPaidAmount,
    buildAndDeductMenuOrderPayload,
    restoreProductsStockForItems,
} from '../modules/kitchen_menu_orders.js';

test('validateBaristaName rejects empty or oversized names and trims valid names', () => {
    assert.equal(validateBaristaName('').ok, false);
    assert.equal(validateBaristaName('   ').ok, false);
    assert.equal(validateBaristaName('a'.repeat(101)).ok, false);

    const ok = validateBaristaName('  محمود سامي  ');
    assert.equal(ok.ok, true);
    assert.equal(ok.baristaName, 'محمود سامي');
});

test('canCustomerEditOrder allows pending order with valid token and blocks accepted or ready orders', () => {
    const pendingRow = {
        kitchen_status: 'pending',
        edit_token: 'tok-123',
        barista_name: null,
    };
    assert.equal(canCustomerEditOrder(pendingRow, 'tok-123').allowed, true);

    const wrongToken = canCustomerEditOrder(pendingRow, 'wrong');
    assert.equal(wrongToken.allowed, false);
    assert.equal(wrongToken.statusCode, 403);
    assert.equal(wrongToken.code, 'INVALID_EDIT_TOKEN');

    const acceptedRow = {
        kitchen_status: 'accepted',
        edit_token: 'tok-123',
        barista_name: 'محمود سامي',
    };
    const afterAccept = canCustomerEditOrder(acceptedRow, 'tok-123');
    assert.equal(afterAccept.allowed, false);
    assert.equal(afterAccept.statusCode, 409);
    assert.equal(afterAccept.code, 'ORDER_ALREADY_ACCEPTED');
    assert.equal(afterAccept.baristaName, 'محمود سامي');

    const readyRow = {
        kitchen_status: 'ready',
        edit_token: 'tok-123',
        barista_name: 'محمود سامي',
    };
    const afterReady = canCustomerEditOrder(readyRow, 'tok-123');
    assert.equal(afterReady.allowed, false);
    assert.equal(afterReady.statusCode, 409);
});

test('parseStoredOrderMetadata extracts table, customer, phone, notes, and real items', () => {
    const parsed = parseStoredOrderMetadata({
        table_name: 'طاولة 6 (أحمد - منيو)',
        payment_type: 'كاش عند الاستلام',
        items: [
            { id: 7, name: 'كابتشينو', category: 'hot_drinks', price: 50, qty: 2, note: 'سكر خفيف' },
            { id: 9999, name: 'ملاحظة: بدون ثلج | هاتف: 01012345678', price: 0, qty: 1, note: 'بدون ثلج | هاتف: 01012345678' },
        ],
    });

    assert.equal(parsed.baseTable, 'طاولة 6');
    assert.equal(parsed.customerName, 'أحمد');
    assert.equal(parsed.notes, 'بدون ثلج');
    assert.equal(parsed.customerPhone, '01012345678');
    assert.equal(parsed.items.length, 1);
    assert.equal(parsed.items[0].id, 7);
    assert.equal(parsed.items[0].qty, 2);
});

test('resolveMenuOrderPaidAmount validates payment >= total and calculates change', () => {
    const emptyRes = resolveMenuOrderPaidAmount('', 100);
    assert.equal(emptyRes.ok, true);
    assert.equal(emptyRes.customerPaidAmount, null);

    const lowRes = resolveMenuOrderPaidAmount(80, 100);
    assert.equal(lowRes.ok, false);

    const exactRes = resolveMenuOrderPaidAmount(200, 110);
    assert.equal(exactRes.ok, true);
    assert.equal(exactRes.customerPaidAmount, 200);
    assert.equal(exactRes.customerChangeAmount, 90);
});

test('buildAndDeductMenuOrderPayload applies tax only when tax_enabled is true and restoreProductsStockForItems skips id 9999', async () => {
    const createClient = (taxEnabled) => {
        const queries = [];
        return {
            queries,
            async query(sql, params) {
                queries.push({ sql, params });
                if (sql.includes('FROM products')) {
                    return { rows: [{ product_code: 7, name: 'كابتشينو', category: 'hot_drinks', price: 50, cost_price: 18, stock: 20 }] };
                }
                if (sql.includes('FROM tenants')) {
                    return { rows: [{ name: 'ASCS Cafe', tax_rate: 0.14, tax_enabled: taxEnabled }] };
                }
                return { rows: [] };
            },
        };
    };

    const clientWithTax = createClient(true);
    const resTax = await buildAndDeductMenuOrderPayload(clientWithTax, 1, {
        items: [{ id: 7, qty: 2 }],
        tableName: 'طاولة 3',
        custName: 'أحمد محمد',
        custPhone: '',
        orderNotes: '',
        parsePositiveInt: (v) => parseInt(v, 10) || null,
        deductRawMaterialsForOrder: async () => [],
    });
    assert.equal(resTax.subtotal, 100);
    assert.equal(resTax.taxEnabled, true);
    assert.equal(resTax.taxRate, 0.14);
    assert.equal(resTax.tax, 14);
    assert.equal(resTax.total, 114);

    const clientNoTax = createClient(false);
    const resNoTax = await buildAndDeductMenuOrderPayload(clientNoTax, 1, {
        items: [{ id: 7, qty: 2 }],
        tableName: 'طاولة 3',
        custName: 'أحمد محمد',
        custPhone: '',
        orderNotes: '',
        parsePositiveInt: (v) => parseInt(v, 10) || null,
        deductRawMaterialsForOrder: async () => [],
    });
    assert.equal(resNoTax.subtotal, 100);
    assert.equal(resNoTax.taxEnabled, false);
    assert.equal(resNoTax.taxRate, 0);
    assert.equal(resNoTax.tax, 0);
    assert.equal(resNoTax.total, 100);

    const restoreClient = createClient(true);
    await restoreProductsStockForItems(restoreClient, 1, [
        { id: 7, qty: 2 },
        { id: 9999, qty: 1 },
    ]);
    assert.equal(restoreClient.queries.length, 1);
    assert.deepEqual(restoreClient.queries[0].params, [2, 1, 7]);
});
