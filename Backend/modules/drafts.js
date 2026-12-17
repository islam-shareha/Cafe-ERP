import express from 'express';
import { buildKitchenTicketPayload, enqueueKitchenPrintJobIfEnabled } from './kitchen_print_queue.js';

function r2(n) {
    return Number((Number(n) || 0).toFixed(2));
}

function extractTableKey(rawTable) {
    const m = String(rawTable || '').trim().match(/^(طاولة\s*\d+)/);
    return m ? m[1].replace(/\s+/g, ' ') : null;
}

export function sanitizeDraftPayload(body = {}) {
    const items = Array.isArray(body.items) ? body.items : [];
    if (items.length === 0) {
        throw new Error('السلة فارغة ولا يمكن حفظها كمسودة');
    }
    const cleanItems = items
        .map((it) => ({
            id: parseInt(it.id, 10) || 0,
            name: String(it.name || '').trim(),
            price: Math.max(0, Number(it.price) || 0),
            cost_price: Math.max(0, Number(it.cost_price ?? it.costPrice ?? 0) || 0),
            costPrice: Math.max(0, Number(it.cost_price ?? it.costPrice ?? 0) || 0),
            category: String(it.category || '').trim(),
            image_url: String(it.image_url ?? it.imageUrl ?? ''),
            qty: Math.max(1, parseInt(it.qty, 10) || 1),
            note: String(it.note || '').trim(),
        }))
        .filter((it) => it.name);

    if (cleanItems.length === 0) {
        throw new Error('السلة فارغة ولا يمكن حفظها كمسودة');
    }

    const discountValue = Math.max(0, Number(body.discountValue ?? body.discount_value ?? 0) || 0);
    const discountIsPercent = body.discountIsPercent !== undefined
        ? Boolean(body.discountIsPercent)
        : (body.discount_is_percent !== undefined ? Boolean(body.discount_is_percent) : true);

    return {
        title: String(body.title || '').trim() || null,
        tableName: String(body.table || body.tableName || body.table_name || 'طاولة 1').trim(),
        paymentType: String(body.paymentType || body.payment_type || 'كاش').trim() || 'كاش',
        discountValue: r2(discountValue),
        discountIsPercent,
        items: cleanItems,
        notes: String(body.notes || '').trim() || null,
    };
}

