import test from 'node:test';
import assert from 'node:assert/strict';
import {
    generatePrintKey,
    isBridgeConnected,
    normalizeKitchenSettingsInput,
    buildKitchenTicketPayload,
    enqueueKitchenPrintJobIfEnabled,
    buildTestKitchenPayload,
} from '../modules/kitchen_print_queue.js';
import {
    parseHostPort,
    bmpBufferToEscPosRaster,
} from '../../PrintAgent/kitchen-print-agent.mjs';

test('normalizeKitchenSettingsInput validates print modes and printer types', () => {
    const okRes = normalizeKitchenSettingsInput({
        kitchenScreenEnabled: false,
        kitchenPrinterEnabled: true,
        kitchenPrintMode: 'direct_bridge',
        kitchenPrinterType: 'network',
        kitchenPrinterTarget: '  192.168.1.200:9100  ',
    });
    assert.equal(okRes.ok, true);
    assert.equal(okRes.screenEnabled, false);
    assert.equal(okRes.printerEnabled, true);
    assert.equal(okRes.printMode, 'direct_bridge');
    assert.equal(okRes.printerType, 'network');
    assert.equal(okRes.printerTarget, '192.168.1.200:9100');

    const badMode = normalizeKitchenSettingsInput({ kitchenPrintMode: 'bluetooth_magic' });
    assert.equal(badMode.ok, false);

    const badType = normalizeKitchenSettingsInput({ kitchenPrinterType: 'fax' });
    assert.equal(badType.ok, false);
});

test('buildKitchenTicketPayload filters synthetic 9999 note row into orderNote', () => {
    const payload = buildKitchenTicketPayload({
        orderId: '4512',
        shiftOrderNumber: 14,
        table: 'طاولة 3',
        time: '12:15 م',
        customerName: 'كريم أحمد',
        paymentType: 'كاش',
        cafeName: 'ASCS Cafe',
        items: [
            { id: 1, name: 'كابتشينو', qty: 2, note: 'سكر قليل' },
            { id: 9999, name: 'ملاحظة: بدون رغوة | هاتف: 0101234', qty: 1 },
        ],
    });
    assert.equal(payload.orderNumber, '14');
    assert.equal(payload.items.length, 1);
    assert.equal(payload.items[0].name, 'كابتشينو');
    assert.equal(payload.items[0].qty, 2);
    assert.equal(payload.orderNote, 'بدون رغوة | هاتف: 0101234');
});

test('enqueueKitchenPrintJobIfEnabled skips when browser mode and enqueues in direct_bridge mode', async () => {
    const queries = [];
    const fakeClientBrowser = {
        async query(sql, params) {
            queries.push({ sql, params });
            return { rows: [{ printerEnabled: true, printMode: 'browser', cafeName: 'ASCS Cafe' }] };
        },
    };
    const skipped = await enqueueKitchenPrintJobIfEnabled(fakeClientBrowser, {
        tenantId: 1,
        orderId: 99,
        ticketPayload: buildTestKitchenPayload('ASCS Cafe'),
    });
    assert.equal(skipped, null);
    assert.equal(queries.length, 1);

    let insertParams = null;
    const fakeClientBridge = {
        async query(sql, params) {
            if (sql.includes('FROM tenants')) {
                return { rows: [{ printerEnabled: true, printMode: 'direct_bridge', cafeName: 'كافيه النيل' }] };
            }
            insertParams = params;
            return { rows: [{ id: 77, tenant_id: 1, order_id: 99, status: 'pending' }] };
        },
    };
    const enqueued = await enqueueKitchenPrintJobIfEnabled(fakeClientBridge, {
        tenantId: 1,
        orderId: 99,
        ticketPayload: buildTestKitchenPayload('ASCS Cafe'),
    });
    assert.equal(enqueued.id, 77);
    assert.equal(enqueued.status, 'pending');
    assert.ok(insertParams[2].includes('كافيه النيل'));
});

test('isBridgeConnected and generatePrintKey behave deterministically', () => {
    const key = generatePrintKey();
    assert.equal(key.length, 40);
    const now = 1_700_000_000_000;
    assert.equal(isBridgeConnected(new Date(now - 5000).toISOString(), now), true);
    assert.equal(isBridgeConnected(new Date(now - 40000).toISOString(), now), false);
    assert.equal(isBridgeConnected(null, now), false);
});

test('parseHostPort and bmpBufferToEscPosRaster produce valid GS v 0 header and cut footer', () => {
    assert.deepEqual(parseHostPort('192.168.1.200:9100'), { host: '192.168.1.200', port: 9100 });
    assert.deepEqual(parseHostPort('192.168.1.50'), { host: '192.168.1.50', port: 9100 });

    // Construct minimal 8x2 24bpp BMP (pixel (0,0) black, rest white)
    const width = 8;
    const height = 2;
    const stride = 24; // 8 * 3 = 24 (multiple of 4)
    const dataSize = stride * height;
    const buf = Buffer.alloc(54 + dataSize, 255); // all white
    buf.write('BM', 0);
    buf.writeUInt32LE(54 + dataSize, 2);
    buf.writeUInt32LE(54, 10);
    buf.writeUInt32LE(40, 14);
    buf.writeInt32LE(width, 18);
    buf.writeInt32LE(height, 22); // bottom-up
    buf.writeUInt16LE(1, 26);
    buf.writeUInt16LE(24, 28);
    // Row y=0 (top row visually) is srcY = 1 (bottom-up), pixel x=0 black (B=0,G=0,R=0)
    buf[54 + stride + 0] = 0;
    buf[54 + stride + 1] = 0;
    buf[54 + stride + 2] = 0;

    const escpos = bmpBufferToEscPosRaster(buf);
    // Starts with ESC @ (1B 40) + GS v 0 0 (1D 76 30 00) + xL=1, xH=0 + yL=2, yH=0
    assert.deepEqual([...escpos.subarray(0, 10)], [0x1b, 0x40, 0x1d, 0x76, 0x30, 0x00, 1, 0, 2, 0]);
    // Top row pixel x=0 -> bit 7 set (0x80), second row white (0x00)
    assert.equal(escpos[10], 0x80);
    assert.equal(escpos[11], 0x00);
    // Ends with partial cut command GS V 66 0
    assert.deepEqual([...escpos.subarray(escpos.length - 4)], [0x1d, 0x56, 0x42, 0x00]);
});
