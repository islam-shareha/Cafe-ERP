import express from 'express';

export function validateStockTransfer({ productCode, fromWarehouseId, toWarehouseId, quantity }) {
    const pCode = parseInt(productCode, 10);
    const fromId = parseInt(fromWarehouseId, 10);
    const toId = parseInt(toWarehouseId, 10);
    const qty = parseInt(quantity, 10);
    if (!Number.isInteger(pCode) || pCode <= 0) throw new Error('معرف المنتج غير صحيح');
    if (!Number.isInteger(fromId) || fromId <= 0 || !Number.isInteger(toId) || toId <= 0) {
        throw new Error('معرف المخزن المصدر والوجهة مطلوبان');
    }
    if (fromId === toId) throw new Error('لا يمكن النقل من وإلى نفس المخزن');
    if (!Number.isInteger(qty) || qty <= 0) throw new Error('الكمية المنقولة يجب أن تكون أكبر من الصفر');
    return { productCode: pCode, fromWarehouseId: fromId, toWarehouseId: toId, quantity: qty };
}

export function createWarehousesRouter({ pool, isAuthenticated, requireWarehousePerm, parsePositiveInt }) {
    const router = express.Router();

    router.get('/api/warehouses', isAuthenticated, async (req, res) => {
        try {
            const q = await pool.query(
                `SELECT w.id, w.name, w.location, w.is_default as "isDefault", w.created_at as "createdAt",
                        COALESCE(SUM(wp.quantity), 0)::int as "totalStock",
                        COUNT(DISTINCT wp.product_code)::int as "productsCount"
                 FROM warehouses w
                 LEFT JOIN warehouse_products wp ON wp.warehouse_id = w.id AND wp.tenant_id = w.tenant_id
                 WHERE w.tenant_id = $1
                 GROUP BY w.id
                 ORDER BY w.is_default DESC, w.name ASC`,
                [req.tenantId]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب قائمة المخازن' });
        }
    });

    router.get('/api/warehouses/stock/all', isAuthenticated, async (req, res) => {
        try {
            const q = await pool.query(
                `SELECT wp.warehouse_id as "warehouseId", w.name as "warehouseName",
                        wp.product_code as "productCode", p.name as "productName",
                        p.category, p.price::float, wp.quantity,
                        wp.pending_returns as "pendingReturns",
                        wp.waiting_supplier_returns as "waitingSupplierReturns",
                        wp.rejected_supplier_returns as "rejectedSupplierReturns"
                 FROM warehouse_products wp
                 JOIN warehouses w ON w.id = wp.warehouse_id
                 JOIN products p ON p.tenant_id = wp.tenant_id AND p.product_code = wp.product_code
                 WHERE wp.tenant_id = $1
                 ORDER BY w.name ASC, p.name ASC`,
                [req.tenantId]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب مخزون المخازن' });
        }
    });

    router.get('/api/warehouses/:id/stock', isAuthenticated, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف المخزن غير صحيح' });
            const q = await pool.query(
                `SELECT wp.warehouse_id as "warehouseId", wp.product_code as "productCode",
                        p.name as "productName", p.category, p.price::float,
                        COALESCE(p.wholesale_price, 0)::float as "wholesalePrice",
                        COALESCE(p.wholesale_of_wholesale_price, 0)::float as "wholesaleOfWholesalePrice",
                        p.stock as "totalProductStock", p.main_warehouse_id as "mainWarehouseId",
                        wp.quantity, wp.pending_returns as "pendingReturns",
                        wp.waiting_supplier_returns as "waitingSupplierReturns",
                        wp.rejected_supplier_returns as "rejectedSupplierReturns"
                 FROM warehouse_products wp
                 JOIN products p ON p.tenant_id = wp.tenant_id AND p.product_code = wp.product_code
                 WHERE wp.tenant_id = $1 AND wp.warehouse_id = $2
                 ORDER BY p.name ASC`,
                [req.tenantId, id]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب مخزون المخزن' });
        }
    });

    router.get('/api/warehouses/:id/unsellable', isAuthenticated, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف المخزن غير صحيح' });
            const q = await pool.query(
                `SELECT wp.warehouse_id as "warehouseId", wp.product_code as "productCode",
                        p.name as "productName", wp.pending_returns as "pendingReturns",
                        wp.waiting_supplier_returns as "waitingSupplierReturns",
                        wp.rejected_supplier_returns as "rejectedSupplierReturns"
                 FROM warehouse_products wp
                 JOIN products p ON p.tenant_id = wp.tenant_id AND p.product_code = wp.product_code
                 WHERE wp.tenant_id = $1 AND wp.warehouse_id = $2
                   AND (wp.pending_returns > 0 OR wp.waiting_supplier_returns > 0 OR wp.rejected_supplier_returns > 0)`,
                [req.tenantId, id]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب المرتجعات غير الصالحة للبيع' });
        }
    });

    router.post('/api/warehouses', isAuthenticated, requireWarehousePerm, async (req, res) => {
        try {
            const name = String(req.body?.name || '').trim();
            const location = String(req.body?.location || '').trim() || null;
            if (!name) return res.status(400).json({ error: 'اسم المخزن مطلوب' });
            const dup = await pool.query(`SELECT id FROM warehouses WHERE tenant_id = $1 AND LOWER(name) = LOWER($2)`, [req.tenantId, name]);
            if (dup.rows.length > 0) return res.status(409).json({ error: 'اسم المخزن موجود بالفعل' });

            const ins = await pool.query(
                `INSERT INTO warehouses (tenant_id, name, location, is_default)
                 VALUES ($1, $2, $3, FALSE)
                 RETURNING id, name, location, is_default as "isDefault", created_at as "createdAt"`,
                [req.tenantId, name, location]
            );
            res.json({ success: true, warehouse: ins.rows[0] });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في إضافة المخزن' });
        }
    });

    router.put('/api/warehouses/:id', isAuthenticated, requireWarehousePerm, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف المخزن غير صحيح' });
            const name = req.body?.name !== undefined ? String(req.body.name).trim() : null;
            const location = req.body?.location !== undefined ? String(req.body.location).trim() : null;
            const upd = await pool.query(
                `UPDATE warehouses SET name = COALESCE($1, name), location = COALESCE($2, location)
                 WHERE tenant_id = $3 AND id = $4
                 RETURNING id, name, location, is_default as "isDefault"`,
                [name || null, location, req.tenantId, id]
            );
            if (upd.rowCount === 0) return res.status(404).json({ error: 'المخزن غير موجود' });
            res.json({ success: true, warehouse: upd.rows[0] });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في تعديل المخزن' });
        }
    });

    router.delete('/api/warehouses/:id', isAuthenticated, requireWarehousePerm, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف المخزن غير صحيح' });
            const mainUse = await pool.query(
                `SELECT COUNT(*)::int as c FROM products WHERE tenant_id = $1 AND main_warehouse_id = $2`,
                [req.tenantId, id]
            );
            if ((mainUse.rows[0]?.c || 0) > 0) {
                return res.status(400).json({ error: 'لا يمكن حذف المخزن لأنه محدد كـ "المخزن الأساسي" لمنتج أو أكثر' });
            }
            const activeStock = await pool.query(
                `SELECT id FROM warehouse_products WHERE tenant_id = $1 AND warehouse_id = $2
                   AND (quantity > 0 OR pending_returns > 0 OR waiting_supplier_returns > 0 OR rejected_supplier_returns > 0)
                 LIMIT 1`,
                [req.tenantId, id]
            );
            if (activeStock.rows.length > 0) {
                return res.status(400).json({ error: 'لا يمكن حذف المخزن لأنه يحتوي على مخزون أو كميات قيد المعالجة' });
            }
            const del = await pool.query(`DELETE FROM warehouses WHERE tenant_id = $1 AND id = $2 RETURNING id`, [req.tenantId, id]);
            if (del.rowCount === 0) return res.status(404).json({ error: 'المخزن غير موجود' });
            res.json({ success: true, message: 'تم حذف المخزن بنجاح' });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في حذف المخزن' });
        }
    });

    router.post('/api/warehouses/:id/add-stock', isAuthenticated, requireWarehousePerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const warehouseId = parsePositiveInt(req.params.id);
            const productCode = parsePositiveInt(req.body?.productCode ?? req.body?.productId);
            const qty = parseInt(req.body?.quantity, 10);
            if (!warehouseId || !productCode || !Number.isInteger(qty) || qty <= 0) {
                return res.status(400).json({ error: 'بيانات إضافة/توزيع المخزون غير صحيحة' });
            }

            await client.query('BEGIN');
            const whQ = await client.query(`SELECT id FROM warehouses WHERE tenant_id = $1 AND id = $2`, [req.tenantId, warehouseId]);
            if (whQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'المخزن غير موجود' });
            }
            const prodQ = await client.query(`SELECT stock FROM products WHERE tenant_id = $1 AND product_code = $2 FOR UPDATE`, [req.tenantId, productCode]);
            if (prodQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'المنتج غير موجود' });
            }
            const allocQ = await client.query(
                `SELECT COALESCE(SUM(quantity), 0)::int as allocated FROM warehouse_products WHERE tenant_id = $1 AND product_code = $2`,
                [req.tenantId, productCode]
            );
            const totalStock = Number(prodQ.rows[0].stock || 0);
            const allocated = Number(allocQ.rows[0]?.allocated || 0);
            if (allocated + qty > totalStock) {
                // إذا أراد المستخدم إضافة رصيد جديد مباشر للمخزن والمنتج معاً:
                if (req.body?.increaseTotalStock === true) {
                    await client.query(
                        `UPDATE products SET stock = stock + $1 WHERE tenant_id = $2 AND product_code = $3`,
                        [qty, req.tenantId, productCode]
                    );
                } else {
                    await client.query('ROLLBACK');
                    return res.status(400).json({
                        error: `الكمية المطلوبة (${qty}) تتجاوز المتاح للتوزيع (${Math.max(0, totalStock - allocated)})`,
                    });
                }
            }

            await client.query(
                `INSERT INTO warehouse_products (tenant_id, warehouse_id, product_code, quantity)
                 VALUES ($1, $2, $3, $4)
                 ON CONFLICT (tenant_id, warehouse_id, product_code)
                 DO UPDATE SET quantity = warehouse_products.quantity + EXCLUDED.quantity`,
                [req.tenantId, warehouseId, productCode, qty]
            );
            await client.query('COMMIT');
            res.json({ success: true, message: 'تم توزيع المخزون للمخزن بنجاح' });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: 'خطأ في توزيع المخزون' });
        } finally {
            client.release();
        }
    });

    router.post('/api/warehouses/transfer-stock', isAuthenticated, requireWarehousePerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const parsed = validateStockTransfer({
                productCode: req.body?.productCode ?? req.body?.productId,
                fromWarehouseId: req.body?.fromWarehouseId,
                toWarehouseId: req.body?.toWarehouseId,
                quantity: req.body?.quantity,
            });

            await client.query('BEGIN');
            const srcQ = await client.query(
                `SELECT quantity FROM warehouse_products
                 WHERE tenant_id = $1 AND warehouse_id = $2 AND product_code = $3 FOR UPDATE`,
                [req.tenantId, parsed.fromWarehouseId, parsed.productCode]
            );
            if (srcQ.rows.length === 0 || Number(srcQ.rows[0].quantity) < parsed.quantity) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: 'الكمية المطلوبة للنقل غير متوفرة في المخزن المصدر' });
            }

            await client.query(
                `UPDATE warehouse_products SET quantity = quantity - $1
                 WHERE tenant_id = $2 AND warehouse_id = $3 AND product_code = $4`,
                [parsed.quantity, req.tenantId, parsed.fromWarehouseId, parsed.productCode]
            );
            await client.query(
                `INSERT INTO warehouse_products (tenant_id, warehouse_id, product_code, quantity)
                 VALUES ($1, $2, $3, $4)
                 ON CONFLICT (tenant_id, warehouse_id, product_code)
                 DO UPDATE SET quantity = warehouse_products.quantity + EXCLUDED.quantity`,
                [req.tenantId, parsed.toWarehouseId, parsed.productCode, parsed.quantity]
            );
            await client.query('COMMIT');
            res.json({ success: true, message: 'تم نقل المخزون بين المخازن بنجاح' });
        } catch (err) {
            await client.query('ROLLBACK');
            const isValidation = /غير صحيح|نفس المخزن|أكبر/.test(err.message);
            res.status(isValidation ? 400 : 500).json({ error: err.message || 'خطأ في نقل المخزون' });
        } finally {
            client.release();
        }
    });

    return router;
}
