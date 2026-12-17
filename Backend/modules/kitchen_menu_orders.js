/**
 * Shared helpers for Kitchen/Barista acceptance workflow and Customer QR order editing.
 */

export function validateBaristaName(rawName) {
    const name = String(rawName ?? '').trim();
    if (!name) {
        return { ok: false, error: 'يرجى تحديد اسم الباريستا أولاً' };
    }
    if (name.length > 100) {
        return { ok: false, error: 'اسم الباريستا طويل جداً (الحد الأقصى 100 حرف)' };
    }
    return { ok: true, baristaName: name };
}

export function canCustomerEditOrder(orderRow, providedToken) {
    if (!orderRow) {
        return { allowed: false, statusCode: 404, code: 'ORDER_NOT_FOUND', error: 'الطلب غير موجود' };
    }
    const status = String(orderRow.kitchen_status || 'pending');
    const expectedToken = String(orderRow.edit_token || '');
    const token = String(providedToken || '').trim();
    if (!expectedToken || !token || token !== expectedToken) {
        return {
            allowed: false,
            statusCode: 403,
            code: 'INVALID_EDIT_TOKEN',
            error: 'غير مصرح بتعديل هذا الطلب من هذا الجهاز',
        };
    }
    if (status !== 'pending') {
        return {
            allowed: false,
            statusCode: 409,
            code: 'ORDER_ALREADY_ACCEPTED',
            status,
            baristaName: orderRow.barista_name || null,
            error: status === 'ready'
                ? 'تم تجهيز الطلب بالفعل ولا يمكن تعديله الآن'
                : 'تم استلام الطلب من الباريستا بالفعل ولا يمكن تعديله الآن',
        };
    }
    return { allowed: true, status };
}

export function resolveMenuOrderPaidAmount(rawPaid, orderTotal) {
    if (rawPaid === undefined || rawPaid === null || String(rawPaid).trim() === '') {
        return { ok: true, customerPaidAmount: null, customerChangeAmount: null };
    }
    const paid = Number(rawPaid);
    const total = Number(orderTotal) || 0;
    if (!Number.isFinite(paid) || paid <= 0 || paid > 1000000) {
        return { ok: false, error: 'يرجى إدخال مبلغ دفع صحيح' };
    }
    if (paid < total) {
        return { ok: false, error: `المبلغ المدفوع يجب أن يكون أكبر من أو يساوي إجمالي الطلب (${total.toFixed(2)} ج.م)` };
    }
    const cleanPaid = Number(paid.toFixed(2));
    const changeAmt = Number((cleanPaid - total).toFixed(2));
    return { ok: true, customerPaidAmount: cleanPaid, customerChangeAmount: changeAmt };
}

export function parseStoredOrderMetadata(orderRow) {
    const rawTable = String(orderRow?.table_name || '').trim();
    let baseTable = rawTable;
    let customerName = '';
    const tableMatch = rawTable.match(/^(.*?)\s*\((.+?)\s*-\s*منيو\)$/);
    if (tableMatch) {
        baseTable = tableMatch[1].trim();
        customerName = tableMatch[2].trim();
    }

    const rawItems = typeof orderRow?.items === 'string'
        ? JSON.parse(orderRow.items || '[]')
        : (Array.isArray(orderRow?.items) ? orderRow.items : []);

    const items = [];
    let notes = '';
    let customerPhone = '';

    for (const it of rawItems) {
        const idNum = Number(it?.id);
        if (idNum === 9999) {
            const rawNote = String(it?.note || it?.name || '').replace(/^ملاحظة:\s*/, '').trim();
            const phoneMarkerIdx = rawNote.indexOf('هاتف:');
            if (phoneMarkerIdx !== -1) {
                const beforePhone = rawNote.slice(0, phoneMarkerIdx).replace(/\|\s*$/, '').trim();
                const afterPhone = rawNote.slice(phoneMarkerIdx + 'هاتف:'.length).trim();
                if (beforePhone) notes = beforePhone;
                if (afterPhone) customerPhone = afterPhone;
            } else if (rawNote) {
                notes = rawNote;
            }
            continue;
        }
        items.push({
            id: idNum,
            name: String(it?.name || ''),
            category: String(it?.category || ''),
            price: Number(it?.price) || 0,
            qty: Math.max(1, parseInt(it?.qty, 10) || 1),
            note: String(it?.note || ''),
        });
    }

    const rawPaid = orderRow?.customer_paid_amount ?? orderRow?.paid_amount;
    const paidNum = rawPaid != null && Number(rawPaid) > 0 ? Number(rawPaid) : null;
    const totalNum = Number(orderRow?.total) || 0;
    const changeNum = orderRow?.customer_change_amount != null
        ? Number(orderRow.customer_change_amount)
        : (paidNum != null && totalNum > 0 ? Number(Math.max(0, paidNum - totalNum).toFixed(2)) : null);

    return {
        baseTable,
        customerName,
        customerPhone,
        notes,
        paymentType: String(orderRow?.payment_type || 'كاش عند الاستلام'),
        customerPaidAmount: paidNum,
        customerChangeAmount: changeNum,
        items,
    };
}

