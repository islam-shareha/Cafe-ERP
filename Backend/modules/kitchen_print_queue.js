import crypto from 'crypto';

export const VALID_PRINT_MODES = new Set(['browser', 'direct_bridge']);
export const VALID_PRINTER_TYPES = new Set(['network', 'windows']);

export function generatePrintKey() {
    return crypto.randomBytes(20).toString('hex');
}

export function isBridgeConnected(lastSeen, nowMs = Date.now()) {
    if (!lastSeen) return false;
    const ts = new Date(lastSeen).getTime();
    if (!Number.isFinite(ts)) return false;
    return (nowMs - ts) <= 25000;
}

export function normalizeKitchenSettingsInput(body = {}) {
    const rawScreen = body.kitchenScreenEnabled ?? body.kitchen_screen_enabled;
    const rawPrinter = body.kitchenPrinterEnabled ?? body.kitchen_printer_enabled;
    const rawMode = body.kitchenPrintMode ?? body.kitchen_print_mode;
    const rawType = body.kitchenPrinterType ?? body.kitchen_printer_type;
    const rawTarget = body.kitchenPrinterTarget ?? body.kitchen_printer_target;

    const screenEnabled = typeof rawScreen === 'boolean' ? rawScreen : null;
    const printerEnabled = typeof rawPrinter === 'boolean' ? rawPrinter : null;

    let printMode = null;
    if (rawMode !== undefined && rawMode !== null) {
        const cleanMode = String(rawMode).trim();
        if (!VALID_PRINT_MODES.has(cleanMode)) {
            return { ok: false, error: 'وضع الطباعة غير صالح (browser أو direct_bridge)' };
        }
        printMode = cleanMode;
    }

    let printerType = null;
    if (rawType !== undefined && rawType !== null) {
        const cleanType = String(rawType).trim();
        if (!VALID_PRINTER_TYPES.has(cleanType)) {
            return { ok: false, error: 'نوع الطابعة غير صالح (network أو windows)' };
        }
        printerType = cleanType;
    }

    let printerTarget = null;
    if (rawTarget !== undefined && rawTarget !== null) {
        printerTarget = String(rawTarget).trim().slice(0, 255);
    }

    return {
        ok: true,
        screenEnabled,
        printerEnabled,
        printMode,
        printerType,
        printerTarget,
    };
}

export function buildKitchenTicketPayload({
    orderId,
    shiftOrderNumber = null,
    table = '',
    time = '',
    customerName = '',
    baristaName = '',
    paymentType = '',
    items = [],
    cafeName = 'ASCS Cafe',
}) {
    const parsedItems = typeof items === 'string'
        ? (() => { try { return JSON.parse(items); } catch { return []; } })()
        : (Array.isArray(items) ? items : []);

    const ticketItems = [];
    const extraNotes = [];

    for (const raw of parsedItems) {
        if (!raw || typeof raw !== 'object') continue;
        const idNum = Number(raw.id);
        if (idNum === 9999) {
            const rawNote = String(raw.note || raw.name || '').replace(/^ملاحظة:\s*/, '').trim();
            if (rawNote) extraNotes.push(rawNote);
            continue;
        }
        const name = String(raw.name || '').trim();
        const qty = Math.max(1, Number(raw.qty) || 1);
        const note = String(raw.note || '').trim();
        if (!name) continue;
        ticketItems.push({ name, qty, note });
    }

    const displayNumber = shiftOrderNumber ?? orderId ?? '';
    return {
        orderNumber: String(displayNumber),
        table: String(table || '').trim(),
        time: String(time || '').trim(),
        cafeName: String(cafeName || 'ASCS Cafe').trim(),
        customerName: String(customerName || '').trim(),
        baristaName: String(baristaName || '').trim(),
        paymentType: String(paymentType || '').trim(),
        items: ticketItems,
        orderNote: extraNotes.join(' | '),
    };
}

export async function enqueueKitchenPrintJobIfEnabled(dbClient, {
    tenantId,
    orderId = null,
    ticketPayload,
    force = false,
}) {
    if (!tenantId || !ticketPayload) return null;

    const tenantRes = await dbClient.query(
        `SELECT COALESCE(kitchen_printer_enabled, FALSE) AS "printerEnabled",
                COALESCE(kitchen_print_mode, 'browser') AS "printMode",
                name AS "cafeName"
         FROM tenants WHERE id = $1`,
        [tenantId]
    );
    const tenant = tenantRes.rows[0];
    if (!tenant) return null;

    const directActive = tenant.printerEnabled === true && tenant.printMode === 'direct_bridge';
    if (!force && !directActive) {
        return null;
    }

    const finalPayload = {
        ...ticketPayload,
        cafeName: ticketPayload.cafeName && ticketPayload.cafeName !== 'ASCS Cafe'
            ? ticketPayload.cafeName
            : (tenant.cafeName || ticketPayload.cafeName || 'ASCS Cafe'),
    };

    const ins = await dbClient.query(
        `INSERT INTO kitchen_print_jobs (tenant_id, order_id, payload, status)
         VALUES ($1, $2, $3::jsonb, 'pending')
         RETURNING id, tenant_id, order_id, status, created_at`,
        [tenantId, orderId, JSON.stringify(finalPayload)]
    );
    return ins.rows[0] || null;
}

export function buildTestKitchenPayload(cafeName = 'ASCS Cafe') {
    const now = new Date();
    const timeStr = `${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
    return buildKitchenTicketPayload({
        orderId: 'TEST',
        table: 'اختبار المطبخ',
        time: timeStr,
        baristaName: 'وكيل الطباعة المباشرة',
        paymentType: 'اختبار اتصال',
        cafeName,
        items: [
            { name: 'اسبريسو دبل (اختبار)', qty: 1, note: 'بدون سكر - تذكرة تجريبية' },
            { name: 'آيس سبانيش لاتيه', qty: 2, note: 'ثلج قليل' },
        ],
    });
}
