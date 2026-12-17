import express from 'express';

function r2(n) {
    return Number((Number(n) || 0).toFixed(2));
}

export const RETURN_REASONS = [
    'تحضير غير مناسب',
    'تالف أو مسكوب',
    'طلب خاطئ',
    'تغيير رأي العميل',
    'أخرى',
];

export function computeReturnItemAmounts({
    orderedQty,
    previouslyReturnedQty = 0,
    returnQty,
    unitPrice,
    unitCost = 0,
    orderSubtotal = 0,
    orderDiscountAmount = 0,
}) {
    const sold = parseInt(orderedQty, 10) || 0;
    const prev = parseInt(previouslyReturnedQty, 10) || 0;
    const qty = parseInt(returnQty, 10) || 0;

    if (qty <= 0) {
        throw new Error('كمية المرتجع يجب أن تكون أكبر من الصفر');
    }
    const available = sold - prev;
    if (qty > available) {
        throw new Error(`الكمية المطلوب إرجاعها (${qty}) أكبر من الكمية المتاحة للإرجاع (${Math.max(0, available)})`);
    }

    const basePrice = Math.max(0, Number(unitPrice) || 0);
    const cost = Math.max(0, Number(unitCost) || 0);
    const subtotal = Number(orderSubtotal) || 0;
    const discount = Math.max(0, Number(orderDiscountAmount) || 0);
    const discountRatio = subtotal > 0 && discount > 0
        ? Math.max(0, Math.min(1, (subtotal - discount) / subtotal))
        : 1;

    const effectiveUnitPrice = r2(basePrice * discountRatio);
    const totalReturnAmount = r2(effectiveUnitPrice * qty);
    const profitImpact = r2((effectiveUnitPrice - cost) * qty);

    return {
        effectiveUnitPrice,
        totalReturnAmount,
        profitImpact,
        remainingQtyAfter: available - qty,
    };
}