export async function processOrderCheckoutTransaction({
    client,
    tenantId,
    activeShift,
    table,
    paymentType = 'كاش',
    items,
    subtotal: clientSubtotal,
    tax: clientTax,
    total: clientTotal,
    discountAmount: clientDiscountAmount,
    discountValue: rawDiscountValue = 0,
    discountIsPercent = true,
    discountType: rawDiscountType,
    taxRate: rawTaxRate,
    taxEnabled = true,
    priceType = 'RETAIL',
    customerName = null,
    customerPhone = null,
    dueDate = null,
    initialPayment = 0,
    createdBy = null,
    deductRawMaterialsForOrder,
}) {
    const enrichedItems = [];
    let computedSubtotal = 0;

    for (const item of items) {
        const qty = Math.max(1, parseInt(item.qty, 10) || 1);
        const prodCode = parseInt(item.id, 10) || 0;
        const prodRes = await client.query(
            `UPDATE products
             SET stock = stock - $1
             WHERE tenant_id = $2 AND product_code = $3
             RETURNING cost_price::float, price::float, COALESCE(wholesale_price, 0)::float as wholesale_price, COALESCE(wholesale_of_wholesale_price, 0)::float as wholesale_of_wholesale_price, category, main_warehouse_id`,
            [qty, tenantId, prodCode]
        );

        const prod = prodRes.rows[0];
        if (prod && prod.main_warehouse_id) {
            await client.query(
                `UPDATE warehouse_products
                 SET quantity = GREATEST(0, quantity - $1)
                 WHERE tenant_id = $2 AND warehouse_id = $3 AND product_code = $4`,
                [qty, tenantId, prod.main_warehouse_id, prodCode]
            );
        }

        const itemCost = item.cost_price !== undefined && item.cost_price !== null && !Number.isNaN(parseFloat(item.cost_price))
            ? parseFloat(item.cost_price)
            : (item.costPrice !== undefined && item.costPrice !== null && !Number.isNaN(parseFloat(item.costPrice))
                ? parseFloat(item.costPrice)
                : (prod ? (parseFloat(prod.cost_price) || 0) : 0));
        let itemPrice = parseFloat(item.price) || (prod ? prod.price : 0);
        const itemDiscount = Math.max(0, Number(item.itemDiscount ?? item.item_discount ?? 0) || 0);
        const netUnitPrice = Math.max(0, r2(itemPrice - itemDiscount));
        computedSubtotal += netUnitPrice * qty;

        enrichedItems.push({
            ...item,
            id: prodCode || item.id,
            qty,
            category: prod ? prod.category : (item.category || ''),
            cost_price: itemCost,
            costPrice: itemCost,
            price: netUnitPrice,
            original_price: itemPrice,
            item_discount: itemDiscount,
            price_type: item.priceType || item.price_type || priceType || 'RETAIL',
            use_custom_price: Boolean(item.useCustomPrice ?? item.use_custom_price ?? false),
        });
    }

    const materialDeductions = await deductRawMaterialsForOrder(client, tenantId, enrichedItems);

    const updatedShift = await client.query(
        `UPDATE shifts SET order_counter = order_counter + 1 WHERE id = $1 RETURNING order_counter`,
        [activeShift.id]
    );

    const tenantInfo = await client.query(
        'SELECT name, COALESCE(tax_rate, 0.10)::float as tax_rate, COALESCE(tax_enabled, TRUE) as tax_enabled, COALESCE(kitchen_screen_enabled, TRUE) as kitchen_screen_enabled FROM tenants WHERE id = $1',
        [tenantId]
    );
    const tenantRow = tenantInfo.rows[0] || {};
    const cafeName = tenantRow.name || 'ASCS Cafe';
    const initialKitchenStatus = tenantRow.kitchen_screen_enabled === false ? 'ready' : 'pending';

    const subtotal = clientSubtotal !== undefined && !Number.isNaN(parseFloat(clientSubtotal))
        ? r2(parseFloat(clientSubtotal))
        : r2(computedSubtotal);

    const discountType = rawDiscountType === 'fixed' || discountIsPercent === false ? 'fixed' : 'percent';
    const discountValue = Math.max(0, Number(rawDiscountValue) || 0);
    let discountAmount = 0;
    if (clientDiscountAmount !== undefined && !Number.isNaN(parseFloat(clientDiscountAmount))) {
        discountAmount = r2(Math.min(subtotal, Math.max(0, parseFloat(clientDiscountAmount))));
    } else if (discountValue > 0 && subtotal > 0) {
        discountAmount = discountType === 'percent'
            ? r2(subtotal * (Math.min(100, discountValue) / 100))
            : r2(Math.min(subtotal, discountValue));
    }

    const effectiveTaxEnabled = taxEnabled !== undefined ? Boolean(taxEnabled) : Boolean(tenantRow.tax_enabled ?? true);
    const effectiveTaxRate = rawTaxRate !== undefined && !Number.isNaN(parseFloat(rawTaxRate))
        ? Math.max(0, Math.min(1, parseFloat(rawTaxRate)))
        : (effectiveTaxEnabled ? (Number(tenantRow.tax_rate) || 0.10) : 0);

    const afterDiscount = Math.max(0, r2(subtotal - discountAmount));
    const tax = clientTax !== undefined && !Number.isNaN(parseFloat(clientTax))
        ? r2(Math.max(0, parseFloat(clientTax)))
        : (effectiveTaxEnabled ? r2(afterDiscount * effectiveTaxRate) : 0);
    const total = clientTotal !== undefined && !Number.isNaN(parseFloat(clientTotal))
        ? r2(Math.max(0, parseFloat(clientTotal)))
        : r2(afterDiscount + tax);

    const shiftOrderNumber = updatedShift.rows[0].order_counter;
    const orderId = Date.now().toString().slice(-4);
    const now = new Date();
    const timeStr = now.toLocaleTimeString('ar-EG');

    const normalizedPay = String(paymentType || 'كاش').trim();
    const isCredit = normalizedPay === 'آجل' || normalizedPay.toUpperCase() === 'CREDIT';
    const initPaid = isCredit ? r2(Math.max(0, Math.min(total, Number(initialPayment) || 0))) : total;
    const isPaid = isCredit ? (initPaid >= total - 0.01) : true;
    const cleanCustName = customerName ? String(customerName).trim() : null;
    const cleanCustPhone = customerPhone ? String(customerPhone).trim() : null;
    const cleanDueDate = isCredit && dueDate ? dueDate : null;

    const orderResult = await client.query(
        `INSERT INTO orders (
            tenant_id, order_id, table_name, items, subtotal,
            discount_amount, discount_value, discount_type, tax_rate,
            tax, total, date_full, time_str, cafe_name, payment_type, shift_id,
            shift_type, employee_name, shift_order_number, material_deductions,
            kitchen_status, customer_name, customer_phone, is_paid, due_date, paid_amount, price_type
        )
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20, $21, $22, $23, $24, $25, $26, $27)
        RETURNING
            id as "dbId", order_id as "orderId", table_name as table, items, subtotal::float,
            discount_amount::float as "discountAmount", discount_value::float as "discountValue",
            discount_type as "discountType", tax_rate::float as "taxRate",
            tax::float, total::float, COALESCE(returned_amount, 0)::float as "returnedAmount",
            date_full as "dateFull", time_str as time,
            payment_type as "paymentType", shift_type as "shiftType",
            employee_name as "employeeName", shift_order_number as "shiftOrderNumber",
            customer_name as "customerName", customer_phone as "customerPhone",
            is_paid as "isPaid", TO_CHAR(due_date, 'YYYY-MM-DD') as "dueDate",
            COALESCE(paid_amount, total)::float as "paidAmount",
            COALESCE(price_type, 'RETAIL') as "priceType",
            COALESCE(kitchen_status, 'pending') as "kitchenStatus",
            barista_name as "baristaName"`,
        [
            tenantId,
            orderId,
            table,
            JSON.stringify(enrichedItems),
            subtotal,
            discountAmount,
            discountValue,
            discountType,
            effectiveTaxRate,
            tax,
            total,
            now,
            timeStr,
            cafeName,
            normalizedPay,
            activeShift.id,
            activeShift.shift_type,
            activeShift.employee_name,
            shiftOrderNumber,
            JSON.stringify(materialDeductions),
            initialKitchenStatus,
            cleanCustName,
            cleanCustPhone,
            isPaid,
            cleanDueDate,
            initPaid,
            priceType || 'RETAIL',
        ]
    );

    if (isCredit && initPaid > 0) {
        await client.query(
            `INSERT INTO order_payments (tenant_id, order_id, amount_paid, payment_method_notes, created_by)
             VALUES ($1, $2, $3, $4, $5)`,
            [tenantId, orderId, initPaid, 'دفعة مقدمة عند إنشاء الفاتورة', createdBy || activeShift.employee_name || null]
        );
    }

    const tableKey = extractTableKey(table);
    if (tableKey) {
        await client.query(
            `INSERT INTO busy_tables (tenant_id, table_name)
             VALUES ($1, $2)
             ON CONFLICT (tenant_id, table_name) DO UPDATE SET marked_at = NOW()`,
            [tenantId, tableKey]
        );
    }

    const createdOrder = orderResult.rows[0];
    const orderDbId = createdOrder?.dbId ?? null;
    if (createdOrder) delete createdOrder.dbId;

    await enqueueKitchenPrintJobIfEnabled(client, {
        tenantId,
        orderId: orderDbId,
        ticketPayload: buildKitchenTicketPayload({
            orderId,
            shiftOrderNumber,
            table,
            time: timeStr,
            customerName: cleanCustName || '',
            baristaName: '',
            paymentType: normalizedPay,
            items: enrichedItems,
            cafeName,
        }),
    });

    return { order: createdOrder, materialDeductions };
}

