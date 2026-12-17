import express from 'express';
import ExcelJS from 'exceljs';
import { parseDateRange } from './budget.js';

function r2(n) {
    return Number((Number(n) || 0).toFixed(2));
}

export function computeBulkPriceUpdate(product, percentage) {
    const pct = Number(percentage);
    if (!Number.isFinite(pct) || pct <= -100 || pct > 1000) {
        throw new Error('نسبة تعديل السعر غير صحيحة');
    }
    const factor = 1 + pct / 100;
    const price = r2(Math.max(0, Number(product.price || 0) * factor));
    const wholesalePrice = Number(product.wholesale_price || 0) > 0
        ? r2(Math.max(0, Number(product.wholesale_price) * factor))
        : 0;
    const wholesaleOfWholesalePrice = Number(product.wholesale_of_wholesale_price || 0) > 0
        ? r2(Math.max(0, Number(product.wholesale_of_wholesale_price) * factor))
        : 0;
    return { price, wholesalePrice, wholesaleOfWholesalePrice };
}

export function createReturnedItemsAndCreditRouter({
    pool,
    isAuthenticated,
    isAdmin,
    requireReturnPerm,
    requireReportPerm,
    parsePositiveInt,
}) {
    const router = express.Router();

    // ---------------- معالجة المرتجعات (Returned Items Triage) ----------------
    router.get('/api/returned-items/unprocessed', isAuthenticated, requireReturnPerm, async (req, res) => {
        try {
            const q = await pool.query(
                `SELECT ri.id, ri.source_type as "sourceType", ri.order_return_id as "orderReturnId",
                        ri.trader_return_id as "traderReturnId", ri.product_code as "productCode",
                        ri.product_name as "productName", ri.quantity, ri.original_quantity as "originalQuantity",
                        ri.destination, ri.processed, ri.created_at as "createdAt",
                        COALESCE(oret.reason, tret.reason) as reason
                 FROM returned_items ri
                 LEFT JOIN order_returns oret ON oret.id = ri.order_return_id
                 LEFT JOIN trader_returns tret ON tret.id = ri.trader_return_id
                 WHERE ri.tenant_id = $1 AND ri.processed = FALSE AND ri.quantity > 0
                 ORDER BY ri.created_at DESC, ri.id DESC`,
                [req.tenantId]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب المرتجعات غير المعالجة' });
        }
    });

    router.get('/api/returned-items/resale', isAuthenticated, requireReturnPerm, async (req, res) => {
        try {
            const q = await pool.query(
                `SELECT id, source_type as "sourceType", product_code as "productCode",
                        product_name as "productName", quantity, original_quantity as "originalQuantity",
                        destination, processed, created_at as "createdAt", updated_at as "updatedAt"
                 FROM returned_items
                 WHERE tenant_id = $1 AND destination = 'FOR_RESALE'
                 ORDER BY updated_at DESC`,
                [req.tenantId]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب سجل المرتجعات السليمة' });
        }
    });

    router.post('/api/returned-items/:id/resell', isAuthenticated, requireReturnPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const id = parsePositiveInt(req.params.id);
            const qty = parseInt(req.body?.quantity, 10);
            if (!id || !Number.isInteger(qty) || qty <= 0) {
                return res.status(400).json({ error: 'بيانات إعادة البيع غير صحيحة' });
            }

            await client.query('BEGIN');
            const riQ = await client.query(
                `SELECT * FROM returned_items WHERE tenant_id = $1 AND id = $2 FOR UPDATE`,
                [req.tenantId, id]
            );
            if (riQ.rows.length === 0 || riQ.rows[0].processed) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'المرتجع غير موجود أو تمت معالجته بالفعل' });
            }
            const ri = riQ.rows[0];
            if (qty > Number(ri.quantity)) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: `الكمية المطلوبة (${qty}) أكبر من المتاحة (${ri.quantity})` });
            }

            if (ri.product_code) {
                await client.query(
                    `UPDATE products SET stock = stock + $1 WHERE tenant_id = $2 AND product_code = $3`,
                    [qty, req.tenantId, ri.product_code]
                );
                await client.query(
                    `UPDATE warehouse_products wp
                     SET pending_returns = GREATEST(0, wp.pending_returns - $1),
                         quantity = wp.quantity + $1
                     FROM products p
                     WHERE p.tenant_id = $2 AND p.product_code = $3
                       AND wp.tenant_id = p.tenant_id AND wp.warehouse_id = p.main_warehouse_id AND wp.product_code = p.product_code`,
                    [qty, req.tenantId, ri.product_code]
                );
            }

            const remaining = Number(ri.quantity) - qty;
            const upd = await client.query(
                `UPDATE returned_items
                 SET quantity = $1, destination = 'FOR_RESALE', processed = $2, updated_at = NOW()
                 WHERE id = $3
                 RETURNING id, quantity, destination, processed`,
                [remaining, remaining <= 0, id]
            );

            await client.query('COMMIT');
            res.json({ success: true, item: upd.rows[0] });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: 'خطأ في إعادة المرتجع للمخزون' });
        } finally {
            client.release();
        }
    });

    router.post('/api/returned-items/:id/return-to-supplier', isAuthenticated, requireReturnPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const id = parsePositiveInt(req.params.id);
            const supplierId = parsePositiveInt(req.body?.supplierId);
            const qty = parseInt(req.body?.quantity, 10);
            const reason = String(req.body?.reason || '').trim() || 'مرتجع للمورد';
            if (!id || !supplierId || !Number.isInteger(qty) || qty <= 0) {
                return res.status(400).json({ error: 'بيانات إرجاع الصنف للمورد غير صحيحة' });
            }

            await client.query('BEGIN');
            const riQ = await client.query(`SELECT * FROM returned_items WHERE tenant_id = $1 AND id = $2 FOR UPDATE`, [req.tenantId, id]);
            if (riQ.rows.length === 0 || riQ.rows[0].processed) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'المرتجع غير موجود أو تمت معالجته بالفعل' });
            }
            const ri = riQ.rows[0];
            if (qty > Number(ri.quantity)) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: `الكمية المطلوبة (${qty}) أكبر من المتاحة (${ri.quantity})` });
            }

            const supCheck = await client.query(`SELECT id FROM suppliers WHERE tenant_id = $1 AND id = $2`, [req.tenantId, supplierId]);
            if (supCheck.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'المورد غير موجود' });
            }

            const lastInvItemQ = await client.query(
                `SELECT pii.unit_cost::float, pi.id as invoice_id
                 FROM purchase_invoice_items pii
                 JOIN purchase_invoices pi ON pi.id = pii.purchase_invoice_id
                 WHERE pi.tenant_id = $1 AND pi.supplier_id = $2
                   AND (($3::int IS NOT NULL AND pii.product_code = $3) OR pii.material_name = $4)
                 ORDER BY pi.transaction_date DESC LIMIT 1`,
                [req.tenantId, supplierId, ri.product_code || null, ri.product_name]
            );
            const prodCostQ = ri.product_code
                ? await client.query(`SELECT cost_price::float FROM products WHERE tenant_id = $1 AND product_code = $2`, [req.tenantId, ri.product_code])
                : { rows: [] };
            const unitCost = Number(lastInvItemQ.rows[0]?.unit_cost ?? prodCostQ.rows[0]?.cost_price ?? 0);
            const invoiceId = lastInvItemQ.rows[0]?.invoice_id || null;

            await client.query(
                `INSERT INTO supplier_returns (
                    tenant_id, supplier_id, original_purchase_invoice_id, product_code, item_name,
                    quantity_returned, price_per_unit_at_return, total_return_value, status, returned_item_id, reason
                 ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, 'PENDING', $9, $10)`,
                [req.tenantId, supplierId, invoiceId, ri.product_code, ri.product_name, qty, unitCost, r2(unitCost * qty), id, reason]
            );

            if (ri.product_code) {
                await client.query(
                    `UPDATE warehouse_products wp
                     SET pending_returns = GREATEST(0, wp.pending_returns - $1),
                         waiting_supplier_returns = wp.waiting_supplier_returns + $1
                     FROM products p
                     WHERE p.tenant_id = $2 AND p.product_code = $3
                       AND wp.tenant_id = p.tenant_id AND wp.warehouse_id = p.main_warehouse_id AND wp.product_code = p.product_code`,
                    [qty, req.tenantId, ri.product_code]
                );
            }

            const remaining = Number(ri.quantity) - qty;
            const upd = await client.query(
                `UPDATE returned_items
                 SET quantity = $1, destination = 'RETURNED_TO_SUPPLIER', processed = $2, updated_at = NOW()
                 WHERE id = $3
                 RETURNING id, quantity, destination, processed`,
                [remaining, remaining <= 0, id]
            );

            await client.query('COMMIT');
            res.json({ success: true, item: upd.rows[0] });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: 'خطأ في توجيه المرتجع للمورد' });
        } finally {
            client.release();
        }
    });

    // ---------------- الفواتير الآجلة وسدادها (Deferred / Credit Invoices) ----------------
    router.get('/api/orders/deferred', isAuthenticated, async (req, res) => {
        try {
            const q = await pool.query(
                `SELECT o.order_id as "orderId", o.table_name as table, o.items, o.subtotal::float,
                        COALESCE(o.discount_amount, 0)::float as "discountAmount",
                        o.tax::float, o.total::float,
                        COALESCE(o.returned_amount, 0)::float as "returnedAmount",
                        COALESCE(o.paid_amount, 0)::float as "paidAmount",
                        GREATEST(0, o.total - COALESCE(o.returned_amount, 0) - COALESCE(o.paid_amount, 0))::float as "remainingAmount",
                        o.is_paid as "isPaid",
                        TO_CHAR(o.due_date, 'YYYY-MM-DD') as "dueDate",
                        o.customer_name as "customerName", o.customer_phone as "customerPhone",
                        o.payment_type as "paymentType", o.employee_name as "employeeName",
                        o.date_full as "dateFull", o.time_str as time
                 FROM orders o
                 WHERE o.tenant_id = $1 AND (o.is_paid = FALSE OR o.payment_type IN ('آجل', 'CREDIT'))
                 ORDER BY o.is_paid ASC, o.due_date ASC NULLS LAST, o.date_full DESC
                 LIMIT 200`,
                [req.tenantId]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب الفواتير الآجلة' });
        }
    });

    router.get('/api/orders/:orderId/details', isAuthenticated, async (req, res) => {
        try {
            const orderId = String(req.params.orderId || '').trim();
            const ordQ = await pool.query(
                `SELECT order_id as "orderId", table_name as table, items, subtotal::float,
                        COALESCE(discount_amount, 0)::float as "discountAmount",
                        COALESCE(discount_value, 0)::float as "discountValue",
                        COALESCE(discount_type, 'percent') as "discountType",
                        COALESCE(tax_rate, 0.10)::float as "taxRate",
                        tax::float, total::float,
                        COALESCE(returned_amount, 0)::float as "returnedAmount",
                        COALESCE(paid_amount, total)::float as "paidAmount",
                        COALESCE(is_paid, TRUE) as "isPaid",
                        TO_CHAR(due_date, 'YYYY-MM-DD') as "dueDate",
                        customer_name as "customerName", customer_phone as "customerPhone",
                        payment_type as "paymentType", shift_type as "shiftType",
                        employee_name as "employeeName", shift_order_number as "shiftOrderNumber",
                        date_full as "dateFull", time_str as time
                 FROM orders WHERE tenant_id = $1 AND order_id = $2`,
                [req.tenantId, orderId]
            );
            if (ordQ.rows.length === 0) return res.status(404).json({ error: 'الفاتورة غير موجودة' });

            const payQ = await pool.query(
                `SELECT id, amount_paid::float as "amountPaid", payment_method_notes as notes, created_by as "createdBy", payment_date as "paymentDate"
                 FROM order_payments WHERE tenant_id = $1 AND order_id = $2 ORDER BY payment_date ASC`,
                [req.tenantId, orderId]
            );
            const retQ = await pool.query(
                `SELECT id, product_code as "productCode", product_name as "productName", quantity,
                        total_return_amount::float as "totalReturnAmount", refund_amount::float as "refundAmount",
                        reason, return_date as "returnDate"
                 FROM order_returns WHERE tenant_id = $1 AND order_id = $2 ORDER BY return_date DESC`,
                [req.tenantId, orderId]
            );
            res.json({ ...ordQ.rows[0], payments: payQ.rows, returns: retQ.rows });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب تفاصيل الفاتورة' });
        }
    });

    router.post('/api/orders/:orderId/payments', isAuthenticated, async (req, res) => {
        const client = await pool.connect();
        try {
            const orderId = String(req.params.orderId || '').trim();
            const amount = r2(req.body?.amountPaid ?? req.body?.amount);
            const notes = String(req.body?.paymentMethodNotes ?? req.body?.notes ?? '').trim() || null;
            if (!orderId || !Number.isFinite(amount) || amount <= 0) {
                return res.status(400).json({ error: 'مبلغ السداد غير صحيح' });
            }

            await client.query('BEGIN');
            const ordQ = await client.query(
                `SELECT * FROM orders WHERE tenant_id = $1 AND order_id = $2 FOR UPDATE`,
                [req.tenantId, orderId]
            );
            if (ordQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'الفاتورة غير موجودة' });
            }
            const ord = ordQ.rows[0];
            if (ord.is_paid) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: 'هذه الفاتورة مسددة بالكامل بالفعل' });
            }
            const netDue = r2(Math.max(0, Number(ord.total || 0) - Number(ord.returned_amount || 0)));
            const paidSoFar = r2(Number(ord.paid_amount || 0));
            const remaining = r2(Math.max(0, netDue - paidSoFar));
            if (amount > remaining + 0.01) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: `المبلغ المدفوع (${amount}) أكبر من المتبقي (${remaining.toFixed(2)})` });
            }

            const payIns = await client.query(
                `INSERT INTO order_payments (tenant_id, order_id, amount_paid, payment_method_notes, created_by)
                 VALUES ($1, $2, $3, $4, $5)
                 RETURNING id, amount_paid::float as "amountPaid", payment_method_notes as notes, payment_date as "paymentDate"`,
                [req.tenantId, orderId, amount, notes, req.session?.user || null]
            );

            const nextPaid = r2(paidSoFar + amount);
            const nextIsPaid = nextPaid >= netDue - 0.01;
            await client.query(
                `UPDATE orders SET paid_amount = $1, is_paid = $2 WHERE tenant_id = $3 AND order_id = $4`,
                [nextPaid, nextIsPaid, req.tenantId, orderId]
            );

            await client.query('COMMIT');
            res.json({ success: true, payment: payIns.rows[0], paidAmount: nextPaid, remainingAmount: r2(Math.max(0, netDue - nextPaid)), isPaid: nextIsPaid });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: 'خطأ في تسجيل دفعة الفاتورة' });
        } finally {
            client.release();
        }
    });

    // ---------------- لوحة اليوم السريعة (Dashboard Today Stats) ----------------
    router.get('/api/dashboard/today-stats', isAuthenticated, async (req, res) => {
        try {
            const ordQ = await pool.query(
                `SELECT total::float, items, COALESCE(discount_amount, 0)::float as discount_amount
                 FROM orders WHERE tenant_id = $1 AND DATE(date_full) = CURRENT_DATE`,
                [req.tenantId]
            );
            let todaySales = 0;
            let todayCost = 0;
            for (const o of ordQ.rows) {
                todaySales += Number(o.total || 0);
                for (const it of Array.isArray(o.items) ? o.items : []) {
                    todayCost += (Number(it.cost_price ?? it.costPrice ?? 0) || 0) * (parseInt(it.qty, 10) || 1);
                }
            }
            const retQ = await pool.query(
                `SELECT COUNT(*)::int as cnt, COALESCE(SUM(total_return_amount), 0)::float as amt
                 FROM order_returns WHERE tenant_id = $1 AND DATE(return_date) = CURRENT_DATE`,
                [req.tenantId]
            );
            const defQ = await pool.query(
                `SELECT COUNT(*)::int as cnt,
                        COALESCE(SUM(GREATEST(0, total - COALESCE(returned_amount, 0) - COALESCE(paid_amount, 0))), 0)::float as amt
                 FROM orders WHERE tenant_id = $1 AND is_paid = FALSE`,
                [req.tenantId]
            );
            const trDefQ = await pool.query(
                `SELECT COALESCE(SUM(remaining_amount), 0)::float as amt FROM trader_transactions WHERE tenant_id = $1 AND is_paid = FALSE`,
                [req.tenantId]
            );
            const supDefQ = await pool.query(
                `SELECT COALESCE(SUM(remaining_amount), 0)::float as amt FROM purchase_invoices WHERE tenant_id = $1 AND is_paid = FALSE`,
                [req.tenantId]
            );
            const lowMatQ = await pool.query(
                `SELECT COUNT(*)::int as cnt FROM raw_materials WHERE tenant_id = $1 AND quantity <= min_alert`,
                [req.tenantId]
            );
            const lowProdQ = await pool.query(
                `SELECT COUNT(*)::int as cnt FROM products WHERE tenant_id = $1 AND stock <= COALESCE(min_alert, 5)`,
                [req.tenantId]
            );
            const unprocRetQ = await pool.query(
                `SELECT COUNT(*)::int as cnt FROM returned_items WHERE tenant_id = $1 AND processed = FALSE AND quantity > 0`,
                [req.tenantId]
            );

            res.json({
                invoicesCount: ordQ.rows.length,
                todaySales: r2(todaySales),
                todayProfit: r2(todaySales - todayCost),
                returnsCount: retQ.rows[0]?.cnt || 0,
                returnsAmount: r2(retQ.rows[0]?.amt || 0),
                deferredOrdersCount: defQ.rows[0]?.cnt || 0,
                customerReceivables: r2(defQ.rows[0]?.amt || 0),
                traderReceivables: r2(trDefQ.rows[0]?.amt || 0),
                supplierPayables: r2(supDefQ.rows[0]?.amt || 0),
                lowStockMaterialsCount: lowMatQ.rows[0]?.cnt || 0,
                lowStockProductsCount: lowProdQ.rows[0]?.cnt || 0,
                unprocessedReturnsCount: unprocRetQ.rows[0]?.cnt || 0,
            });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب إحصائيات اليوم' });
        }
    });

    // ---------------- تعديل الأسعار الجماعي ومعلومات المنتج عبر المخازن ----------------
    router.post('/api/products/bulk-price', isAuthenticated, isAdmin, async (req, res) => {
        const client = await pool.connect();
        try {
            const { percentage, category, manufacturer, productIds, allProducts } = req.body || {};
            const pct = Number(percentage);
            if (!Number.isFinite(pct) || pct <= -100 || pct > 1000) {
                return res.status(400).json({ error: 'يرجى إدخال نسبة مئوية صحيحة' });
            }

            const params = [req.tenantId];
            let where = 'WHERE tenant_id = $1';
            if (Array.isArray(productIds) && productIds.length > 0) {
                const cleanIds = productIds.map((x) => parseInt(x, 10)).filter((x) => Number.isInteger(x) && x > 0);
                if (cleanIds.length === 0) return res.status(400).json({ error: 'معرفات المنتجات غير صحيحة' });
                params.push(cleanIds);
                where += ` AND product_code = ANY($${params.length}::int[])`;
            } else {
                if (category && String(category).trim() && category !== 'all') {
                    params.push(String(category).trim());
                    where += ` AND category = $${params.length}`;
                }
                if (manufacturer && String(manufacturer).trim()) {
                    params.push(String(manufacturer).trim());
                    where += ` AND manufacturer = $${params.length}`;
                }
                if (!category && !manufacturer && !allProducts) {
                    // السماح بتطبيق عام إذا طُلب أو مع قسم
                }
            }

            await client.query('BEGIN');
            const rows = await client.query(
                `SELECT product_code, price::float, wholesale_price::float, wholesale_of_wholesale_price::float
                 FROM products ${where} FOR UPDATE`,
                params
            );
            for (const p of rows.rows) {
                const next = computeBulkPriceUpdate(p, pct);
                await client.query(
                    `UPDATE products
                     SET price = $1, wholesale_price = $2, wholesale_of_wholesale_price = $3
                     WHERE tenant_id = $4 AND product_code = $5`,
                    [next.price, next.wholesalePrice, next.wholesaleOfWholesalePrice, req.tenantId, p.product_code]
                );
            }
            await client.query('COMMIT');
            res.json({
                success: true,
                updatedCount: rows.rows.length,
                message: `تم تحديث أسعار ${rows.rows.length} منتج بنسبة ${pct}%`,
            });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: err.message || 'خطأ في التعديل الجماعي للأسعار' });
        } finally {
            client.release();
        }
    });

    router.get('/api/products/:id/stock', isAuthenticated, async (req, res) => {
        try {
            const productCode = parsePositiveInt(req.params.id);
            if (!productCode) return res.status(400).json({ error: 'معرف المنتج غير صحيح' });
            const q = await pool.query(
                `SELECT wp.warehouse_id as "warehouseId", w.name as "warehouseName", wp.product_code as "productCode",
                        wp.quantity, wp.pending_returns as "pendingReturns",
                        wp.waiting_supplier_returns as "waitingSupplierReturns",
                        wp.rejected_supplier_returns as "rejectedSupplierReturns"
                 FROM warehouse_products wp
                 JOIN warehouses w ON w.id = wp.warehouse_id
                 WHERE wp.tenant_id = $1 AND wp.product_code = $2
                 ORDER BY w.is_default DESC, w.name ASC`,
                [req.tenantId, productCode]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب مخزون المنتج عبر المخازن' });
        }
    });

    router.get('/api/products/:id/suppliers', isAuthenticated, async (req, res) => {
        try {
            const productCode = parsePositiveInt(req.params.id);
            if (!productCode) return res.status(400).json({ error: 'معرف المنتج غير صحيح' });
            const q = await pool.query(
                `SELECT DISTINCT s.id, s.name, s.phone
                 FROM suppliers s
                 JOIN purchase_invoices pi ON pi.supplier_id = s.id AND pi.tenant_id = s.tenant_id
                 JOIN purchase_invoice_items pii ON pii.purchase_invoice_id = pi.id
                 WHERE s.tenant_id = $1 AND pii.product_code = $2
                 ORDER BY s.name ASC`,
                [req.tenantId, productCode]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب موردي المنتج' });
        }
    });

    // ---------------- التقارير الشاملة وتقارير المنتج المحسنة (Comprehensive & Product Reports) ----------------
    async function buildComprehensiveReport(tenantId, { startDate, endDate, manufacturer, category }) {
        const pParams = [tenantId];
        let pWhere = 'WHERE tenant_id = $1';
        if (manufacturer && String(manufacturer).trim()) {
            pParams.push(`%${String(manufacturer).trim()}%`);
            pWhere += ` AND manufacturer ILIKE $${pParams.length}`;
        }
        if (category && String(category).trim() && category !== 'all') {
            pParams.push(String(category).trim());
            pWhere += ` AND category = $${pParams.length}`;
        }
        const prodsQ = await pool.query(
            `SELECT product_code as id, name, category, manufacturer, price::float, COALESCE(cost_price, 0)::float as cost_price, stock
             FROM products ${pWhere} ORDER BY name ASC`,
            pParams
        );

        const statsMap = new Map();
        for (const p of prodsQ.rows) {
            statsMap.set(p.id, {
                productId: p.id,
                productName: p.name,
                manufacturer: p.manufacturer || '',
                category: p.category || '',
                purchasePrice: Number(p.cost_price || 0),
                totalQuantitySold: 0,
                totalProfit: 0,
                totalLoss: 0,
                totalReturns: 0,
                resaleReturns: 0,
                pendingSupplierReturns: 0,
                acceptedSupplierReturns: 0,
                rejectedSupplierReturns: 0,
            });
        }

        const ordParams = [tenantId];
        let ordWhere = 'WHERE tenant_id = $1';
        if (startDate) { ordParams.push(startDate); ordWhere += ` AND date_full >= $${ordParams.length}`; }
        if (endDate) { ordParams.push(endDate); ordWhere += ` AND date_full <= $${ordParams.length}`; }
        const ordQ = await pool.query(`SELECT items FROM orders ${ordWhere}`, ordParams);
        for (const ord of ordQ.rows) {
            for (const it of Array.isArray(ord.items) ? ord.items : []) {
                const pid = parseInt(it.id, 10);
                if (!statsMap.has(pid)) continue;
                const st = statsMap.get(pid);
                const qty = parseInt(it.qty, 10) || 1;
                const price = Number(it.price || 0);
                const cost = Number(it.cost_price ?? it.costPrice ?? st.purchasePrice) || 0;
                const pl = (price - cost) * qty;
                st.totalQuantitySold += qty;
                if (pl >= 0) st.totalProfit += pl;
                else st.totalLoss += Math.abs(pl);
            }
        }

        const trParams = [tenantId];
        let trWhere = 'WHERE tt.tenant_id = $1';
        if (startDate) { trParams.push(startDate); trWhere += ` AND tt.transaction_date >= $${trParams.length}`; }
        if (endDate) { trParams.push(endDate); trWhere += ` AND tt.transaction_date <= $${trParams.length}`; }
        const trQ = await pool.query(
            `SELECT tti.product_code, tti.quantity, tti.price_per_unit::float
             FROM trader_transaction_items tti
             JOIN trader_transactions tt ON tt.id = tti.trader_transaction_id
             ${trWhere}`,
            trParams
        );
        for (const row of trQ.rows) {
            if (!statsMap.has(row.product_code)) continue;
            const st = statsMap.get(row.product_code);
            const qty = Number(row.quantity || 0);
            const pl = (Number(row.price_per_unit || 0) - st.purchasePrice) * qty;
            st.totalQuantitySold += qty;
            if (pl >= 0) st.totalProfit += pl;
            else st.totalLoss += Math.abs(pl);
        }

        const crParams = [tenantId];
        let crWhere = 'WHERE tenant_id = $1';
        if (startDate) { crParams.push(startDate); crWhere += ` AND return_date >= $${crParams.length}`; }
        if (endDate) { crParams.push(endDate); crWhere += ` AND return_date <= $${crParams.length}`; }
        const crQ = await pool.query(`SELECT product_code, quantity, profit_impact::float FROM order_returns ${crWhere}`, crParams);
        for (const r of crQ.rows) {
            if (!statsMap.has(r.product_code)) continue;
            const st = statsMap.get(r.product_code);
            st.totalReturns += Number(r.quantity || 0);
            const pi = Number(r.profit_impact || 0);
            if (pi >= 0) st.totalProfit = Math.max(0, st.totalProfit - pi);
            else st.totalLoss = Math.max(0, st.totalLoss - Math.abs(pi));
        }

        const trRetParams = [tenantId];
        let trRetWhere = 'WHERE tenant_id = $1';
        if (startDate) { trRetParams.push(startDate); trRetWhere += ` AND return_date >= $${trRetParams.length}`; }
        if (endDate) { trRetParams.push(endDate); trRetWhere += ` AND return_date <= $${trRetParams.length}`; }
        const trRetQ = await pool.query(`SELECT product_code, quantity_returned, profit_impact::float FROM trader_returns ${trRetWhere}`, trRetParams);
        for (const r of trRetQ.rows) {
            if (!statsMap.has(r.product_code)) continue;
            const st = statsMap.get(r.product_code);
            st.totalReturns += Number(r.quantity_returned || 0);
            const pi = Number(r.profit_impact || 0);
            if (pi >= 0) st.totalProfit = Math.max(0, st.totalProfit - pi);
            else st.totalLoss = Math.max(0, st.totalLoss - Math.abs(pi));
        }

        const srParams = [tenantId];
        let srWhere = 'WHERE tenant_id = $1';
        if (startDate) { srParams.push(startDate); srWhere += ` AND return_date >= $${srParams.length}`; }
        if (endDate) { srParams.push(endDate); srWhere += ` AND return_date <= $${srParams.length}`; }
        const srQ = await pool.query(`SELECT product_code, quantity_returned::float, total_return_value::float, status FROM supplier_returns ${srWhere}`, srParams);
        for (const r of srQ.rows) {
            if (!statsMap.has(r.product_code)) continue;
            const st = statsMap.get(r.product_code);
            if (r.status === 'PENDING') st.pendingSupplierReturns += Number(r.quantity_returned || 0);
            else if (r.status === 'ACCEPTED') st.acceptedSupplierReturns += Number(r.quantity_returned || 0);
            else if (r.status === 'REJECTED') {
                st.rejectedSupplierReturns += Number(r.quantity_returned || 0);
                st.totalLoss += Number(r.total_return_value || 0);
            }
        }

        const resQ = await pool.query(
            `SELECT product_code, COALESCE(SUM(original_quantity - quantity), 0)::int as resold
             FROM returned_items
             WHERE tenant_id = $1 AND destination = 'FOR_RESALE'
             GROUP BY product_code`,
            [tenantId]
        );
        for (const r of resQ.rows) {
            if (statsMap.has(r.product_code)) {
                statsMap.get(r.product_code).resaleReturns += Number(r.resold || 0);
            }
        }

        const products = Array.from(statsMap.values())
            .filter((s) => s.totalQuantitySold > 0 || s.totalReturns > 0 || s.pendingSupplierReturns > 0)
            .map((s) => ({
                ...s,
                totalProfit: r2(s.totalProfit),
                totalLoss: r2(s.totalLoss),
                netProfit: r2(Math.max(0, s.totalProfit - s.totalLoss)),
            }))
            .sort((a, b) => b.netProfit - a.netProfit);

        const totalProfit = r2(products.reduce((acc, p) => acc + p.totalProfit, 0));
        const totalLoss = r2(products.reduce((acc, p) => acc + p.totalLoss, 0));
        return {
            products,
            period: { startDate, endDate },
            summary: {
                totalProducts: products.length,
                totalQuantitySold: products.reduce((acc, p) => acc + p.totalQuantitySold, 0),
                totalProfit,
                totalLoss,
                totalReturns: products.reduce((acc, p) => acc + p.totalReturns, 0),
                pendingSupplierReturns: products.reduce((acc, p) => acc + p.pendingSupplierReturns, 0),
                acceptedSupplierReturns: products.reduce((acc, p) => acc + p.acceptedSupplierReturns, 0),
                rejectedSupplierReturns: products.reduce((acc, p) => acc + p.rejectedSupplierReturns, 0),
                resaleReturns: products.reduce((acc, p) => acc + p.resaleReturns, 0),
                netProfit: r2(Math.max(0, totalProfit - totalLoss)),
            },
        };
    }

    router.get('/api/reports/comprehensive', isAuthenticated, requireReportPerm, async (req, res) => {
        try {
            const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
            const data = await buildComprehensiveReport(req.tenantId, {
                startDate,
                endDate,
                manufacturer: req.query.manufacturer,
                category: req.query.category,
            });
            res.json(data);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب تقرير المبيعات الشامل' });
        }
    });

    router.get('/api/reports/comprehensive/excel', isAuthenticated, requireReportPerm, async (req, res) => {
        try {
            const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
            const data = await buildComprehensiveReport(req.tenantId, {
                startDate,
                endDate,
                manufacturer: req.query.manufacturer,
                category: req.query.category,
            });
            const wb = new ExcelJS.Workbook();
            const sheet = wb.addWorksheet('تقرير المبيعات الشامل');
            sheet.views = [{ rightToLeft: true }];
            sheet.addRow(['المنتج', 'القسم', 'الشركة', 'الكمية المباعة', 'إجمالي الربح', 'إجمالي الخسارة', 'المرتجعات', 'صافي الربح']).font = { bold: true };
            for (const p of data.products) {
                sheet.addRow([p.productName, p.category, p.manufacturer, p.totalQuantitySold, p.totalProfit, p.totalLoss, p.totalReturns, p.netProfit]);
            }
            const buf = await wb.xlsx.writeBuffer();
            res.setHeader('Content-Type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
            res.setHeader('Content-Disposition', 'attachment; filename="comprehensive-sales-report.xlsx"');
            res.send(Buffer.from(buf));
        } catch (err) {
            res.status(500).json({ error: 'خطأ في تصدير التقرير الشامل' });
        }
    });

    router.get('/api/reports/enhanced-profit-loss', isAuthenticated, requireReportPerm, async (req, res) => {
        try {
            const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
            const data = await buildComprehensiveReport(req.tenantId, { startDate, endDate });
            res.json(data);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب تقرير الأرباح والخسائر المحسن' });
        }
    });

    router.get('/api/reports/product', isAuthenticated, requireReportPerm, async (req, res) => {
        try {
            const search = String(req.query.search || req.query.q || '').trim();
            if (!search) return res.status(400).json({ error: 'يرجى كتابة اسم المنتج أو الباركود' });
            const prodQ = await pool.query(
                `SELECT product_code as id, name, barcode, manufacturer, category,
                        price::float, COALESCE(cost_price, 0)::float as cost_price,
                        COALESCE(wholesale_price, 0)::float as wholesale_price, stock
                 FROM products
                 WHERE tenant_id = $1 AND (name ILIKE $2 OR barcode ILIKE $2)
                 ORDER BY product_code ASC LIMIT 1`,
                [req.tenantId, `%${search}%`]
            );
            if (prodQ.rows.length === 0) return res.status(404).json({ error: 'لم يتم العثور على المنتج' });
            const prod = prodQ.rows[0];
            const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
            const comp = await buildComprehensiveReport(req.tenantId, { startDate, endDate });
            const matched = comp.products.find((p) => p.productId === prod.id) || {
                productId: prod.id,
                productName: prod.name,
                totalQuantitySold: 0,
                totalProfit: 0,
                totalLoss: 0,
                totalReturns: 0,
                resaleReturns: 0,
                pendingSupplierReturns: 0,
                acceptedSupplierReturns: 0,
                rejectedSupplierReturns: 0,
                netProfit: 0,
            };
            res.json({ product: prod, summary: matched });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب تقرير المنتج' });
        }
    });

    router.get('/api/reports/product/excel', isAuthenticated, requireReportPerm, async (req, res) => {
        try {
            const search = String(req.query.search || req.query.q || '').trim();
            if (!search) return res.status(400).json({ error: 'يرجى كتابة اسم المنتج أو الباركود' });
            const prodQ = await pool.query(
                `SELECT product_code as id, name, barcode, manufacturer, category,
                        price::float, COALESCE(cost_price, 0)::float as cost_price, stock
                 FROM products WHERE tenant_id = $1 AND (name ILIKE $2 OR barcode ILIKE $2) LIMIT 1`,
                [req.tenantId, `%${search}%`]
            );
            if (prodQ.rows.length === 0) return res.status(404).json({ error: 'لم يتم العثور على المنتج' });
            const prod = prodQ.rows[0];
            const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
            const comp = await buildComprehensiveReport(req.tenantId, { startDate, endDate });
            const matched = comp.products.find((p) => p.productId === prod.id) || {
                totalQuantitySold: 0, totalProfit: 0, totalLoss: 0, netProfit: 0, totalReturns: 0,
            };
            const wb = new ExcelJS.Workbook();
            const sheet = wb.addWorksheet('تقرير منتج');
            sheet.views = [{ rightToLeft: true }];
            sheet.addRow(['المنتج', prod.name]).font = { bold: true };
            sheet.addRow(['الباركود', prod.barcode || '—']);
            sheet.addRow(['المخزون الحالي', prod.stock]);
            sheet.addRow(['الكمية المباعة', matched.totalQuantitySold]);
            sheet.addRow(['الأرباح', matched.totalProfit]);
            sheet.addRow(['الخسائر', matched.totalLoss]);
            sheet.addRow(['صافي الربح', matched.netProfit]);
            sheet.addRow(['المرتجعات', matched.totalReturns]);
            const buf = await wb.xlsx.writeBuffer();
            res.setHeader('Content-Type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
            res.setHeader('Content-Disposition', 'attachment; filename="product-report.xlsx"');
            res.send(Buffer.from(buf));
        } catch (err) {
            res.status(500).json({ error: 'خطأ في تصدير تقرير المنتج' });
        }
    });

    return router;
}