export async function restoreProductsStockForItems(client, tenantId, rawItems) {
    const items = typeof rawItems === 'string'
        ? JSON.parse(rawItems || '[]')
        : (Array.isArray(rawItems) ? rawItems : []);
    for (const it of items) {
        const prodCode = parseInt(it?.id, 10);
        const qty = parseInt(it?.qty, 10);
        if (Number.isFinite(prodCode) && prodCode > 0 && prodCode !== 9999 && Number.isFinite(qty) && qty > 0) {
            await client.query(
                `UPDATE products SET stock = stock + $1 WHERE tenant_id = $2 AND product_code = $3`,
                [qty, tenantId, prodCode]
            );
        }
    }
}

export async function buildAndDeductMenuOrderPayload(client, tenantId, {
    items,
    tableName,
    custName,
    custPhone,
    orderNotes,
    parsePositiveInt,
    deductRawMaterialsForOrder,
}) {
    let subtotal = 0;
    const enrichedItems = [];

    for (const item of items) {
        const qty = parsePositiveInt(item.qty, 1) || 1;
        const prodCode = parsePositiveInt(item.id);
        if (!prodCode || prodCode === 9999) {
            const err = new Error('أحد الأصناف المختارة غير صالح');
            err.statusCode = 400;
            throw err;
        }

        const prodRes = await client.query(`
            SELECT product_code, name, category, price::float, cost_price::float, stock
            FROM products
            WHERE tenant_id = $1 AND product_code = $2
        `, [tenantId, prodCode]);

        const prod = prodRes.rows[0];
        const itemName = prod ? prod.name : (item.name || 'صنف غير محدد');
        const itemPrice = prod ? prod.price : (parseFloat(item.price) || 0);
        const itemCost = prod ? (parseFloat(prod.cost_price) || 0) : 0;
        subtotal += itemPrice * qty;

        if (prod) {
            await client.query(`
                UPDATE products
                SET stock = stock - $1
                WHERE tenant_id = $2 AND product_code = $3
            `, [qty, tenantId, prodCode]);
        }

        enrichedItems.push({
            id: prodCode,
            name: itemName,
            category: prod ? prod.category : (item.category || ''),
            price: itemPrice,
            qty,
            costPrice: itemCost,
            cost_price: itemCost,
            note: item.note || '',
        });
    }

    const materialDeductions = await deductRawMaterialsForOrder(client, tenantId, enrichedItems);

    const tenantInfo = await client.query(
        'SELECT name, tax_rate, COALESCE(tax_enabled, TRUE) as tax_enabled FROM tenants WHERE id = $1',
        [tenantId]
    );
    const cafeName = tenantInfo.rows[0]?.name || 'ASCS Cafe';
    const taxEnabled = tenantInfo.rows[0]?.tax_enabled !== false;
    const taxRate = taxEnabled ? (parseFloat(tenantInfo.rows[0]?.tax_rate) || 0.10) : 0;
    const tax = taxEnabled ? parseFloat((subtotal * taxRate).toFixed(2)) : 0;
    const total = parseFloat((subtotal + tax).toFixed(2));

    let finalTableName = tableName;
    if (custName && !tableName.includes(custName)) {
        finalTableName = `${tableName} (${custName} - منيو)`;
    }

    if (orderNotes || custPhone) {
        const noteText = `${orderNotes ? orderNotes : ''}${custPhone ? (orderNotes ? ' | ' : '') + 'هاتف: ' + custPhone : ''}`.trim();
        enrichedItems.push({
            id: 9999,
            name: `ملاحظة: ${noteText}`,
            price: 0,
            qty: 1,
            note: noteText,
        });
    }

    return {
        enrichedItems,
        materialDeductions,
        cafeName,
        taxEnabled,
        taxRate,
        subtotal,
        tax,
        total,
        finalTableName,
    };
}