export function createDraftsRouter({
    pool,
    isAuthenticated,
    parsePositiveInt,
    deductRawMaterialsForOrder,
    broadcastTenantEvent,
}) {
    const router = express.Router();

    router.get('/api/drafts', isAuthenticated, async (req, res) => {
        try {
            const q = await pool.query(
                `SELECT id, tenant_id as "tenantId", user_id as "userId", username, title,
                        table_name as table, payment_type as "paymentType",
                        discount_value::float as "discountValue",
                        discount_is_percent as "discountIsPercent",
                        items, notes, created_at as "createdAt", updated_at as "updatedAt"
                 FROM drafts
                 WHERE tenant_id = $1
                 ORDER BY updated_at DESC, id DESC
                 LIMIT 100`,
                [req.tenantId]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب الفواتير المعلّقة' });
        }
    });

    router.post('/api/drafts', isAuthenticated, async (req, res) => {
        try {
            const d = sanitizeDraftPayload(req.body);
            const title = d.title || `${d.tableName} (${d.items.length} صنف)`;
            const ins = await pool.query(
                `INSERT INTO drafts (
                    tenant_id, user_id, username, title, table_name, payment_type,
                    discount_value, discount_is_percent, items, notes
                 ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
                 RETURNING id, tenant_id as "tenantId", user_id as "userId", username, title,
                           table_name as table, payment_type as "paymentType",
                           discount_value::float as "discountValue",
                           discount_is_percent as "discountIsPercent",
                           items, notes, created_at as "createdAt", updated_at as "updatedAt"`,
                [
                    req.tenantId,
                    req.session?.userId || null,
                    req.session?.user || null,
                    title,
                    d.tableName,
                    d.paymentType,
                    d.discountValue,
                    d.discountIsPercent,
                    JSON.stringify(d.items),
                    d.notes,
                ]
            );
            const tableKey = extractTableKey(d.tableName);
            if (tableKey) {
                await pool.query(
                    `INSERT INTO busy_tables (tenant_id, table_name)
                     VALUES ($1, $2)
                     ON CONFLICT (tenant_id, table_name) DO UPDATE SET marked_at = NOW()`,
                    [req.tenantId, tableKey]
                );
            }
            res.json({ success: true, draft: ins.rows[0] });
        } catch (err) {
            const isValidation = /فارغة/.test(err.message);
            res.status(isValidation ? 400 : 500).json({ error: err.message || 'خطأ في حفظ الفاتورة المعلّقة' });
        }
    });

    router.put('/api/drafts/:id', isAuthenticated, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف المسودة غير صحيح' });
            const d = sanitizeDraftPayload(req.body);
            const title = d.title || `${d.tableName} (${d.items.length} صنف)`;

            const upd = await pool.query(
                `UPDATE drafts
                 SET title = $1, table_name = $2, payment_type = $3,
                     discount_value = $4, discount_is_percent = $5,
                     items = $6, notes = $7, updated_at = NOW()
                 WHERE tenant_id = $8 AND id = $9
                 RETURNING id, tenant_id as "tenantId", user_id as "userId", username, title,
                           table_name as table, payment_type as "paymentType",
                           discount_value::float as "discountValue",
                           discount_is_percent as "discountIsPercent",
                           items, notes, created_at as "createdAt", updated_at as "updatedAt"`,
                [
                    title,
                    d.tableName,
                    d.paymentType,
                    d.discountValue,
                    d.discountIsPercent,
                    JSON.stringify(d.items),
                    d.notes,
                    req.tenantId,
                    id,
                ]
            );
            if (upd.rowCount === 0) return res.status(404).json({ error: 'المسودة غير موجودة' });
            res.json({ success: true, draft: upd.rows[0] });
        } catch (err) {
            const isValidation = /فارغة/.test(err.message);
            res.status(isValidation ? 400 : 500).json({ error: err.message || 'خطأ في تحديث المسودة' });
        }
    });

    router.delete('/api/drafts/:id', isAuthenticated, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف المسودة غير صحيح' });
            const del = await pool.query('DELETE FROM drafts WHERE tenant_id = $1 AND id = $2 RETURNING id, table_name', [req.tenantId, id]);
            if (del.rowCount === 0) return res.status(404).json({ error: 'المسودة غير موجودة' });
            const tableKey = extractTableKey(del.rows[0].table_name);
            if (tableKey) {
                await pool.query('DELETE FROM busy_tables WHERE tenant_id = $1 AND table_name = $2', [req.tenantId, tableKey]);
            }
            res.json({ success: true, message: 'تم حذف الفاتورة المعلّقة' });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في حذف المسودة' });
        }
    });

    router.post('/api/drafts/:id/checkout', isAuthenticated, async (req, res) => {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'معرف المسودة غير صحيح' });

        const client = await pool.connect();
        try {
            const shiftQ = await client.query(
                `SELECT * FROM shifts WHERE tenant_id = $1 AND is_active = TRUE ORDER BY start_time DESC LIMIT 1`,
                [req.tenantId]
            );
            if (shiftQ.rows.length === 0) {
                return res.status(400).json({ error: 'يجب بدء الشيفت أولاً قبل تحويل الفاتورة المعلّقة إلى بيع' });
            }

            await client.query('BEGIN');
            const draftQ = await client.query(`SELECT * FROM drafts WHERE tenant_id = $1 AND id = $2 FOR UPDATE`, [req.tenantId, id]);
            if (draftQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'المسودة غير موجودة' });
            }

            const draft = draftQ.rows[0];
            const items = Array.isArray(draft.items) ? draft.items : [];
            if (items.length === 0) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: 'المسودة فارغة' });
            }

            const { order } = await processOrderCheckoutTransaction({
                client,
                tenantId: req.tenantId,
                activeShift: shiftQ.rows[0],
                table: req.body?.table || draft.table_name,
                paymentType: req.body?.paymentType || draft.payment_type || 'كاش',
                items,
                discountValue: req.body?.discountValue !== undefined ? req.body.discountValue : Number(draft.discount_value || 0),
                discountIsPercent: req.body?.discountIsPercent !== undefined ? req.body.discountIsPercent : Boolean(draft.discount_is_percent),
                taxRate: req.body?.taxRate,
                taxEnabled: req.body?.taxEnabled,
                deductRawMaterialsForOrder,
            });

            await client.query('DELETE FROM drafts WHERE id = $1', [id]);
            await client.query('COMMIT');
            broadcastTenantEvent(req.tenantId, 'new_pos_order', { orderId: order.orderId, table: order.table, total: order.total });
            res.json({ success: true, order });
        } catch (err) {
            await client.query('ROLLBACK');
            console.error('Draft checkout error:', err);
            res.status(500).json({ error: 'خطأ في إتمام الفاتورة المعلّقة' });
        } finally {
            client.release();
        }
    });

    return router;
}
