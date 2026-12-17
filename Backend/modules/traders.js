import express from 'express';
import ExcelJS from 'exceljs';

function r2(n) {
    return Number((Number(n) || 0).toFixed(2));
}

export function computeTraderTransactionAmounts({ items = [], discount = 0, amountPaid = 0 }) {
    if (!Array.isArray(items) || items.length === 0) {
        throw new Error('يجب أن تحتوي المعاملة على صنف واحد على الأقل');
    }
    let subtotal = 0;
    const lines = [];
    for (const item of items) {
        const productCode = parseInt(item.productCode ?? item.productId ?? item.id, 10);
        const qty = parseInt(item.quantity ?? item.qty, 10);
        const rawPrice = Number(item.useCustomPrice && item.customPrice !== undefined ? item.customPrice : (item.pricePerUnit ?? item.price ?? 0));
        const itemDiscount = Math.max(0, Number(item.itemDiscount ?? 0) || 0);
        if (!Number.isInteger(productCode) || productCode <= 0) throw new Error('معرف المنتج غير صحيح');
        if (!Number.isInteger(qty) || qty <= 0) throw new Error('الكمية يجب أن تكون أكبر من الصفر');
        if (!Number.isFinite(rawPrice) || rawPrice < 0) throw new Error('سعر المنتج غير صحيح');
        const netUnit = Math.max(0, r2(rawPrice - itemDiscount));
        const lineTotal = r2(netUnit * qty);
        subtotal += lineTotal;
        lines.push({
            productCode,
            quantity: qty,
            priceType: item.priceType || 'WHOLESALE',
            rawPrice: r2(rawPrice),
            customPrice: item.useCustomPrice ? r2(rawPrice) : null,
            itemDiscount: r2(itemDiscount),
            netUnit,
            lineTotal,
        });
    }
    subtotal = r2(subtotal);
    const disc = r2(Math.max(0, Number(discount) || 0));
    if (disc > subtotal + 0.01) {
        throw new Error('قيمة الخصم أكبر من إجمالي الفاتورة');
    }
    const amountDue = r2(Math.max(0, subtotal - disc));
    const paid = r2(Math.max(0, Number(amountPaid) || 0));
    if (paid > amountDue + 0.01) {
        throw new Error('المبلغ المدفوع مقدماً أكبر من إجمالي الفاتورة');
    }
    const remainingAmount = r2(Math.max(0, amountDue - paid));
    const isPaid = remainingAmount <= 0.01;

    // توزيع الخصم على الأصناف بنسبة مساهمة كل صنف
    let distributedSoFar = 0;
    const distributedLines = lines.map((line, idx) => {
        const isLast = idx === lines.length - 1;
        const share = subtotal > 0
            ? (isLast ? r2(disc - distributedSoFar) : r2(disc * (line.lineTotal / subtotal)))
            : 0;
        if (!isLast) distributedSoFar = r2(distributedSoFar + share);
        const totalItemDisc = r2(line.itemDiscount * line.quantity + share);
        const finalPricePerUnit = line.quantity > 0
            ? r2(Math.max(0, (line.rawPrice * line.quantity - totalItemDisc) / line.quantity))
            : line.netUnit;
        return { ...line, totalItemDiscount: totalItemDisc, finalPricePerUnit };
    });

    return { items: distributedLines, subtotal, discount: disc, amountDue, amountPaid: paid, remainingAmount, isPaid };
}