export function createReturnsRouter({ pool, isAuthenticated, requireReturnPerm, parsePositiveInt }) {
    const router = express.Router();

    router.get('/api/returns', isAuthenticated, async (req, res) => {
        try {
            const params = [req.tenantId];
            let where = 'WHERE tenant_id = $1';
            if (req.query.orderId) {
                params.push(String(req.query.orderId).trim());
                where += ` AND order_id = $${params.length}`;
            }
            if (req.query.reason) {
                params.push(String(req.query.reason).trim());
                where += ` AND reason = $${params.length}`;
            }
            if (req.query.startDate) {
                const sd = new Date(String(req.query.startDate));
                if (!Number.isNaN(sd.getTime())) {
                    sd.setHours(0, 0, 0, 0);
                    params.push(sd);
                    where += ` AND return_date >= $${params.length}`;
                }
            }
            if (req.query.endDate) {
                const ed = new Date(String(req.query.endDate));
                if (!Number.isNaN(ed.getTime())) {
                    ed.setHours(23, 59, 59, 999);
                    params.push(ed);
                    where += ` AND return_date <= $${params.length}`;
                }
            }

            const q = await pool.query(
                `SELECT id, order_id as "orderId", product_code as "productCode",
                        product_name as "productName", quantity,
                        unit_price::float as "unitPrice", unit_cost::float as "unitCost",
                        total_return_amount::float as "totalReturnAmount",
                        profit_impact::float as "profitImpact",
                        refund_amount::float as "refundAmount",
                        restore_stock as "restoreStock",
                        reason, notes, processed_by as "processedBy",
                        return_date as "returnDate"
                 FROM order_returns
                 ${where}
                 ORDER BY return_date DESC, id DESC
                 LIMIT 200`,
                params
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب سجل المرتجعات' });
        }
    });

    router.post('/api/returns', isAuthenticated, requireReturnPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const orderId = String(req.body?.orderId || req.body?.order_id || '').trim();
            const productCodeRaw = req.body?.productCode ?? req.body?.product_code ?? req.body?.productId;
            const productCode = parsePositiveInt(productCodeRaw);
            const productNameInput = String(req.body?.productName || '').trim();
            const quantity = parseInt(req.body?.quantity, 10);
            const reason = String(req.body?.reason || RETURN_REASONS[0]).trim();
            const notes = String(req.body?.notes || '').trim() || null;
            const restoreStock = Boolean(req.body?.restoreStock ?? req.body?.restore_stock ?? false);

            if (!orderId) return res.status(400).json({ error: 'رقم الفاتورة مطلوب لتسجيل المرتجع' });

            await client.query('BEGIN');
            const ordQ = await client.query(
                `SELECT * FROM orders WHERE tenant_id = $1 AND order_id = $2 FOR UPDATE`,
                [req.tenantId, orderId]
            );
            if (ordQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'الفاتورة غير موجودة' });
            }

            const order = ordQ.rows[0];
            const items = Array.isArray(order.items) ? order.items : [];
            const matchedItem = items.find((it) =>
                (productCode && parseInt(it.id, 10) === productCode) ||
                (productNameInput && String(it.name || '').trim() === productNameInput)
            );
            if (!matchedItem) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'الصنف غير موجود في هذه الفاتورة' });
            }

            const resolvedCode = parseInt(matchedItem.id, 10) || productCode || null;
            const resolvedName = String(matchedItem.name || productNameInput);

            const prevQ = await client.query(
                `SELECT COALESCE(SUM(quantity), 0)::int as prev_qty
                 FROM order_returns
                 WHERE tenant_id = $1 AND order_id = $2 AND (
                    ($3::int IS NOT NULL AND product_code = $3) OR product_name = $4
                 )`,
                [req.tenantId, orderId, resolvedCode, resolvedName]
            );
            const previouslyReturnedQty = prevQ.rows[0]?.prev_qty || 0;

            const calc = computeReturnItemAmounts({
                orderedQty: matchedItem.qty,
                previouslyReturnedQty,
                returnQty: quantity,
                unitPrice: matchedItem.price,
                unitCost: matchedItem.cost_price ?? matchedItem.costPrice ?? 0,
                orderSubtotal: order.subtotal,
                orderDiscountAmount: order.discount_amount || 0,
            });

            const maxRemainingOrderTotal = Math.max(0, r2(Number(order.total || 0) - Number(order.returned_amount || 0)));
            const isCreditOrder = String(order.payment_type || '').includes('آجل') || String(order.payment_type || '').toUpperCase() === 'CREDIT';
            let refundAmount = Math.min(calc.totalReturnAmount, maxRemainingOrderTotal);
            if (isCreditOrder) {
                const paidSoFar = Number(order.paid_amount || 0);
                const remainingDebt = Math.max(0, maxRemainingOrderTotal - paidSoFar);
                const potentialRefund = calc.totalReturnAmount > remainingDebt ? (calc.totalReturnAmount - remainingDebt) : 0;
                refundAmount = r2(Math.min(potentialRefund, paidSoFar));
            }

            const ins = await client.query(
                `INSERT INTO order_returns (
                    tenant_id, order_id, product_code, product_name, quantity,
                    unit_price, unit_cost, total_return_amount, profit_impact,
                    refund_amount, restore_stock, reason, notes, processed_by
                ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14)
                 RETURNING id, order_id as "orderId", product_code as "productCode",
                           product_name as "productName", quantity,
                           unit_price::float as "unitPrice", total_return_amount::float as "totalReturnAmount",
                           profit_impact::float as "profitImpact", refund_amount::float as "refundAmount",
                           restore_stock as "restoreStock", reason, notes,
                           processed_by as "processedBy", return_date as "returnDate"`,
                [
                    req.tenantId,
                    orderId,
                    resolvedCode,
                    resolvedName,
                    quantity,
                    calc.effectiveUnitPrice,
                    Number(matchedItem.cost_price ?? matchedItem.costPrice ?? 0),
                    calc.totalReturnAmount,
                    calc.profitImpact,
                    refundAmount,
                    restoreStock,
                    reason,
                    notes,
                    req.session?.user || null,
                ]
            );

            const nextReturned = r2(Math.min(Number(order.total || 0), Number(order.returned_amount || 0) + calc.totalReturnAmount));
            const nextPaidAmount = isCreditOrder ? r2(Math.max(0, Number(order.paid_amount || 0) - refundAmount)) : Number(order.paid_amount || order.total || 0);
            const nextIsPaid = isCreditOrder ? ((Number(order.total || 0) - nextReturned) <= nextPaidAmount + 0.01) : true;
            await client.query(
                `UPDATE orders
                 SET returned_amount = $1,
                     paid_amount = $2,
                     is_paid = $3
                 WHERE tenant_id = $4 AND order_id = $5`,
                [nextReturned, nextPaidAmount, nextIsPaid, req.tenantId, orderId]
            );

            await client.query(
                `INSERT INTO returned_items (
                    tenant_id, source_type, order_return_id, product_code, product_name,
                    quantity, original_quantity, destination, processed
                ) VALUES ($1, 'customer', $2, $3, $4, $5, $6, $7, $8)`,
                [
                    req.tenantId,
                    ins.rows[0].id,
                    resolvedCode,
                    resolvedName,
                    restoreStock ? 0 : quantity,
                    quantity,
                    restoreStock ? 'FOR_RESALE' : null,
                    restoreStock,
                ]
            );

            if (resolvedCode && resolvedCode !== 9999) {
                if (restoreStock) {
                    await client.query(
                        `UPDATE products SET stock = stock + $1 WHERE tenant_id = $2 AND product_code = $3`,
                        [quantity, req.tenantId, resolvedCode]
                    );
                    await client.query(
                        `UPDATE warehouse_products wp
                         SET quantity = wp.quantity + $1
                         FROM products p
                         WHERE p.tenant_id = $2 AND p.product_code = $3
                           AND wp.tenant_id = p.tenant_id AND wp.warehouse_id = p.main_warehouse_id AND wp.product_code = p.product_code`,
                        [quantity, req.tenantId, resolvedCode]
                    );
                } else {
                    await client.query(
                        `UPDATE warehouse_products wp
                         SET pending_returns = wp.pending_returns + $1
                         FROM products p
                         WHERE p.tenant_id = $2 AND p.product_code = $3
                           AND wp.tenant_id = p.tenant_id AND wp.warehouse_id = p.main_warehouse_id AND wp.product_code = p.product_code`,
                        [quantity, req.tenantId, resolvedCode]
                    );
                }
            }

            await client.query('COMMIT');
            res.json({ success: true, returnEntry: ins.rows[0] });
        } catch (err) {
            await client.query('ROLLBACK');
            const isValidation = /كمية|أكبر/.test(err.message);
            res.status(isValidation ? 400 : 500).json({ error: err.message || 'خطأ في تسجيل المرتجع' });
        } finally {
            client.release();
        }
    });

    router.delete('/api/returns/:id', isAuthenticated, requireReturnPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف المرتجع غير صحيح' });

            await client.query('BEGIN');
            const retQ = await client.query(`SELECT * FROM order_returns WHERE tenant_id = $1 AND id = $2 FOR UPDATE`, [req.tenantId, id]);
            if (retQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'سجل المرتجع غير موجود' });
            }
            const ret = retQ.rows[0];
            await client.query(
                `UPDATE orders
                 SET returned_amount = GREATEST(0, COALESCE(returned_amount, 0) - $1)
                 WHERE tenant_id = $2 AND order_id = $3`,
                [ret.refund_amount || 0, req.tenantId, ret.order_id]
            );
            if (ret.restore_stock && ret.product_code && ret.product_code !== 9999) {
                await client.query(
                    `UPDATE products SET stock = GREATEST(0, stock - $1) WHERE tenant_id = $2 AND product_code = $3`,
                    [ret.quantity, req.tenantId, ret.product_code]
                );
            }
            await client.query(`DELETE FROM order_returns WHERE id = $1`, [id]);
            await client.query('COMMIT');
            res.json({ success: true, message: 'تم إلغاء المرتجع بنجاح' });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: 'خطأ في حذف المرتجع' });
        } finally {
            client.release();
        }
    });

    return router;
}