export function createTradersRouter({
    pool,
    isAuthenticated,
    requireTraderPerm,
    parsePositiveInt,
    parsePagination,
    sendPaginatedArray,
}) {
    const router = express.Router();

    router.get('/api/traders', isAuthenticated, requireTraderPerm, async (req, res) => {
        try {
            const pagination = parsePagination(req.query, 50, 200);
            const countQ = await pool.query(`SELECT COUNT(*)::int as total FROM traders WHERE tenant_id = $1`, [req.tenantId]);
            const total = countQ.rows[0]?.total || 0;
            const q = await pool.query(
                `SELECT t.id, t.name, t.phone, t.address, t.notes, t.last_transaction_date as "lastTransactionDate",
                        COUNT(tt.id)::int as "transactionsCount",
                        COALESCE(SUM(tt.amount_due), 0)::float as "totalDue",
                        COALESCE(SUM(tt.amount_paid), 0)::float as "totalPaid",
                        COALESCE(SUM(tt.remaining_amount), 0)::float as "totalRemaining"
                 FROM traders t
                 LEFT JOIN trader_transactions tt ON tt.trader_id = t.id AND tt.tenant_id = t.tenant_id
                 WHERE t.tenant_id = $1
                 GROUP BY t.id
                 ORDER BY t.name ASC
                 LIMIT $2 OFFSET $3`,
                [req.tenantId, pagination.limit, pagination.offset]
            );
            return sendPaginatedArray(res, req, q.rows, total, pagination);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب قائمة التجار' });
        }
    });

    router.get('/api/traders/transactions/all', isAuthenticated, requireTraderPerm, async (req, res) => {
        try {
            const q = await pool.query(
                `SELECT tt.id, tt.trader_id as "traderId", t.name as "traderName",
                        tt.transaction_date as "transactionDate", TO_CHAR(tt.due_date, 'YYYY-MM-DD') as "dueDate",
                        tt.amount_due::float as "amountDue", tt.amount_paid::float as "amountPaid",
                        tt.remaining_amount::float as "remainingAmount", tt.discount::float,
                        tt.is_paid as "isPaid", tt.salesperson_name as "salespersonName", tt.notes,
                        COALESCE((
                            SELECT json_agg(json_build_object(
                                'id', tti.id, 'productCode', tti.product_code, 'productName', tti.product_name,
                                'quantity', tti.quantity, 'quantityReturned', tti.quantity_returned,
                                'pricePerUnit', tti.price_per_unit::float, 'priceType', tti.price_type,
                                'itemDiscount', tti.item_discount::float
                            ) ORDER BY tti.id ASC)
                            FROM trader_transaction_items tti WHERE tti.trader_transaction_id = tt.id
                        ), '[]'::json) as items
                 FROM trader_transactions tt
                 JOIN traders t ON t.id = tt.trader_id
                 WHERE tt.tenant_id = $1
                 ORDER BY tt.transaction_date DESC, tt.id DESC
                 LIMIT 200`,
                [req.tenantId]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب معاملات التجار' });
        }
    });

    router.get('/api/traders/transactions/export/excel', isAuthenticated, requireTraderPerm, async (req, res) => {
        try {
            const q = await pool.query(
                `SELECT tt.id, t.name as "traderName", tt.transaction_date as "transactionDate",
                        tt.amount_due::float as "amountDue", tt.amount_paid::float as "amountPaid",
                        tt.remaining_amount::float as "remainingAmount", tt.is_paid as "isPaid"
                 FROM trader_transactions tt
                 JOIN traders t ON t.id = tt.trader_id
                 WHERE tt.tenant_id = $1
                 ORDER BY tt.transaction_date DESC`,
                [req.tenantId]
            );
            const workbook = new ExcelJS.Workbook();
            const sheet = workbook.addWorksheet('معاملات التجار');
            sheet.views = [{ rightToLeft: true }];
            sheet.addRow(['رقم المعاملة', 'التاجر', 'التاريخ', 'الإجمالي', 'المدفوع', 'المتبقي', 'الحالة']).font = { bold: true };
            for (const row of q.rows) {
                sheet.addRow([
                    row.id,
                    row.traderName,
                    row.transactionDate ? new Date(row.transactionDate).toLocaleDateString('ar-EG') : '',
                    row.amountDue,
                    row.amountPaid,
                    row.remainingAmount,
                    row.isPaid ? 'مسدد' : 'آجل',
                ]);
            }
            const buf = await workbook.xlsx.writeBuffer();
            res.setHeader('Content-Type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
            res.setHeader('Content-Disposition', 'attachment; filename="traders-transactions.xlsx"');
            res.send(Buffer.from(buf));
        } catch (err) {
            res.status(500).json({ error: 'خطأ في تصدير معاملات التجار' });
        }
    });

    router.get('/api/traders/:id', isAuthenticated, requireTraderPerm, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف التاجر غير صحيح' });
            const trQ = await pool.query(`SELECT id, name, phone, address, notes, last_transaction_date as "lastTransactionDate" FROM traders WHERE tenant_id = $1 AND id = $2`, [req.tenantId, id]);
            if (trQ.rows.length === 0) return res.status(404).json({ error: 'التاجر غير موجود' });

            const txQ = await pool.query(
                `SELECT tt.id, tt.trader_id as "traderId", tt.transaction_date as "transactionDate",
                        TO_CHAR(tt.due_date, 'YYYY-MM-DD') as "dueDate",
                        tt.amount_due::float as "amountDue", tt.amount_paid::float as "amountPaid",
                        tt.remaining_amount::float as "remainingAmount", tt.discount::float,
                        tt.is_paid as "isPaid", tt.salesperson_name as "salespersonName", tt.notes,
                        COALESCE((
                            SELECT json_agg(json_build_object(
                                'id', tti.id, 'productCode', tti.product_code, 'productName', tti.product_name,
                                'quantity', tti.quantity, 'quantityReturned', tti.quantity_returned,
                                'pricePerUnit', tti.price_per_unit::float, 'priceType', tti.price_type,
                                'itemDiscount', tti.item_discount::float
                            ) ORDER BY tti.id ASC)
                            FROM trader_transaction_items tti WHERE tti.trader_transaction_id = tt.id
                        ), '[]'::json) as items,
                        COALESCE((
                            SELECT json_agg(json_build_object(
                                'id', tp.id, 'amountPaid', tp.amount_paid::float,
                                'paymentDate', tp.payment_date, 'notes', tp.notes
                            ) ORDER BY tp.payment_date ASC)
                            FROM trader_payments tp WHERE tp.trader_transaction_id = tt.id
                        ), '[]'::json) as payments
                 FROM trader_transactions tt
                 WHERE tt.tenant_id = $1 AND tt.trader_id = $2
                 ORDER BY tt.transaction_date DESC, tt.id DESC`,
                [req.tenantId, id]
            );
            const retQ = await pool.query(
                `SELECT id, trader_id as "traderId", original_trader_transaction_id as "originalTransactionId",
                        product_code as "productCode", product_name as "productName",
                        quantity_returned as "quantityReturned", price_per_unit_at_return::float as "pricePerUnitAtReturn",
                        total_return_value::float as "totalReturnValue", profit_impact::float as "profitImpact",
                        reason, return_date as "returnDate"
                 FROM trader_returns
                 WHERE tenant_id = $1 AND trader_id = $2
                 ORDER BY return_date DESC, id DESC`,
                [req.tenantId, id]
            );

            res.json({ ...trQ.rows[0], transactions: txQ.rows, returns: retQ.rows });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب تفاصيل التاجر' });
        }
    });

    router.post('/api/traders', isAuthenticated, requireTraderPerm, async (req, res) => {
        try {
            const name = String(req.body?.name || '').trim();
            if (!name) return res.status(400).json({ error: 'اسم التاجر مطلوب' });
            const dup = await pool.query(`SELECT id FROM traders WHERE tenant_id = $1 AND LOWER(name) = LOWER($2)`, [req.tenantId, name]);
            if (dup.rows.length > 0) return res.status(409).json({ error: 'اسم التاجر موجود بالفعل' });
            const ins = await pool.query(
                `INSERT INTO traders (tenant_id, name, phone, address, notes)
                 VALUES ($1, $2, $3, $4, $5)
                 RETURNING id, name, phone, address, notes`,
                [req.tenantId, name, String(req.body?.phone || '').trim() || null, String(req.body?.address || '').trim() || null, String(req.body?.notes || '').trim() || null]
            );
            res.json({ success: true, trader: ins.rows[0] });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في إضافة التاجر' });
        }
    });

    router.put('/api/traders/:id', isAuthenticated, requireTraderPerm, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف التاجر غير صحيح' });
            const { name, phone, address, notes } = req.body || {};
            const upd = await pool.query(
                `UPDATE traders SET name = COALESCE($1, name), phone = COALESCE($2, phone), address = COALESCE($3, address), notes = COALESCE($4, notes), updated_at = NOW()
                 WHERE tenant_id = $5 AND id = $6
                 RETURNING id, name, phone, address, notes`,
                [name?.trim() || null, phone !== undefined ? String(phone).trim() : null, address !== undefined ? String(address).trim() : null, notes !== undefined ? String(notes).trim() : null, req.tenantId, id]
            );
            if (upd.rowCount === 0) return res.status(404).json({ error: 'التاجر غير موجود' });
            res.json({ success: true, trader: upd.rows[0] });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في تعديل التاجر' });
        }
    });

    router.delete('/api/traders/:id', isAuthenticated, requireTraderPerm, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف التاجر غير صحيح' });
            const cQ = await pool.query(`SELECT COUNT(*)::int as c FROM trader_transactions WHERE tenant_id = $1 AND trader_id = $2`, [req.tenantId, id]);
            if ((cQ.rows[0]?.c || 0) > 0) return res.status(409).json({ error: 'لا يمكن حذف التاجر لوجود معاملات مرتبطة به' });
            const del = await pool.query(`DELETE FROM traders WHERE tenant_id = $1 AND id = $2 RETURNING id`, [req.tenantId, id]);
            if (del.rowCount === 0) return res.status(404).json({ error: 'التاجر غير موجود' });
            res.json({ success: true, message: 'تم حذف التاجر بنجاح' });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في حذف التاجر' });
        }
    });

    router.post('/api/traders/:id/transactions', isAuthenticated, requireTraderPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const traderId = parsePositiveInt(req.params.id);
            if (!traderId) return res.status(400).json({ error: 'معرف التاجر غير صحيح' });
            const parsed = computeTraderTransactionAmounts({
                items: req.body?.products ?? req.body?.items,
                discount: req.body?.discount ?? 0,
                amountPaid: req.body?.amountPaid ?? req.body?.amount_paid ?? 0,
            });
            const dueDate = req.body?.dueDate || null;
            const notes = String(req.body?.notes || '').trim() || null;

            await client.query('BEGIN');
            const trQ = await client.query(`SELECT id, name FROM traders WHERE tenant_id = $1 AND id = $2 FOR UPDATE`, [req.tenantId, traderId]);
            if (trQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'التاجر غير موجود' });
            }

            const txIns = await client.query(
                `INSERT INTO trader_transactions (
                    tenant_id, trader_id, due_date, amount_due, amount_paid, remaining_amount, discount, is_paid, salesperson_name, notes
                 ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
                 RETURNING id, trader_id as "traderId", transaction_date as "transactionDate",
                           TO_CHAR(due_date, 'YYYY-MM-DD') as "dueDate",
                           amount_due::float as "amountDue", amount_paid::float as "amountPaid",
                           remaining_amount::float as "remainingAmount", discount::float, is_paid as "isPaid"`,
                [req.tenantId, traderId, dueDate, parsed.amountDue, parsed.amountPaid, parsed.remainingAmount, parsed.discount, parsed.isPaid, req.session?.user || null, notes]
            );
            const tx = txIns.rows[0];

            if (parsed.amountPaid > 0) {
                await client.query(
                    `INSERT INTO trader_payments (tenant_id, trader_transaction_id, amount_paid, notes, created_by)
                     VALUES ($1, $2, $3, 'دفعة مقدمة عند الفاتورة', $4)`,
                    [req.tenantId, tx.id, parsed.amountPaid, req.session?.user || null]
                );
            }

            for (const line of parsed.items) {
                const pQ = await client.query(
                    `SELECT product_code, name, stock, main_warehouse_id FROM products WHERE tenant_id = $1 AND product_code = $2 FOR UPDATE`,
                    [req.tenantId, line.productCode]
                );
                if (pQ.rows.length === 0) throw new Error(`المنتج رقم ${line.productCode} غير موجود`);
                const prod = pQ.rows[0];
                if (Number(prod.stock) < line.quantity) {
                    throw new Error(`الكمية المطلوبة للمنتج "${prod.name}" غير متوفرة في المخزون الكلي`);
                }
                if (prod.main_warehouse_id) {
                    const wpQ = await client.query(
                        `SELECT quantity FROM warehouse_products WHERE tenant_id = $1 AND warehouse_id = $2 AND product_code = $3 FOR UPDATE`,
                        [req.tenantId, prod.main_warehouse_id, prod.product_code]
                    );
                    if (wpQ.rows.length > 0 && Number(wpQ.rows[0].quantity) < line.quantity) {
                        throw new Error(`لا توجد كمية كافية من "${prod.name}" في المخزن الأساسي`);
                    }
                    await client.query(
                        `UPDATE warehouse_products SET quantity = GREATEST(0, quantity - $1)
                         WHERE tenant_id = $2 AND warehouse_id = $3 AND product_code = $4`,
                        [line.quantity, req.tenantId, prod.main_warehouse_id, prod.product_code]
                    );
                }
                await client.query(
                    `UPDATE products SET stock = stock - $1 WHERE tenant_id = $2 AND product_code = $3`,
                    [line.quantity, req.tenantId, prod.product_code]
                );
                await client.query(
                    `INSERT INTO trader_transaction_items (
                        trader_transaction_id, product_code, product_name, quantity, price_per_unit, custom_price, price_type, item_discount
                     ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
                    [tx.id, prod.product_code, prod.name, line.quantity, line.finalPricePerUnit, line.customPrice, line.priceType, line.totalItemDiscount]
                );
            }

            await client.query(`UPDATE traders SET last_transaction_date = NOW(), updated_at = NOW() WHERE id = $1`, [traderId]);
            await client.query('COMMIT');
            res.json({ success: true, transaction: tx });
        } catch (err) {
            await client.query('ROLLBACK');
            const isValidation = /غير|أكبر|كافية|صنف/.test(err.message);
            res.status(isValidation ? 400 : 500).json({ error: err.message || 'خطأ في تسجيل معاملة التاجر' });
        } finally {
            client.release();
        }
    });

    router.post('/api/traders/transactions/:transactionId/payments', isAuthenticated, requireTraderPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const txId = parsePositiveInt(req.params.transactionId);
            const amt = r2(req.body?.amountPaid ?? req.body?.amount);
            if (!txId || !Number.isFinite(amt) || amt <= 0) {
                return res.status(400).json({ error: 'بيانات الدفعة غير صحيحة' });
            }
            await client.query('BEGIN');
            const txQ = await client.query(`SELECT * FROM trader_transactions WHERE tenant_id = $1 AND id = $2 FOR UPDATE`, [req.tenantId, txId]);
            if (txQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'المعاملة غير موجودة' });
            }
            const tx = txQ.rows[0];
            if (tx.is_paid) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: 'هذه المعاملة مسددة بالكامل بالفعل' });
            }
            if (amt > Number(tx.remaining_amount) + 0.01) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: `المبلغ المدفوع (${amt}) أكبر من المتبقي (${tx.remaining_amount})` });
            }
            await client.query(
                `INSERT INTO trader_payments (tenant_id, trader_transaction_id, amount_paid, notes, created_by)
                 VALUES ($1, $2, $3, $4, $5)`,
                [req.tenantId, txId, amt, String(req.body?.notes || '').trim() || null, req.session?.user || null]
            );
            const nextPaid = r2(Number(tx.amount_paid) + amt);
            const nextRem = r2(Math.max(0, Number(tx.amount_due) - nextPaid));
            const upd = await client.query(
                `UPDATE trader_transactions SET amount_paid = $1, remaining_amount = $2, is_paid = $3
                 WHERE id = $4
                 RETURNING id, amount_paid::float as "amountPaid", remaining_amount::float as "remainingAmount", is_paid as "isPaid"`,
                [nextPaid, nextRem, nextRem <= 0.01, txId]
            );
            await client.query('COMMIT');
            res.json({ success: true, transaction: upd.rows[0] });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: 'خطأ في تسجيل دفعة التاجر' });
        } finally {
            client.release();
        }
    });

    router.post('/api/traders/:id/returns', isAuthenticated, requireTraderPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const traderId = parsePositiveInt(req.params.id);
            const txId = parsePositiveInt(req.body?.originalTraderTransactionId ?? req.body?.transactionId);
            const productCode = parsePositiveInt(req.body?.productCode ?? req.body?.productId);
            const qtyRet = parseInt(req.body?.quantityReturned ?? req.body?.quantity, 10);
            const reason = String(req.body?.reason || '').trim() || 'مرتجع تاجر';
            if (!traderId || !txId || !productCode || !Number.isInteger(qtyRet) || qtyRet <= 0) {
                return res.status(400).json({ error: 'بيانات مرتجع التاجر غير مكتملة' });
            }

            await client.query('BEGIN');
            const itemQ = await client.query(
                `SELECT tti.*, tt.trader_id, tt.amount_due, tt.amount_paid, tt.remaining_amount, tt.is_paid, t.name as trader_name,
                        p.cost_price::float, p.main_warehouse_id
                 FROM trader_transaction_items tti
                 JOIN trader_transactions tt ON tt.id = tti.trader_transaction_id
                 JOIN traders t ON t.id = tt.trader_id
                 LEFT JOIN products p ON p.tenant_id = tt.tenant_id AND p.product_code = tti.product_code
                 WHERE tt.tenant_id = $1 AND tt.id = $2 AND tt.trader_id = $3 AND tti.product_code = $4 FOR UPDATE`,
                [req.tenantId, txId, traderId, productCode]
            );
            if (itemQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'الصنف غير موجود في معاملة التاجر المحددة' });
            }
            const item = itemQ.rows[0];
            const available = Number(item.quantity) - Number(item.quantity_returned);
            if (qtyRet > available) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: `الكمية المرتجعة (${qtyRet}) أكبر من المتاح (${available})` });
            }

            const totalVal = r2(Number(item.price_per_unit) * qtyRet);
            const profitImpact = r2((Number(item.price_per_unit) - Number(item.cost_price || 0)) * qtyRet);

            const retIns = await client.query(
                `INSERT INTO trader_returns (
                    tenant_id, trader_id, original_trader_transaction_id, product_code, product_name,
                    quantity_returned, price_per_unit_at_return, total_return_value, profit_impact, reason
                 ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
                 RETURNING id, trader_id as "traderId", product_code as "productCode", product_name as "productName",
                           quantity_returned as "quantityReturned", total_return_value::float as "totalReturnValue", reason, return_date as "returnDate"`,
                [req.tenantId, traderId, txId, productCode, item.product_name, qtyRet, item.price_per_unit, totalVal, profitImpact, reason]
            );

            await client.query(
                `INSERT INTO returned_items (tenant_id, source_type, trader_return_id, product_code, product_name, quantity, original_quantity, processed)
                 VALUES ($1, 'trader', $2, $3, $4, $5, $6, FALSE)`,
                [req.tenantId, retIns.rows[0].id, productCode, item.product_name, qtyRet, qtyRet]
            );

            let cashRefund = 0;
            const remDebt = Number(item.remaining_amount || 0);
            if (item.is_paid) {
                cashRefund = totalVal;
            } else if (totalVal > remDebt) {
                cashRefund = r2(totalVal - remDebt);
            }
            cashRefund = r2(Math.min(cashRefund, Number(item.amount_paid || 0)));

            if (cashRefund > 0.01) {
                await client.query(
                    `INSERT INTO budget_entries (tenant_id, type, amount, category, description, created_by)
                     VALUES ($1, 'ADJUSTMENT_EXPENSE', $2, 'مرتجع تاجر', $3, $4)`,
                    [req.tenantId, cashRefund, `استرداد نقدي للتاجر ${item.trader_name} عن معاملة #${txId}`, req.session?.user || null]
                );
            }

            const newDue = r2(Math.max(0, Number(item.amount_due) - totalVal));
            const newPaid = r2(Math.max(0, Number(item.amount_paid) - cashRefund));
            const newRem = r2(Math.max(0, newDue - newPaid));
            await client.query(
                `UPDATE trader_transactions SET amount_due = $1, amount_paid = $2, remaining_amount = $3, is_paid = $4 WHERE id = $5`,
                [newDue, newPaid, newRem, newRem <= 0.01, txId]
            );
            await client.query(`UPDATE trader_transaction_items SET quantity_returned = quantity_returned + $1 WHERE id = $2`, [qtyRet, item.id]);

            if (item.main_warehouse_id) {
                await client.query(
                    `UPDATE warehouse_products SET pending_returns = pending_returns + $1
                     WHERE tenant_id = $2 AND warehouse_id = $3 AND product_code = $4`,
                    [qtyRet, req.tenantId, item.main_warehouse_id, productCode]
                );
            }

            await client.query('COMMIT');
            res.json({ success: true, traderReturn: retIns.rows[0] });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: err.message || 'خطأ في تسجيل مرتجع التاجر' });
        } finally {
            client.release();
        }
    });

    return router;
}
